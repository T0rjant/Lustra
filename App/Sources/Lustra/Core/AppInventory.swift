import AppKit
import Foundation

struct InstalledApp: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String?
    let version: String?
    var build: String?
    var size: Int64?
    var lastUsed: Date?
    var fromAppStore = false
    var id: URL { url }

    /// Pas ouverte depuis 90 jours (selon Spotlight).
    var unused: Bool { (lastUsed ?? .distantPast) < Date().addingTimeInterval(-90 * 86_400) }
}

struct RelatedFile: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let kind: String
    /// Hors du dossier personnel: necessite le mot de passe administrateur.
    let system: Bool
    var id: URL { url }
}

/// Inventaire des applications et recherche de leurs fichiers associes.
enum AppInventory {
    static func installedApps() -> [InstalledApp] {
        let roots = [URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: "/Applications/Utilities"),
                     Paths.home.appendingPathComponent("Applications")]
        var seen = Set<String>()
        var apps: [InstalledApp] = []
        func add(_ url: URL) {
            guard url.pathExtension == "app", seen.insert(url.path).inserted, let bundle = Bundle(url: url) else { return }
            let id = bundle.bundleIdentifier
            if id?.hasPrefix("com.apple.") == true { return }
            let info = bundle.infoDictionary ?? [:]
            let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
            apps.append(InstalledApp(url: url, name: name, bundleID: id, version: info["CFBundleShortVersionString"] as? String,
                                     build: info["CFBundleVersion"] as? String, lastUsed: lastUsed(url),
                                     fromAppStore: FileOps.exists(url.appendingPathComponent("Contents/_MASReceipt/receipt"))))
        }
        for root in roots {
            for url in FileOps.children(root, hidden: false) {
                if url.pathExtension == "app" { add(url) }
                else if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true, url.lastPathComponent != "Utilities" {
                    FileOps.children(url, hidden: false).forEach(add)
                }
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Derniere ouverture connue de Spotlight, sinon dernier acces au paquet.
    static func lastUsed(_ url: URL) -> Date? {
        if let item = MDItemCreateWithURL(nil, url as CFURL),
           let date = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date { return date }
        return (try? url.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate
    }

    /// Noms d'editeurs partages par plusieurs apps: jamais utilises pour retrouver des fichiers par le nom.
    static let vendorFolders: Set<String> = ["Apple", "Google", "Microsoft", "Adobe", "Mozilla", "JetBrains", "Oracle",
                                             "Autodesk", "Intel", "Logitech", "Steam", "com.apple"]

    /// Fichiers laisses par une app: preferences, caches, conteneurs, agents...
    static func relatedFiles(for app: InstalledApp) -> [RelatedFile] {
        let name = app.url.deletingPathExtension().lastPathComponent
        let ids = [app.bundleID].compactMap { $0 }
        var urls: [(URL, String, Bool)] = []

        func check(_ url: URL, _ kind: String, system: Bool = false) {
            if FileOps.exists(url) { urls.append((url, kind, system)) }
        }

        let lib = Paths.library
        let keys = vendorFolders.contains(name) || name.count < 3 ? ids : ids + [name]
        for key in keys {
            check(lib.appendingPathComponent("Application Support/\(key)"), "Données")
            check(lib.appendingPathComponent("Caches/\(key)"), "Cache")
            check(lib.appendingPathComponent("Logs/\(key)"), "Journaux")
            check(URL(fileURLWithPath: "/Library/Application Support/\(key)"), "Données système", system: true)
        }
        for id in ids {
            check(lib.appendingPathComponent("Preferences/\(id).plist"), "Préférences")
            check(lib.appendingPathComponent("Containers/\(id)"), "Conteneur")
            check(lib.appendingPathComponent("Application Scripts/\(id)"), "Scripts")
            check(lib.appendingPathComponent("Saved Application State/\(id).savedState"), "État des fenêtres")
            check(lib.appendingPathComponent("HTTPStorages/\(id)"), "Stockage web")
            check(lib.appendingPathComponent("HTTPStorages/\(id).binarycookies"), "Cookies")
            check(lib.appendingPathComponent("Cookies/\(id).binarycookies"), "Cookies")
            check(lib.appendingPathComponent("WebKit/\(id)"), "Données web")
            check(URL(fileURLWithPath: "/Library/Preferences/\(id).plist"), "Préférences système", system: true)

            for url in FileOps.children(lib.appendingPathComponent("Preferences/ByHost")) where url.lastPathComponent.hasPrefix(id + ".") {
                urls.append((url, "Préférences", false))
            }
            for url in FileOps.children(lib.appendingPathComponent("Group Containers")) where isGroupContainer(url.lastPathComponent, of: id) {
                urls.append((url, "Conteneur partagé", false))
            }
            for url in FileOps.children(lib.appendingPathComponent("LaunchAgents")) where belongs(url.lastPathComponent, to: id) {
                urls.append((url, "Agent de démarrage", false))
            }
            for dir in ["/Library/LaunchAgents", "/Library/LaunchDaemons", "/Library/PrivilegedHelperTools"] {
                for url in FileOps.children(URL(fileURLWithPath: dir)) where belongs(url.lastPathComponent, to: id) {
                    urls.append((url, "Service système", true))
                }
            }
        }

        var unique = Set<String>()
        return urls.filter { unique.insert($0.0.path).inserted }
            .map { RelatedFile(url: $0.0, size: FileOps.size(of: $0.0), kind: $0.1, system: $0.2) }
            .sorted { $0.size > $1.size }
    }

    /// Un fichier appartient a l'app si son nom est l'identifiant lui-meme ou commence par "identifiant.".
    /// "com.foo" ne doit pas attraper "com.foobar.helper.plist", qui est a une autre app.
    static func belongs(_ fileName: String, to id: String) -> Bool {
        guard !id.isEmpty else { return false }
        let stem = (fileName as NSString).deletingPathExtension
        return fileName == id || stem == id || fileName.hasPrefix(id + ".")
    }

    /// Conteneur partage: "<TEAMID>.<id>", "group.<id>" ou "<TEAMID>.group.<id>".
    static func isGroupContainer(_ name: String, of id: String) -> Bool {
        guard !id.isEmpty else { return false }
        return name == id || name == "group." + id || name.hasSuffix("." + id)
    }

    struct UninstallResult {
        var freed: Int64 = 0
        var failures: [String] = []
    }

    /// Quitte l'app, puis met l'app (sauf en reinitialisation) et les fichiers choisis a la corbeille.
    @MainActor
    static func uninstall(_ app: InstalledApp, files: [RelatedFile], keepApp: Bool = false) async -> UninstallResult {
        var result = UninstallResult()
        var removed = 0
        if let id = app.bundleID {
            for running in NSRunningApplication.runningApplications(withBundleIdentifier: id) { running.terminate() }
            try? await Task.sleep(for: .seconds(1))
        }
        // Les agents de l'utilisateur sont arretes avant d'aller a la corbeille, sinon ils tournent jusqu'au redemarrage.
        for file in files where !file.system && file.url.pathExtension == "plist"
            && file.url.deletingLastPathComponent().standardizedFileURL == Paths.lib("LaunchAgents").standardizedFileURL {
            await Shell.run("/bin/launchctl", ["bootout", "gui/\(getuid())", file.url.path])
        }

        let appSize = app.size ?? FileOps.size(of: app.url)
        var adminPaths: [URL] = []
        if !keepApp {
            if !SafetyGuard.canRemove(app.url, allowOutsideHome: true) {
                result.failures.append("\(app.name): emplacement protégé")
            } else if (try? FileManager.default.trashItem(at: app.url, resultingItemURL: nil)) != nil {
                result.freed += appSize
                removed += 1
            } else {
                adminPaths.append(app.url)
            }
        }

        for file in files where !file.system {
            if SafetyGuard.canRemove(file.url), (try? FileManager.default.trashItem(at: file.url, resultingItemURL: nil)) != nil {
                result.freed += file.size
                removed += 1
            } else {
                adminPaths.append(file.url)
            }
        }
        adminPaths += files.filter(\.system).map(\.url)

        if !adminPaths.isEmpty {
            let moved = await AdminTrash.move(adminPaths, prompt: keepApp ? "Lustra veut réinitialiser \(app.name)." : "Lustra veut désinstaller \(app.name).")
            let movedSet = Set(moved.moved)
            result.freed += files.filter { $0.system && movedSet.contains($0.url) }.reduce(0) { $0 + $1.size }
            if movedSet.contains(app.url) { result.freed += appSize }
            result.failures += moved.failures
            removed += moved.moved.count
        }
        // L'historique ne compte que ce qui a vraiment ete deplace.
        History.record(kind: keepApp ? "Réinitialisation de \(app.name)" : "Désinstallation de \(app.name)",
                       items: removed, bytes: result.freed)
        return result
    }
}
