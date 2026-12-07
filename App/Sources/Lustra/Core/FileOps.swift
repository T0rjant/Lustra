import AppKit
import Foundation

enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let library = home.appendingPathComponent("Library")

    static func lib(_ sub: String) -> URL { library.appendingPathComponent(sub) }
    static func tilde(_ url: URL) -> String { url.path.replacingOccurrences(of: home.path, with: "~") }
}

/// Garde-fou: refuse toute suppression hors des zones prevues, sur un dossier essentiel ou dans la zone protegee.
enum SafetyGuard {
    private static let forbiddenInHome: Set<String> = {
        let h = Paths.home.path
        let names = ["", "/Library", "/Library/Caches", "/Library/Logs", "/Library/Application Support",
                     "/Library/Preferences", "/Library/Containers", "/Library/Group Containers",
                     "/Documents", "/Desktop", "/Downloads", "/Pictures", "/Movies", "/Music",
                     "/Applications", "/.Trash", "/Library/Mobile Documents", "/Library/Keychains",
                     "/Library/LaunchAgents", "/Library/Safari", "/Library/Mail", "/Library/Messages", "/Library/Photos"]
        return Set(names.map { h + $0 })
    }()

    /// Dossiers systeme qui ne doivent jamais partir eux-memes (seul leur contenu peut etre concerne).
    private static let forbiddenSystem: Set<String> = [
        "/Applications/Utilities", "/Library/Application Support", "/Library/Preferences", "/Library/LaunchAgents",
        "/Library/LaunchDaemons", "/Library/PrivilegedHelperTools", "/Library/Extensions", "/Library/Apple",
        "/Library/Frameworks", "/Library/Keychains", "/Library/Security", "/Library/SystemExtensions",
        "/Library/QuickLook", "/Library/Spotlight", "/Library/PreferencePanes", "/Library/Internet Plug-Ins",
        "/Library/Screen Savers", "/Library/Input Methods", "/Library/Audio", "/Library/Audio/Plug-Ins",
        "/Library/Audio/Plug-Ins/HAL", "/Library/Application Support/Apple",
    ]

    // MARK: Zone protegee (choisie par l'utilisateur)

    static let exclusionsKey = "protectedPaths"

    static var exclusions: [String] { UserDefaults.standard.stringArray(forKey: exclusionsKey) ?? [] }

    static func isExcluded(_ url: URL) -> Bool {
        isExcluded(url.standardizedFileURL.path, in: exclusions)
    }

    static func isExcluded(_ path: String, in list: [String]) -> Bool {
        list.contains { path == $0 || path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
    }

    // MARK: Verification

    static func canRemove(_ url: URL, allowOutsideHome: Bool = false) -> Bool {
        let path = url.standardizedFileURL.path
        // Le meme chemin une fois les liens symboliques des dossiers parents resolus: un lien ne peut pas servir de detour.
        let real = url.deletingLastPathComponent().resolvingSymlinksInPath()
            .appendingPathComponent(url.lastPathComponent).standardizedFileURL.path
        // La zone protegee est verifiee sur les deux chemins: un lien ne doit pas la contourner non plus.
        let list = exclusions
        return !isExcluded(path, in: list) && !isExcluded(real, in: list)
            && allowed(path, allowOutsideHome) && allowed(real, allowOutsideHome)
    }

    private static func allowed(_ path: String, _ allowOutsideHome: Bool) -> Bool {
        if path == "/" || path.contains("/../") || forbiddenInHome.contains(path) { return false }
        if path.contains("/Library/Keychains") || path.contains("/Library/Mobile Documents") { return false }
        let depth = path.split(separator: "/").count
        if path.hasPrefix(Paths.home.path + "/") { return depth >= 4 }
        guard allowOutsideHome, !forbiddenSystem.contains(path) else { return false }
        if path.hasPrefix("/Applications/") {
            // Les apps d'Apple (Safari, Pages...) ne partent jamais par Lustra.
            if path.hasSuffix(".app"), Bundle(path: path)?.bundleIdentifier?.hasPrefix("com.apple.") == true { return false }
            return depth >= 2
        }
        if path.hasPrefix("/Library/") { return depth >= 3 }
        return false
    }
}

/// Deplace des elements hors du dossier personnel vers la corbeille de l'utilisateur, avec une seule demande de mot de passe.
enum AdminTrash {
    struct Result {
        var moved: [URL] = []
        var failures: [String] = []
        var cancelled = false
    }

    static func move(_ urls: [URL], prompt: String) async -> Result {
        var result = Result()
        let allowed = urls.filter { SafetyGuard.canRemove($0, allowOutsideHome: true) }
        for url in urls where !allowed.contains(url) { result.failures.append("\(Paths.tilde(url)): protégé") }
        guard !allowed.isEmpty else { return result }

        let trash = Paths.home.appendingPathComponent(".Trash")
        let uid = getuid()
        let stamp = Int(Date().timeIntervalSince1970)
        var commands: [String] = []
        for (index, url) in allowed.enumerated() {
            if url.pathExtension == "plist", url.path.hasPrefix("/Library/LaunchDaemons/") {
                commands.append("/bin/launchctl bootout system \(Shell.quote(url.path)) 2>/dev/null")
            }
            if url.pathExtension == "plist", url.path.hasPrefix("/Library/LaunchAgents/") {
                commands.append("/bin/launchctl bootout gui/\(uid) \(Shell.quote(url.path)) 2>/dev/null")
            }
            let dest = trashName(for: url, in: trash, stamp: stamp, index: index).path
            // -n: ne jamais ecraser un element deja present dans la corbeille.
            commands.append("/bin/mv -n \(Shell.quote(url.path)) \(Shell.quote(dest)) && /usr/sbin/chown -R \(uid) \(Shell.quote(dest))")
        }
        let (ok, out) = await Shell.runAsAdmin(commands.joined(separator: "; ") + "; true", prompt: prompt)
        if !ok {
            result.cancelled = out == "Annulé"
            if !result.cancelled { result.failures.append(out) }
            return result
        }
        // On verifie sur le disque plutot que de faire confiance au code de retour.
        for url in allowed {
            if FileOps.exists(url) { result.failures.append("\(Paths.tilde(url)): non déplacé") } else { result.moved.append(url) }
        }
        return result
    }

