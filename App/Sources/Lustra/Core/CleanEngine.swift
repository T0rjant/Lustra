import Foundation

/// Element supprimable trouve par l'analyse.
struct CleanItem: Identifiable, Hashable {
    let url: URL
    var size: Int64
    var note: String?
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

/// Categorie de nettoyage: ou chercher, comment supprimer, cochee ou non par defaut.
struct CleanCategory: Identifiable {
    enum Kind: String, CaseIterable {
        case userCaches, logs, browsers, devTools, appCaches, mail, iosUpdates, trash, iosBackups, leftovers
    }

    let kind: Kind
    var items: [CleanItem] = []
    var skipped: [String] = []
    var id: Kind { kind }
    var total: Int64 { items.reduce(0) { $0 + $1.size } }

    var title: String {
        switch kind {
        case .userCaches: "Caches des applications"
        case .logs: "Journaux et rapports de plantage"
        case .browsers: "Caches des navigateurs"
        case .devTools: "Outils de développement"
        case .appCaches: "Caches web des applications"
        case .mail: "Pièces jointes de Mail"
        case .iosUpdates: "Mises à jour iPhone/iPad"
        case .trash: "Corbeille"
        case .iosBackups: "Sauvegardes iPhone/iPad"
        case .leftovers: "Restes d'applications supprimées"
        }
    }

    var detail: String {
        switch kind {
        case .userCaches: "Fichiers temporaires recréés automatiquement par les apps."
        case .logs: "Historiques techniques et rapports de plantage."
        case .browsers: "Cache de Safari, Chrome, Firefox, Brave, Edge, Arc... (navigateurs fermés uniquement)."
        case .devTools: "DerivedData Xcode, caches npm, Homebrew, pip, Gradle, Cargo, VS Code..."
        case .appCaches: "Caches de Slack, Discord, Spotify, Teams et autres apps web."
        case .mail: "Copies locales des pièces jointes ouvertes dans Mail."
        case .iosUpdates: "Fichiers de mise à jour iOS déjà installés."
        case .trash: "Éléments déjà dans la corbeille (suppression définitive)."
        case .iosBackups: "À vérifier: ces sauvegardes peuvent etre les seules copies de vos données."
        case .leftovers: "À vérifier: préférences et données d'apps qui ne sont plus installées. Mis à la corbeille."
        }
    }

    var icon: String {
        switch kind {
        case .userCaches: "archivebox"
        case .logs: "doc.text"
        case .browsers: "globe"
        case .devTools: "hammer"
        case .appCaches: "app.badge"
        case .mail: "envelope"
        case .iosUpdates: "iphone.and.arrow.forward"
        case .trash: "trash"
        case .iosBackups: "externaldrive.badge.timemachine"
        case .leftovers: "puzzlepiece.extension"
        }
    }

    /// Les categories risquees ne sont pas cochees par defaut.
    var selectedByDefault: Bool { ![.iosBackups, .leftovers].contains(kind) }
    var mode: FileOps.Mode { kind == .leftovers || kind == .iosBackups ? .trash : .delete }
}

/// Moteur de nettoyage natif de Lustra.
enum CleanEngine {
    // MARK: Regles

    /// Dossiers de ~/Library/Caches jamais touches (etat systeme, iCloud, telechargements en cours).
    static let protectedCaches: Set<String> = [
        "CloudKit", "com.apple.bird", "com.apple.akd", "com.apple.nsurlsessiond", "com.apple.containermanagerd",
        "com.apple.HomeKit", "FamilyCircle", "com.apple.FamilyCircle", "com.apple.findmy.fmipcore",
        "com.apple.icloud.fmfd", "com.apple.passd", "com.apple.ap.adprivacyd", "com.apple.homed",
        "com.apple.Music", "com.apple.iTunes", "com.apple.podcasts", "com.apple.appstore",
        "com.apple.SoftwareUpdate", "com.apple.amsengagementd", "Lustra", "fr.lustra.app",
    ]

