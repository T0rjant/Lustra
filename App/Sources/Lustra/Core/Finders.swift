import CryptoKit
import Foundation

// MARK: - Fichier generique

struct FileItem: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let date: Date?
    var note: String?
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

// MARK: - Analyse du disque

struct DiskEntry: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let isDirectory: Bool
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

enum DiskScanner {
    /// Taille de chaque element direct d'un dossier, calculee en parallele.
    static func scan(_ dir: URL) async -> [DiskEntry] {
        let children = FileOps.children(dir)
        let sizes = await FileOps.sizes(of: children)
        return children.map { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]))
            return DiskEntry(url: url, size: sizes[url] ?? 0, isDirectory: isDir?.isDirectory == true && isDir?.isPackage != true)
        }
        .filter { $0.size > 0 }
        .sorted { $0.size > $1.size }
    }
}

// MARK: - Recherches de fichiers

enum FileScanner {
    static let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]

    static func largeFiles(in root: URL, threshold: Int64, skipLibrary: Bool, progress: Progress) -> [FileItem] {
        let library = Paths.library.path
        var found: [FileItem] = []
        let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles], errorHandler: { _, _ in true })
        while let url = e?.nextObject() as? URL {
            if progress.isCancelled { break }
            if skipLibrary, url.path == library { e?.skipDescendants(); continue }
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isSymbolicLink != true else { continue }
            progress.completedUnitCount += 1
            if v.isRegularFile == true, let size = v.totalFileAllocatedSize, Int64(size) >= threshold {
                found.append(FileItem(url: url, size: Int64(size), date: v.contentModificationDate))
            }
        }
        return found.sorted { $0.size > $1.size }
    }

    /// Doublons: regroupement par taille exacte, puis empreinte des 64 premiers Ko, puis SHA-256 complet.
    /// La taille exacte (et non la place sur disque, arrondie au bloc) evite de hacher des fichiers qui ne peuvent pas etre identiques.
    static func duplicates(in root: URL, minSize: Int64, progress: Progress) -> [[FileItem]] {
        var bySize: [Int64: [FileItem]] = [:]
        let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true })
        while let url = e?.nextObject() as? URL {
            if progress.isCancelled { return [] }
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, v.isSymbolicLink != true,
                  let exact = v.fileSize, Int64(exact) >= minSize else { continue }
            progress.completedUnitCount += 1
            let onDisk = Int64(v.totalFileAllocatedSize ?? exact)
            bySize[Int64(exact), default: []].append(FileItem(url: url, size: onDisk, date: v.contentModificationDate))
        }

        var groups: [[FileItem]] = []
        for candidates in bySize.values where candidates.count > 1 {
            let byHead = Dictionary(grouping: candidates) { hash($0.url, limit: 65_536) ?? UUID().uuidString }
            for headGroup in byHead.values where headGroup.count > 1 {
                let byFull = Dictionary(grouping: headGroup) { hash($0.url, limit: nil) ?? UUID().uuidString }
                for group in byFull.values where group.count > 1 {
                    groups.append(group.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) })
                }
            }
        }
        return groups.sorted { $0[0].size * Int64($0.count - 1) > $1[0].size * Int64($1.count - 1) }
    }

    static func hash(_ url: URL, limit: Int?) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        var remaining = limit ?? Int.max
        while remaining > 0 {
            guard let chunk = try? handle.read(upToCount: min(1_048_576, remaining)), !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            remaining -= chunk.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func oldDownloads(olderThan days: Int) -> [FileItem] {
        let dir = Paths.home.appendingPathComponent("Downloads")
        let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentAccessDateKey, .contentModificationDateKey]
        let limit = Date().addingTimeInterval(-Double(days) * 86_400)
        let urls = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return urls.compactMap { url in
            let v = try? url.resourceValues(forKeys: Set(keys))
            let added = v?.addedToDirectoryDate ?? v?.contentModificationDate
            let lastUse = max(added ?? .distantPast, v?.contentAccessDate ?? .distantPast)
            guard lastUse < limit else { return nil }
            return FileItem(url: url, size: FileOps.size(of: url), date: added)
        }
        .sorted { $0.size > $1.size }
    }

    /// Images disque et paquets d'installation oublies.
    static func installers() -> [FileItem] {
        let exts: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]
        let roots = ["Downloads", "Desktop", "Documents"].map { Paths.home.appendingPathComponent($0) }
        var found: [FileItem] = []
        for root in roots {
            let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true })
            while let url = e?.nextObject() as? URL {
                if e?.level ?? 0 > 4 { e?.skipDescendants(); continue }
                guard exts.contains(url.pathExtension.lowercased()) else { continue }
                let v = try? url.resourceValues(forKeys: Set(keys))
                found.append(FileItem(url: url, size: FileOps.size(of: url), date: v?.contentModificationDate,
                                      note: url.pathExtension.uppercased()))
            }
        }
        return found.sorted { $0.size > $1.size }
    }
}

