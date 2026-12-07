#if DEBUG
import AppKit
import SwiftUI

/// Verification en developpement uniquement (rien n'est supprime):
/// - LUSTRA_SNAPSHOT_DIR=/chemin : capture chaque page en PNG + dimensions dans layout.txt
/// - LUSTRA_SELFTEST=1 : ecrit dans selftest.txt le resultat des analyses du moteur
@MainActor
enum DebugSnapshot {
    static func startIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["LUSTRA_SNAPSHOT_DIR"].map({ URL(fileURLWithPath: $0) }) else { return }
        let only = env["LUSTRA_SNAPSHOT_PAGES"]?.split(separator: ",").map(String.init)
        Task {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if env["LUSTRA_SELFTEST"] != nil { await selfTest(into: dir) }
            await snapshots(into: dir, only: only)
            NSApp.terminate(nil)
        }
    }

    private static func selfTest(into dir: URL) async {
        var out = ""
        // Suppression reelle sur un faux cache cree pour l'occasion.
        let fake = Paths.lib("Caches/lustra-selftest-cache")
        try? FileManager.default.createDirectory(at: fake, withIntermediateDirectories: true)
        try? Data(count: 2_000_000).write(to: fake.appendingPathComponent("blob.bin"))
        let probe = await CleanEngine.scan { _ in }
        let hit = probe.first { $0.kind == .userCaches }?.items.first { $0.url.path == fake.path }
        let found = hit != nil
        let outcome = CleanEngine.clean(probe, selection: Set([hit?.url].compactMap { $0 }))
        out += "Faux cache trouve=\(found) supprime=\(!FileOps.exists(fake)) removed=\(outcome.removed) freed=\(Fmt.bytes(outcome.freed))\n"
        out += "Garde-fou: home=\(SafetyGuard.canRemove(Paths.home)) library=\(SafetyGuard.canRemove(Paths.library)) caches=\(SafetyGuard.canRemove(Paths.lib("Caches"))) documents=\(SafetyGuard.canRemove(Paths.home.appendingPathComponent("Documents"))) etc=\(SafetyGuard.canRemove(URL(fileURLWithPath: "/etc/hosts")))\n"
        // Garde-fou v3: detour par lien symbolique, chemins systeme, zone protegee.
        let link = Paths.lib("Caches/lustra-selftest-link")
        try? FileManager.default.removeItem(at: link)
        try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/"))
        out += "Lien vers /: lien=\(SafetyGuard.canRemove(link)) via-lien=\(SafetyGuard.canRemove(link.appendingPathComponent("etc/hosts")))\n"
        try? FileManager.default.removeItem(at: link)
        let sys = ["/System/Library", "/usr/bin/ls", "/Library", "/Library/Application Support", "/Applications", "/Applications/Safari.app",
                   "/Library/Application Support/Foo", "/Library/LaunchDaemons/x.plist", "/Users/Shared/x"]
        out += "Hors dossier perso: " + sys.map { "\($0)=\(SafetyGuard.canRemove(URL(fileURLWithPath: $0), allowOutsideHome: true))" }.joined(separator: " ") + "\n"
        let saved = SafetyGuard.exclusions
        UserDefaults.standard.set([Paths.lib("Caches/com.example.keep").path], forKey: SafetyGuard.exclusionsKey)
        out += "Zone protégée: exclu=\(SafetyGuard.canRemove(Paths.lib("Caches/com.example.keep/a"))) voisin=\(SafetyGuard.canRemove(Paths.lib("Caches/com.example.keeper")))\n"
        UserDefaults.standard.set(saved, forKey: SafetyGuard.exclusionsKey)

        for check in await SecurityAudit.run() { out += "Sécurité \(check.id): \(check.status) - \(check.title)\n" }
        let labels = await LaunchItems.loadedLabels()
        let launch = LaunchItems.scan(loaded: labels)
        out += "Démarrage: \(launch.count) éléments\n"
        for item in launch.prefix(6) { out += "  [\(item.risk)] \(item.label) \(item.signature?.label ?? "-") \(item.reasons)\n" }
        let installed = AppInventory.installedApps()
        for name in ["Safari", "Telegram", "Dashlane", "Google Chrome"] {
            if let app = installed.first(where: { $0.name == name }) ?? (name == "Safari" ? InstalledApp(url: URL(fileURLWithPath: "/Applications/Safari.app"), name: "Safari", bundleID: nil, version: nil) : nil) {
                out += "Signature \(name): \(CodeSignature.check(app.url).label) notarisée=\(CodeSignature.isNotarized(app.url)) AppStore=\(app.fromAppStore) utilisée=\(Fmt.relativeDate(app.lastUsed))\n"
            }
        }
        let trust = await AppTrustScanner.scan(installed)
        out += "Apps à vérifier: \(trust.count) / \(installed.count)\n"
        for t in trust.prefix(8) { out += "  \(t.app.name): \(t.problem ?? "")\n" }
        out += "Apps inutilisées (90 j): \(installed.filter(\.unused).count)\n"
        let exts = await ExtensionScanner.scan()
        out += "Extensions: \(exts.count) " + Dictionary(grouping: exts, by: \.kind.rawValue).map { "\($0.key)=\($0.value.count)" }.joined(separator: ", ") + "\n"
        for e in exts.prefix(4) { out += "  \(e.name) [\(e.host ?? "-")] actif=\(e.enabled)\n" }
        for p in await PrivacyScanner.scan() { out += "Confidentialité \(p.kind): \(p.files.count) fichiers \(Fmt.bytes(p.size)) notes=\(p.notes)\n" }
        let upStart = Date()
        let updates = await UpdateChecker.checkApps(installed) {}
        out += "Mises à jour apps: \(updates.count) en \(String(format: "%.1f", Date().timeIntervalSince(upStart))) s (Sparkle=\(installed.filter { Bundle(url: $0.url)?.infoDictionary?["SUFeedURL"] != nil }.count), AppStore=\(installed.filter(\.fromAppStore).count))\n"
        for u in updates { out += "  \(u.name) \(u.current) -> \(u.latest) [\(u.source.rawValue)]\n" }
        for u in await UpdateChecker.checkSystem() { out += "  système: \(u.name) -> \(u.latest)\n" }

        let start = Date()
        let categories = await CleanEngine.scan { _ in }
        out += "CleanEngine.scan: \(String(format: "%.1f", Date().timeIntervalSince(start))) s\n"
        for c in categories {
            out += "  \(c.kind.rawValue): \(c.items.count) items, \(Fmt.bytes(c.total)), default=\(c.selectedByDefault), skipped=\(c.skipped)\n"
            for item in c.items.prefix(3) { out += "     - \(Paths.tilde(item.url)) \(Fmt.bytes(item.size)) \(item.note ?? "")\n" }
            for item in c.items where !SafetyGuard.canRemove(item.url) { out += "     !! garde-fou refuse: \(item.url.path)\n" }
        }
        let apps = AppInventory.installedApps()
        out += "Apps: \(apps.count)\n"
        for app in apps.prefix(3) {
            let files = AppInventory.relatedFiles(for: app)
            out += "  \(app.name) [\(app.bundleID ?? "-")]: \(files.count) fichiers lies\n"
            for f in files.prefix(4) { out += "     - \(f.kind) \(Paths.tilde(f.url)) \(Fmt.bytes(f.size))\n" }
        }
        // Dossier de projets a analyser: LUSTRA_SELFTEST_ROOT, sinon le premier dossier de projets trouve.
        let projects = ProcessInfo.processInfo.environment["LUSTRA_SELFTEST_ROOT"].map { URL(fileURLWithPath: $0) }
            ?? DevPurge.defaultRoots.first ?? Paths.home.appendingPathComponent("Desktop")
        let dev = await DevPurge.scan(roots: [projects], progress: Progress())
        out += "DevPurge (\(Paths.tilde(projects))): \(dev.count)\n"
        for d in dev.prefix(5) { out += "  \(Paths.tilde(d.url)) \(Fmt.bytes(d.size)) \(d.note ?? "")\n" }
        out += "Installeurs: \(FileScanner.installers().count)\n"
        let disk = await DiskScanner.scan(projects)
        out += "DiskScanner \(projects.lastPathComponent): \(disk.prefix(3).map { "\($0.name) \(Fmt.bytes($0.size))" })\n"
        try? out.write(to: dir.appendingPathComponent("selftest.txt"), atomically: true, encoding: .utf8)
    }

    private static func snapshots(into dir: URL, only: [String]?) async {
        try? await Task.sleep(for: .seconds(1))
        var report = ""
        for page in Page.allCases where only?.contains(page.rawValue) ?? true {
            NotificationCenter.default.post(name: .lustraShowPage, object: page.rawValue)
            try? await Task.sleep(for: .seconds(3))
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 500 }),
                  let view = window.contentView else { continue }
            let hosting = view.subviews.first ?? view
            report += "\(page.rawValue): window=\(window.frame.size) hosting=\(hosting.frame)\n"
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            // Fond opaque d'abord: sans lui, les couleurs semi-transparentes sont mal recomposees.
            if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = ctx
                window.effectiveAppearance.performAsCurrentDrawingAppearance {
                    NSColor.windowBackgroundColor.setFill()
                    NSRect(origin: .zero, size: rep.size).fill()
                }
                NSGraphicsContext.restoreGraphicsState()
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            let image = NSImage(size: view.bounds.size)
            image.addRepresentation(rep)
            if let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent("\(page.rawValue).png"))
            }
        }
        try? report.write(to: dir.appendingPathComponent("layout.txt"), atomically: true, encoding: .utf8)
    }
}

extension Notification.Name {
    static let lustraShowPage = Notification.Name("LustraShowPage")
}
#endif
