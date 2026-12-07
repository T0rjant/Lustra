import AppKit
import Foundation

/// Traces d'activite effacables. Rien n'est coche par defaut quand l'effacement a un effet visible
/// (cookies = deconnexion des sites, historique perdu).
struct PrivacyItem: Identifiable {
    enum Kind: String { case recents, downloadsLog, clipboard, shellHistory, browserHistory, cookies }

    let kind: Kind
    var files: [URL] = []
    var size: Int64 = 0
    var notes: [String] = []
    var id: Kind { kind }

    var title: String {
        switch kind {
        case .recents: "Éléments récents"
        case .downloadsLog: "Journal des téléchargements"
        case .clipboard: "Presse-papiers"
        case .shellHistory: "Historique du Terminal"
        case .browserHistory: "Historique des navigateurs"
        case .cookies: "Cookies des navigateurs"
        }
    }

    var detail: String {
        switch kind {
        case .recents: "Documents, apps et serveurs récents du menu Pomme et des apps."
        case .downloadsLog: "macOS garde la trace de chaque fichier téléchargé depuis des années."
        case .clipboard: "Le dernier texte ou fichier copié (mot de passe, adresse...)."
        case .shellHistory: "Commandes tapées dans le Terminal (zsh, bash, Python, Node)."
        case .browserHistory: "Sites visités dans Safari, Chrome, Brave, Edge, Arc... L'historique de Firefox est lié aux favoris: non touché."
        case .cookies: "Vous serez déconnecté de tous les sites. Navigateurs fermés uniquement."
        }
    }

    var icon: String {
        switch kind {
        case .recents: "clock"
        case .downloadsLog: "list.bullet.rectangle"
        case .clipboard: "doc.on.clipboard"
        case .shellHistory: "terminal"
        case .browserHistory: "globe"
        case .cookies: "birthday.cake"
        }
    }

    var selectedByDefault: Bool { [.recents, .downloadsLog].contains(kind) }
    var hasContent: Bool { kind == .clipboard ? NSPasteboard.general.pasteboardItems?.isEmpty == false : !files.isEmpty }
}

enum PrivacyScanner {
    static let quarantineDB = Paths.lib("Preferences/com.apple.LaunchServices.QuarantineEventsV2")
    static let shellFiles = [".zsh_history", ".bash_history", ".python_history", ".node_repl_history", ".lesshst", ".sqlite_history"]
    static let chromiumHistory = ["History", "History-journal", "Visited Links", "Top Sites", "Top Sites-journal", "Shortcuts", "Shortcuts-journal"]
    static let chromiumCookies = ["Cookies", "Cookies-journal", "Network/Cookies", "Network/Cookies-journal"]

    @MainActor
    static func scan() async -> [PrivacyItem] {
        let running = FileOps.runningBundleIDs()
        return await Task.detached(priority: .userInitiated) { build(running: running) }.value
    }