    struct Chromium { let name: String; let bundle: String; let support: String; let caches: String }
    static let chromium: [Chromium] = [
        .init(name: "Chrome", bundle: "com.google.Chrome", support: "Google/Chrome", caches: "Google"),
        .init(name: "Brave", bundle: "com.brave.Browser", support: "BraveSoftware/Brave-Browser", caches: "BraveSoftware"),
        .init(name: "Edge", bundle: "com.microsoft.edgemac", support: "Microsoft Edge", caches: "Microsoft Edge"),
        .init(name: "Arc", bundle: "company.thebrowser.Browser", support: "Arc/User Data", caches: "Arc"),
        .init(name: "Vivaldi", bundle: "com.vivaldi.Vivaldi", support: "Vivaldi", caches: "Vivaldi"),
        .init(name: "Opera", bundle: "com.operasoftware.Opera", support: "com.operasoftware.Opera", caches: "com.operasoftware.Opera"),
    ]
    static let chromiumCacheDirs = ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache",
                                    "Service Worker/CacheStorage", "Service Worker/ScriptCache"]
    static let chromiumRootCaches = ["GrShaderCache", "ShaderCache", "GraphiteDawnCache"]

    struct DevCache { let label: String; let path: String; let app: String? }
    static let devCaches: [DevCache] = [
        .init(label: "Xcode DerivedData", path: "Library/Developer/Xcode/DerivedData", app: "com.apple.dt.Xcode"),
        .init(label: "Caches des simulateurs", path: "Library/Developer/CoreSimulator/Caches", app: "com.apple.iphonesimulator"),
        .init(label: "Cache Xcode", path: "Library/Caches/com.apple.dt.Xcode", app: "com.apple.dt.Xcode"),
        .init(label: "npm", path: ".npm/_cacache", app: nil),
        .init(label: "Yarn", path: "Library/Caches/Yarn", app: nil),
        .init(label: "pip", path: "Library/Caches/pip", app: nil),
        .init(label: "Homebrew", path: "Library/Caches/Homebrew", app: nil),
        .init(label: "CocoaPods", path: "Library/Caches/CocoaPods", app: nil),
        .init(label: "Swift Package Manager", path: "Library/Caches/org.swift.swiftpm", app: nil),
        .init(label: "Go", path: "Library/Caches/go-build", app: nil),
        .init(label: "Gradle", path: ".gradle/caches", app: nil),
        .init(label: "Cargo", path: ".cargo/registry/cache", app: nil),
        .init(label: "JetBrains", path: "Library/Caches/JetBrains", app: nil),
        .init(label: "VS Code (cache)", path: "Library/Application Support/Code/Cache", app: "com.microsoft.VSCode"),
        .init(label: "VS Code (données en cache)", path: "Library/Application Support/Code/CachedData", app: "com.microsoft.VSCode"),
        .init(label: "VS Code (extensions téléchargées)", path: "Library/Application Support/Code/CachedExtensionVSIXs", app: "com.microsoft.VSCode"),
        .init(label: "VS Code (code)", path: "Library/Application Support/Code/Code Cache", app: "com.microsoft.VSCode"),
        .init(label: "VS Code (journaux)", path: "Library/Application Support/Code/logs", app: "com.microsoft.VSCode"),
    ]

    /// Noms de ~/Library/Caches deja couverts par une autre categorie (evite de compter deux fois).
    static var claimedCacheNames: Set<String> {
        var names = Set(chromium.map(\.caches))
        names.formUnion(["Firefox", "com.apple.Safari", "Yarn", "pip", "Homebrew", "CocoaPods", "org.swift.swiftpm",
                         "go-build", "JetBrains", "com.apple.dt.Xcode"])
        return names
    }

    // MARK: Analyse