// MARK: - Projets de developpement

enum DevPurge {
    /// Dossier d'artefact -> fichier qui prouve qu'il s'agit bien d'un projet.
    static let rules: [(dir: String, marker: [String], label: String)] = [
        ("node_modules", ["package.json"], "Node"),
        ("target", ["Cargo.toml", "pom.xml"], "Rust / Maven"),
        (".build", ["Package.swift"], "Swift"),
        ("Pods", ["Podfile"], "CocoaPods"),
        (".gradle", ["build.gradle", "build.gradle.kts", "settings.gradle"], "Gradle"),
        ("build", ["build.gradle", "build.gradle.kts", "package.json", "CMakeLists.txt"], "Build"),
        ("dist", ["package.json", "setup.py", "pyproject.toml"], "Dist"),
        (".next", ["package.json"], "Next.js"),
        (".nuxt", ["package.json"], "Nuxt"),
        (".venv", ["requirements.txt", "pyproject.toml", "setup.py"], "Python"),
        ("venv", ["requirements.txt", "pyproject.toml", "setup.py"], "Python"),
        ("__pycache__", [], "Python"),
        ("DerivedData", [], "Xcode"),
    ]

    static var defaultRoots: [URL] {
        ["Desktop", "Documents", "Developer", "Projects", "Projets", "code", "dev", "src", "GitHub"]
            .map { Paths.home.appendingPathComponent($0) }
            .filter(FileOps.exists)
    }

    static func scan(roots: [URL], progress: Progress) async -> [FileItem] {
        var hits: [(URL, String)] = []
        let byName = Dictionary(uniqueKeysWithValues: rules.map { ($0.dir, $0) })
        for root in roots {
            let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                   options: [.skipsPackageDescendants], errorHandler: { _, _ in true })
            while let url = e?.nextObject() as? URL {
                if progress.isCancelled { return [] }
                progress.completedUnitCount += 1
                if e?.level ?? 0 > 8 { e?.skipDescendants(); continue }
                let name = url.lastPathComponent
                if name == ".git" || name == "Library" { e?.skipDescendants(); continue }
                guard let rule = byName[name],
                      (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
                let parent = url.deletingLastPathComponent()
                if rule.marker.isEmpty || rule.marker.contains(where: { FileOps.exists(parent.appendingPathComponent($0)) }) {
                    hits.append((url, "\(rule.label) - \(parent.lastPathComponent)"))
                    e?.skipDescendants()
                }
            }
        }
        let sizes = await FileOps.sizes(of: hits.map(\.0))
        return hits.map { url, note in
            let date = (try? url.deletingLastPathComponent().resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return FileItem(url: url, size: sizes[url] ?? 0, date: date, note: note)
        }
        .filter { $0.size > 0 }
        .sorted { $0.size > $1.size }
    }
}

// MARK: - Historique

struct HistoryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    let date: Date
    let kind: String
    let items: Int
    let bytes: Int64
}

enum History {
    static var file: URL {
        Paths.lib("Application Support/Lustra/history.json")
    }

    static func load() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    static func record(kind: String, items: Int, bytes: Int64) {
        guard items > 0 else { return }
        var all = load()
        all.insert(HistoryEntry(date: Date(), kind: kind, items: items, bytes: bytes), at: 0)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(Array(all.prefix(200))).write(to: file, options: .atomic)
        NotificationCenter.default.post(name: .lustraHistoryChanged, object: nil)
    }

    static var totalFreed: Int64 { load().reduce(0) { $0 + $1.bytes } }
}

extension Notification.Name {
    static let lustraHistoryChanged = Notification.Name("LustraHistoryChanged")
}