    nonisolated static func build(running: Set<String>) -> [PrivacyItem] {
        var items: [PrivacyItem] = []

        var recents = PrivacyItem(kind: .recents)
        let shared = Paths.lib("Application Support/com.apple.sharedfilelist")
        if !FileOps.isReadable(shared) { recents.notes.append("Accès complet au disque nécessaire") }
        let e = FileManager.default.enumerator(at: shared, includingPropertiesForKeys: nil, options: [], errorHandler: { _, _ in true })
        while let url = e?.nextObject() as? URL {
            // Uniquement les listes "recents": les favoris de la barre laterale du Finder ne sont pas touches.
            let isRecentList = url.lastPathComponent.contains("Recent") && url.pathExtension.hasPrefix("sfl")
            let inRecentDocs = url.deletingLastPathComponent().lastPathComponent == "com.apple.LSSharedFileList.ApplicationRecentDocuments"
            if (isRecentList || inRecentDocs) && url.pathExtension.hasPrefix("sfl") { recents.files.append(url) }
        }
        items.append(recents)

        var downloads = PrivacyItem(kind: .downloadsLog)
        if FileOps.exists(quarantineDB) { downloads.files = [quarantineDB] }
        items.append(downloads)

        items.append(PrivacyItem(kind: .clipboard))

        var shell = PrivacyItem(kind: .shellHistory)
        shell.files = shellFiles.map { Paths.home.appendingPathComponent($0) }.filter(FileOps.exists)
        shell.files += FileOps.children(Paths.home.appendingPathComponent(".zsh_sessions"))
        items.append(shell)

        var history = PrivacyItem(kind: .browserHistory)
        var cookies = PrivacyItem(kind: .cookies)
        for b in CleanEngine.chromium {
            let support = Paths.lib("Application Support/\(b.support)")
            let profiles = FileOps.children(support).filter { $0.lastPathComponent == "Default" || $0.lastPathComponent.hasPrefix("Profile ") }
            guard !profiles.isEmpty else { continue }
            if running.contains(b.bundle) {
                history.notes.append("\(b.name) ouvert: ignoré")
                cookies.notes.append("\(b.name) ouvert: ignoré")
                continue
            }
            for profile in profiles {
                history.files += chromiumHistory.map { profile.appendingPathComponent($0) }.filter(FileOps.exists)
                cookies.files += chromiumCookies.map { profile.appendingPathComponent($0) }.filter(FileOps.exists)
            }
        }
        if running.contains("com.apple.Safari") {
            history.notes.append("Safari ouvert: ignoré")
            cookies.notes.append("Safari ouvert: ignoré")
        } else {
            let safari = Paths.lib("Safari")
            if FileOps.exists(safari), !FileOps.isReadable(safari) { history.notes.append("Safari: accès complet au disque nécessaire") }
            history.files += ["History.db", "History.db-wal", "History.db-shm"].map { safari.appendingPathComponent($0) }.filter(FileOps.exists)
            cookies.files += [Paths.lib("Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies"),
                              Paths.lib("Cookies/Cookies.binarycookies")].filter(FileOps.exists)
        }
        let firefox = Paths.lib("Application Support/Firefox/Profiles")
        if running.contains("org.mozilla.firefox") {
            cookies.notes.append("Firefox ouvert: ignoré")
        } else {
            for profile in FileOps.children(firefox) {
                cookies.files += ["cookies.sqlite", "cookies.sqlite-wal"].map { profile.appendingPathComponent($0) }.filter(FileOps.exists)
            }
        }
        items.append(history)
        items.append(cookies)

        return items.map { item in
            var item = item
            item.size = item.files.reduce(0) { $0 + FileOps.size(of: $1) }
            return item
        }
    }

    /// Efface les elements choisis. Les historiques du Terminal sont vides (pas supprimes) pour ne rien casser.
    @MainActor
    static func clean(_ items: [PrivacyItem]) async -> FileOps.Outcome {
        var outcome = FileOps.Outcome()
        for var item in items {
            item.files.removeAll(where: SafetyGuard.isExcluded)
            switch item.kind {
            case .clipboard:
                NSPasteboard.general.clearContents()
                outcome.removed += 1
            case .downloadsLog:
                guard !item.files.isEmpty else { continue }
                let (code, out) = await Shell.run("/usr/bin/sqlite3", [quarantineDB.path, "DELETE FROM LSQuarantineEvent; VACUUM;"])
                if code == 0 { outcome.removed += 1; outcome.freed += item.size } else { outcome.failures.append("Journal des téléchargements: \(out)") }
            case .shellHistory:
                for url in item.files {
                    if url.deletingLastPathComponent().path == Paths.home.path, shellFiles.contains(url.lastPathComponent) {
                        do {
                            try Data().write(to: url)
                            outcome.removed += 1
                        } catch {
                            outcome.failures.append("\(Paths.tilde(url)): \(error.localizedDescription)")
                        }
                    } else {
                        let o = FileOps.remove([(url, 0)], mode: .delete)
                        outcome.removed += o.removed
                        outcome.failures += o.failures
                    }
                }
            case .recents, .browserHistory, .cookies:
                let o = FileOps.remove(item.files.map { ($0, FileOps.size(of: $0)) }, mode: .delete)
                outcome.removed += o.removed
                outcome.freed += o.freed
                outcome.failures += o.failures
                if item.kind == .recents { await Shell.run("/usr/bin/killall", ["sharedfilelistd"]) }
            }
        }
        History.record(kind: "Confidentialité", items: outcome.removed, bytes: outcome.freed)
        return outcome
    }
}