    static func scan(progress: @escaping @Sendable (String) -> Void) async -> [CleanCategory] {
        let running = await MainActor.run { (FileOps.runningBundleIDs(), FileOps.runningAppNames()) }
        var result: [CleanCategory] = []
        for kind in CleanCategory.Kind.allCases {
            if Task.isCancelled { break }
            var category = CleanCategory(kind: kind)
            progress(category.title)
            let (found, skipped, notes) = candidates(for: kind, runningIDs: running.0, runningNames: running.1)
            let urls = found.filter { !SafetyGuard.isExcluded($0) }
            let sizes = await FileOps.sizes(of: urls)
            category.items = urls.compactMap { url in
                let size = sizes[url] ?? 0
                guard size > 0 else { return nil }
                return CleanItem(url: url, size: size, note: notes[url])
            }
            .sorted { $0.size > $1.size }
            category.skipped = skipped
            result.append(category)
        }
        return result
    }

    private static func candidates(for kind: CleanCategory.Kind, runningIDs: Set<String>, runningNames: Set<String>)
        -> (urls: [URL], skipped: [String], notes: [URL: String]) {
        let home = Paths.home
        var urls: [URL] = []
        var skipped: [String] = []
        var notes: [URL: String] = [:]

        switch kind {
        case .userCaches:
            let claimed = claimedCacheNames
            for url in FileOps.children(Paths.lib("Caches")) {
                let name = url.lastPathComponent
                if protectedCaches.contains(name) || claimed.contains(name) || name.hasPrefix(".") { continue }
                if runningIDs.contains(name) {
                    if !name.hasPrefix("com.apple.") { skipped.append("\(name) (application ouverte)") }
                    continue
                }
                urls.append(url)
            }

        case .logs:
            urls = FileOps.children(Paths.lib("Logs")).filter { $0.lastPathComponent != "Lustra" }

        case .browsers:
            for b in chromium {
                let support = Paths.lib("Application Support/\(b.support)")
                let cache = Paths.lib("Caches/\(b.caches)")
                guard FileOps.exists(support) || FileOps.exists(cache) else { continue }
                if runningIDs.contains(b.bundle) { skipped.append("\(b.name) (fermez le navigateur)"); continue }
                if FileOps.exists(cache) { urls.append(cache); notes[cache] = b.name }
                for dir in chromiumRootCaches {
                    let u = support.appendingPathComponent(dir)
                    if FileOps.exists(u) { urls.append(u); notes[u] = b.name }
                }
                for profile in FileOps.children(support) where profile.lastPathComponent == "Default" || profile.lastPathComponent.hasPrefix("Profile ") {
                    for dir in chromiumCacheDirs {
                        let u = profile.appendingPathComponent(dir)
                        if FileOps.exists(u) { urls.append(u); notes[u] = "\(b.name) - \(profile.lastPathComponent)" }
                    }
                }
            }
            let firefox = Paths.lib("Caches/Firefox")
            if FileOps.exists(firefox) {
                if runningIDs.contains("org.mozilla.firefox") { skipped.append("Firefox (fermez le navigateur)") }
                else { urls.append(firefox); notes[firefox] = "Firefox" }
            }
            let safari = Paths.lib("Caches/com.apple.Safari")
            if FileOps.exists(safari) {
                if runningIDs.contains("com.apple.Safari") { skipped.append("Safari (fermez le navigateur)") }
                else { urls.append(safari); notes[safari] = "Safari" }
            }

        case .devTools:
            for d in devCaches {
                let u = home.appendingPathComponent(d.path)
                guard FileOps.exists(u) else { continue }
                if let app = d.app, runningIDs.contains(app) { skipped.append("\(d.label) (application ouverte)"); continue }
                urls.append(u)
                notes[u] = d.label
            }

        case .appCaches:
            let skipFolders: Set<String> = Set(chromium.map { String($0.support.split(separator: "/")[0]) })
                .union(["Code", "Arc", "Google", "Firefox", "MobileSync", "Lustra"])
            let names = ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache", "Service Worker/CacheStorage"]
            for app in FileOps.children(Paths.lib("Application Support")) where !skipFolders.contains(app.lastPathComponent) {
                let found = names.map { app.appendingPathComponent($0) }.filter(FileOps.exists)
                guard !found.isEmpty else { continue }
                if runningNames.contains(app.lastPathComponent) { skipped.append("\(app.lastPathComponent) (application ouverte)"); continue }
                for u in found { urls.append(u); notes[u] = app.lastPathComponent }
            }

        case .mail:
            let dir = Paths.lib("Containers/com.apple.mail/Data/Library/Mail Downloads")
            if runningIDs.contains("com.apple.mail") { skipped.append("Mail (application ouverte)") }
            else { urls = FileOps.children(dir) }

        case .iosUpdates:
            for name in ["iPhone Software Updates", "iPad Software Updates", "iPod Software Updates"] {
                urls += FileOps.children(Paths.lib("iTunes/\(name)"))
            }

        case .trash:
            let trash = home.appendingPathComponent(".Trash")
            if !FileOps.isReadable(trash) { skipped.append("Accès complet au disque nécessaire pour lire la corbeille") }
            urls = FileOps.children(trash).filter { $0.lastPathComponent != ".DS_Store" }

        case .iosBackups:
            urls = FileOps.children(Paths.lib("Application Support/MobileSync/Backup"))

        case .leftovers:
            urls = leftoverCandidates(notes: &notes)
        }
        return (urls, skipped, notes)
    }

