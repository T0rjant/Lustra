import Foundation

/// Module installe dans macOS: aperçu Quick Look, importateur Spotlight, panneau de reglages, extension d'app...
struct ExtensionItem: Identifiable, Hashable {
    enum Kind: String, CaseIterable {
        case appExtension = "Extensions d'apps"
        case quickLook = "Aperçus Quick Look"
        case spotlight = "Importateurs Spotlight"
        case prefPane = "Panneaux de réglages"
        case internetPlugin = "Modules de navigateur"
        case screenSaver = "Économiseurs d'écran"
        case inputMethod = "Méthodes de saisie"
        case service = "Services"
        case audio = "Pilotes audio"

        var icon: String {
            switch self {
            case .appExtension: "puzzlepiece.extension"
            case .quickLook: "eye"
            case .spotlight: "magnifyingglass"
            case .prefPane: "gearshape"
            case .internetPlugin: "globe"
            case .screenSaver: "sparkles.tv"
            case .inputMethod: "keyboard"
            case .service: "gearshape.2"
            case .audio: "speaker.wave.2"
            }
        }

        /// Sous-dossier de Library pour les modules sous forme de fichier.
        var folder: String? {
            switch self {
            case .appExtension: nil
            case .quickLook: "QuickLook"
            case .spotlight: "Spotlight"
            case .prefPane: "PreferencePanes"
            case .internetPlugin: "Internet Plug-Ins"
            case .screenSaver: "Screen Savers"
            case .inputMethod: "Input Methods"
            case .service: "Services"
            case .audio: "Audio/Plug-Ins/HAL"
            }
        }
    }

    let url: URL
    let name: String
    let identifier: String?
    let kind: Kind
    /// Pour les extensions d'apps: l'app qui la fournit.
    var host: String?
    var enabled = true
    var system: Bool { !url.path.hasPrefix(Paths.home.path + "/") }
    var id: URL { url }
}

enum ExtensionScanner {
    static func scan() async -> [ExtensionItem] {
        var items: [ExtensionItem] = []
        for kind in ExtensionItem.Kind.allCases {
            guard let folder = kind.folder else { continue }
            for root in [Paths.library, URL(fileURLWithPath: "/Library")] {
                for url in FileOps.children(root.appendingPathComponent(folder), hidden: false) {
                    let bundle = Bundle(url: url)
                    let id = bundle?.bundleIdentifier
                    if id?.hasPrefix("com.apple.") == true { continue }
                    let name = (bundle?.infoDictionary?["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
                    items.append(ExtensionItem(url: url, name: name, identifier: id, kind: kind))
                }
            }
        }
        return items + (await appExtensions())
    }

    /// Extensions fournies par les apps (Finder, partage, widgets, Safari...), via PlugInKit.
    static func appExtensions() async -> [ExtensionItem] {
        let (code, out) = await Shell.run("/usr/bin/pluginkit", ["-m", "-A", "-v"])
        guard code == 0 else { return [] }
        var seen = Set<String>()
        return out.split(separator: "\n").compactMap { line -> ExtensionItem? in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 4 else { return nil }
            let head = String(fields[0])
            let path = String(fields[3])
            guard path.hasPrefix("/"), !path.hasPrefix("/System/"), !path.hasPrefix("/Library/Apple/") else { return nil }
            let election = head.first ?? " "
            let rawID = head.dropFirst().trimmingCharacters(in: .whitespaces)
            let id = rawID.split(separator: "(").first.map(String.init) ?? rawID
            guard !id.hasPrefix("com.apple."), seen.insert(id).inserted else { return nil }
            let url = URL(fileURLWithPath: path)
            let bundle = Bundle(url: url)
            let name = (bundle?.infoDictionary?["CFBundleDisplayName"] as? String) ?? (bundle?.infoDictionary?["CFBundleName"] as? String)
                ?? url.deletingPathExtension().lastPathComponent
            let host = path.range(of: ".app/").map { URL(fileURLWithPath: String(path[..<$0.lowerBound]) + ".app").deletingPathExtension().lastPathComponent }
            return ExtensionItem(url: url, name: name, identifier: id, kind: .appExtension, host: host, enabled: election != "-")
        }
        .sorted { ($0.host ?? "", $0.name) < ($1.host ?? "", $1.name) }
    }

    /// Active ou desactive une extension d'app (reversible, sans rien supprimer).
    static func setEnabled(_ item: ExtensionItem, _ enabled: Bool) async -> Bool {
        guard let id = item.identifier, item.kind == .appExtension else { return false }
        return await Shell.run("/usr/bin/pluginkit", ["-e", enabled ? "use" : "ignore", "-i", id]).0 == 0
    }
}