    /// Nom unique dans la corbeille qui garde l'extension ("Foo.app" -> "Foo 1730000000-2.app"),
    /// pour que deux elements du meme nom ne s'ecrasent pas et que l'app reste reconnaissable.
    static func trashName(for url: URL, in trash: URL, stamp: Int, index: Int) -> URL {
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        let name = "\(base) \(stamp)-\(index)" + (ext.isEmpty ? "" : ".\(ext)")
        return trash.appendingPathComponent(name)
    }
}

enum FileOps {
    static let sizeKeys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isDirectoryKey, .isSymbolicLinkKey]

    /// Taille sur disque (fichier ou dossier, sans suivre les liens symboliques).
    static func size(of url: URL, cancel: (() -> Bool)? = nil) -> Int64 {
        guard let v = try? url.resourceValues(forKeys: sizeKeys) else { return 0 }
        if v.isSymbolicLink == true { return 0 }
        if v.isDirectory != true { return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0) }
        var total: Int64 = 0
        var count = 0
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(sizeKeys), options: [], errorHandler: { _, _ in true })
        while let item = e?.nextObject() as? URL {
            count += 1
            if count % 2000 == 0, cancel?() == true { break }
            guard let iv = try? item.resourceValues(forKeys: sizeKeys), iv.isSymbolicLink != true, iv.isDirectory != true else { continue }
            total += Int64(iv.totalFileAllocatedSize ?? iv.fileAllocatedSize ?? 0)
        }
        return total
    }

    /// Calcule les tailles de plusieurs elements en parallele.
    static func sizes(of urls: [URL]) async -> [URL: Int64] {
        await withTaskGroup(of: (URL, Int64).self) { group in
            var result: [URL: Int64] = [:]
            var iterator = urls.makeIterator()
            let width = max(2, ProcessInfo.processInfo.activeProcessorCount)
            for _ in 0..<width {
                guard let url = iterator.next() else { break }
                group.addTask { (url, size(of: url) ) }
            }
            while let (url, size) = await group.next() {
                result[url] = size
                if let next = iterator.next() { group.addTask { (next, Self.size(of: next)) } }
            }
            return result
        }
    }

    static func children(_ url: URL, hidden: Bool = true) -> [URL] {
        let opts: FileManager.DirectoryEnumerationOptions = hidden ? [] : [.skipsHiddenFiles]
        return (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(sizeKeys), options: opts)) ?? []
    }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    static func isReadable(_ url: URL) -> Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
    }

    enum Mode { case delete, trash }

    struct Outcome {
        var removed = 0
        var freed: Int64 = 0
        var failures: [String] = []
    }

    static func remove(_ items: [(url: URL, size: Int64)], mode: Mode) -> Outcome {
        var outcome = Outcome()
        for item in items {
            guard SafetyGuard.canRemove(item.url) else {
                outcome.failures.append("\(Paths.tilde(item.url)): protégé")
                continue
            }
            do {
                switch mode {
                case .delete: try FileManager.default.removeItem(at: item.url)
                case .trash: try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                }
                outcome.removed += 1
                outcome.freed += item.size
            } catch {
                outcome.failures.append("\(Paths.tilde(item.url)): \((error as NSError).localizedDescription)")
            }
        }
        return outcome
    }

    static func runningBundleIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    static func runningAppNames() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.localizedName))
    }

    static func appExists(bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }
}

/// Commandes systeme.
enum Shell {
    @discardableResult
    static func run(_ launchPath: String, _ args: [String], environment: [String: String]? = nil) async -> (Int32, String) {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: launchPath)
                p.arguments = args
                p.standardInput = FileHandle.nullDevice
                if let environment { p.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 } }
                let pipe = Pipe()
                p.standardOutput = pipe
                p.standardError = pipe
                do {
                    try p.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()
                    cont.resume(returning: (p.terminationStatus, String(decoding: data, as: UTF8.self)))
                } catch {
                    cont.resume(returning: (-1, error.localizedDescription))
                }
            }
        }
    }

    /// Execute une commande avec la fenetre de mot de passe administrateur de macOS.
    static func runAsAdmin(_ command: String, prompt: String) async -> (Bool, String) {
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        // Le message vient parfois d'un nom d'app: on n'y garde aucun caractere special d'AppleScript.
        let safePrompt = prompt.replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\\", with: "")
        let source = "do shell script \"\(escaped)\" with prompt \"\(safePrompt)\" with administrator privileges"
        let (code, out) = await run("/usr/bin/osascript", ["-e", source])
        let text = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return (code == 0, text.contains("-128") ? "Annulé" : text)
    }

    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
