import Foundation

/// Mise a jour disponible pour une app, un paquet Homebrew ou macOS.
struct UpdateItem: Identifiable, Hashable {
    enum Source: String { case sparkle = "Site de l'éditeur", appStore = "App Store", homebrew = "Homebrew", system = "macOS" }

    let id: String
    let name: String
    let appURL: URL?
    let current: String
    let latest: String
    let source: Source
    /// Page a ouvrir pour mettre a jour (App Store, notes de version...).
    var link: URL?
    var brewCask = false
}

/// Verification des mises a jour, uniquement quand l'utilisateur la demande.
/// Reseau: HTTPS seulement, sans cookies ni cache, reponses limitees en taille.
enum UpdateChecker {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.httpAdditionalHeaders = ["User-Agent": "Lustra (macOS)"]
        return URLSession(configuration: config)
    }()
    private static let maxBytes = 4_000_000

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        candidate.compare(current, options: .numeric) == .orderedDescending
    }

    private static func fetch(_ url: URL) async -> Data? {
        guard url.scheme == "https" else { return nil }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count <= maxBytes else { return nil }
        return data
    }

    // MARK: Apps

    static func checkApps(_ apps: [InstalledApp], progress: @escaping @Sendable () -> Void) async -> [UpdateItem] {
        await withTaskGroup(of: UpdateItem?.self) { group in
            var iterator = apps.makeIterator()
            func next() -> Bool {
                guard let app = iterator.next() else { return false }
                group.addTask {
                    defer { progress() }
                    if app.fromAppStore { return await appStore(app) }
                    return await sparkle(app)
                }
                return true
            }
            for _ in 0..<6 where next() {}
            var found: [UpdateItem] = []
            while let result = await group.next() {
                if let result { found.append(result) }
                _ = next()
            }
            return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    /// Apps qui utilisent Sparkle: le flux (appcast) est declare dans leur Info.plist.
    private static func sparkle(_ app: InstalledApp) async -> UpdateItem? {
        guard let info = Bundle(url: app.url)?.infoDictionary,
              let feed = (info["SUFeedURL"] as? String).flatMap(URL.init(string:)),
              let data = await fetch(feed) else { return nil }
        let parser = AppcastParser()
        guard let best = parser.parse(data).filter(\.compatible).max(by: { a, b in
            isNewer(b.version ?? b.shortVersion ?? "0", than: a.version ?? a.shortVersion ?? "0")
        }) else { return nil }

        let currentShort = app.version ?? "0"
        // Versions affichees differentes: elles tranchent. Sinon on compare les numeros de build, comme Sparkle.
        let newer: Bool
        if let short = best.shortVersion, short != currentShort {
            newer = isNewer(short, than: currentShort)
        } else if let v = best.version, let build = app.build {
            newer = isNewer(v, than: build)
        } else {
            newer = false
        }
        guard newer else { return nil }
        return UpdateItem(id: app.url.path, name: app.name, appURL: app.url, current: currentShort,
                          latest: best.shortVersion ?? best.version ?? "?", source: .sparkle, link: best.notes)
    }

    /// Apps de l'App Store: API publique de recherche d'Apple.
    private static func appStore(_ app: InstalledApp) async -> UpdateItem? {
        guard let id = app.bundleID else { return nil }
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        let country = Locale.current.region?.identifier.lowercased() ?? "fr"
        components.queryItems = [.init(name: "bundleId", value: id), .init(name: "entity", value: "macSoftware"), .init(name: "country", value: country)]
        guard let url = components.url, let data = await fetch(url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = (json["results"] as? [[String: Any]])?.first,
              let latest = result["version"] as? String, let current = app.version,
              isNewer(latest, than: current) else { return nil }
        let link = (result["trackViewUrl"] as? String).flatMap { URL(string: $0.replacingOccurrences(of: "https://", with: "macappstore://")) }
        return UpdateItem(id: app.url.path, name: app.name, appURL: app.url, current: current, latest: latest, source: .appStore, link: link)
    }

    // MARK: Homebrew

    static var brewPath: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func checkHomebrew() async -> [UpdateItem] {
        guard let brew = brewPath else { return [] }
        let (code, out) = await Shell.run(brew, ["outdated", "--json=v2"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ANALYTICS": "1"])
        guard code == 0, let start = out.firstIndex(of: "{"),
              let json = try? JSONSerialization.jsonObject(with: Data(out[start...].utf8)) as? [String: Any] else { return [] }
        func versions(_ value: Any?) -> String {
            if let list = value as? [String] { return list.last ?? "?" }
            return value as? String ?? "?"
        }
        var items: [UpdateItem] = []
        for (key, cask) in [("formulae", false), ("casks", true)] {
            for entry in json[key] as? [[String: Any]] ?? [] {
                guard let name = entry["name"] as? String else { continue }
                items.append(UpdateItem(id: "brew:\(name)", name: name, appURL: nil, current: versions(entry["installed_versions"]),
                                        latest: versions(entry["current_version"]), source: .homebrew, brewCask: cask))
            }
        }
        return items
    }

    static func upgrade(_ item: UpdateItem) async -> (Bool, String) {
        guard let brew = brewPath, item.source == .homebrew else { return (false, "Homebrew introuvable") }
        let name = String(item.id.dropFirst("brew:".count))
        let args = item.brewCask ? ["upgrade", "--cask", name] : ["upgrade", name]
        let (code, out) = await Shell.run(brew, args, environment: ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ANALYTICS": "1"])
        return (code == 0, out)
    }

    // MARK: macOS

    static func checkSystem() async -> [UpdateItem] {
        let (_, out) = await Shell.run("/usr/sbin/softwareupdate", ["-l"])
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let current = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        return out.split(separator: "\n").compactMap { line in
            guard let titleRange = line.range(of: "Title: ") else { return nil }
            let fields = line[titleRange.upperBound...].components(separatedBy: ", ")
            let title = fields.first ?? "Mise à jour"
            let version = fields.first { $0.hasPrefix("Version: ") }?.replacingOccurrences(of: "Version: ", with: "") ?? ""
            return UpdateItem(id: "system:\(title)", name: title, appURL: nil, current: title.hasPrefix("macOS") ? current : "--",
                              latest: version, source: .system)
        }
    }
}

/// Lecture d'un flux Sparkle: une entree par version publiee.
final class AppcastParser: NSObject, XMLParserDelegate {
    struct Entry {
        var version: String?
        var shortVersion: String?
        var minimumSystem: String?
        var channel: String?
        var notes: URL?

        var compatible: Bool {
            if channel != nil { return false }
            guard let minimumSystem else { return true }
            let os = ProcessInfo.processInfo.operatingSystemVersion
            return !UpdateChecker.isNewer(minimumSystem, than: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)")
        }
    }

    private var entries: [Entry] = []
    private var current: Entry?
    private var text = ""

    func parse(_ data: Data) -> [Entry] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        parser.parse()
        return entries
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = Entry() }
        if name == "enclosure", var entry = current {
            entry.version = entry.version ?? attributes["sparkle:version"]
            entry.shortVersion = entry.shortVersion ?? attributes["sparkle:shortVersionString"]
            current = entry
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "item": if let current { entries.append(current) }; current = nil
        case "sparkle:version": current?.version = value
        case "sparkle:shortVersionString": current?.shortVersion = value
        case "sparkle:minimumSystemVersion": current?.minimumSystem = value
        case "sparkle:channel": current?.channel = value
        case "sparkle:releaseNotesLink", "sparkle:fullReleaseNotesLink":
            if current?.notes == nil, let url = URL(string: value), url.scheme == "https" { current?.notes = url }
        default: break
        }
        text = ""
    }
}