    /// Fichiers rattaches a un identifiant d'app qui n'est plus installee.
    private static func leftoverCandidates(notes: inout [URL: String]) -> [URL] {
        var found: [URL] = []
        var known: [String: Bool] = [:]
        func installed(_ id: String) -> Bool {
            if let v = known[id] { return v }
            let v = FileOps.appExists(bundleID: id)
            known[id] = v
            return v
        }
        func looksLikeBundleID(_ s: String) -> Bool {
            let parts = s.split(separator: ".")
            return parts.count >= 3 && !s.hasPrefix("com.apple.") && !s.contains(" ") && parts.allSatisfy { !$0.isEmpty }
        }

        for url in FileOps.children(Paths.lib("Saved Application State")) where url.pathExtension == "savedState" {
            let id = url.deletingPathExtension().lastPathComponent
            if looksLikeBundleID(id), !installed(id) { found.append(url); notes[url] = "État de fenêtres" }
        }
        for url in FileOps.children(Paths.lib("Preferences")) where url.pathExtension == "plist" {
            let id = url.deletingPathExtension().lastPathComponent
            if looksLikeBundleID(id), !installed(id) { found.append(url); notes[url] = "Préférences" }
        }
        for url in FileOps.children(Paths.lib("Containers")) {
            let id = url.lastPathComponent
            if looksLikeBundleID(id), !installed(id) { found.append(url); notes[url] = "Conteneur" }
        }
        for sub in ["Application Support", "HTTPStorages", "WebKit"] {
            for url in FileOps.children(Paths.lib(sub)) {
                let id = url.lastPathComponent
                if looksLikeBundleID(id), !installed(id), !id.hasPrefix("fr.lustra") { found.append(url); notes[url] = sub }
            }
        }
        return found
    }

    // MARK: Nettoyage

    static func clean(_ categories: [CleanCategory], selection: Set<URL>) -> FileOps.Outcome {
        var total = FileOps.Outcome()
        for category in categories {
            let chosen = category.items.filter { selection.contains($0.url) }.map { ($0.url, $0.size) }
            guard !chosen.isEmpty else { continue }
            let outcome = FileOps.remove(chosen, mode: category.mode)
            total.removed += outcome.removed
            total.freed += outcome.freed
            total.failures += outcome.failures
        }
        return total
    }
}
