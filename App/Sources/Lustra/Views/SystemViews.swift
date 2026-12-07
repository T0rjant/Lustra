import AppKit
import SwiftUI

// MARK: - Optimisation

struct OptimizeTask: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    /// Commande executee avec le mot de passe administrateur (regroupee en une seule demande).
    var adminCommand: String?
    /// Action sans privileges.
    var action: (() async -> Bool)?
    var recommended = true
}

struct OptimizeView: View {
    @State private var selected: Set<String> = []
    @State private var running = false
    @State private var results: [String: Bool] = [:]

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 12)]

    var body: some View {
        PageScaffold(page: .optimize, subtitle: "Les réparations qu'on cherche toujours dans Terminal, en un clic. Le cadenas : mot de passe demandé une seule fois.") {
            Button { run() } label: {
                if running { ProgressView().controlSize(.small) } else { Label("Lancer (\(selected.count))", systemImage: "bolt.fill") }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(selected.isEmpty || running)
        } content: {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Self.tasks) { task in
                        Card {
                            HStack(alignment: .top, spacing: 12) {
                                Toggle("", isOn: Binding(
                                    get: { selected.contains(task.id) },
                                    set: { if $0 { selected.insert(task.id) } else { selected.remove(task.id) } }
                                ))
                                .labelsHidden()
                                Image(systemName: task.icon).font(.title2).foregroundStyle(PageSection.speed.gradient).frame(width: 28)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 4) {
                                        Text(task.title).font(.headline)
                                        if task.adminCommand != nil { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary) }
                                        Spacer()
                                        if let ok = results[task.id] {
                                            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? .green : .red)
                                        }
                                    }
                                    Text(task.detail).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { if selected.isEmpty { selected = Set(Self.tasks.filter(\.recommended).map(\.id)) } }
    }

    private func run() {
        let chosen = Self.tasks.filter { selected.contains($0.id) }
        running = true
        results = [:]
        Task {
            for task in chosen {
                if let action = task.action { results[task.id] = await action() }
            }
            let admin = chosen.filter { $0.adminCommand != nil }
            if !admin.isEmpty {
                let script = admin.map { "( \($0.adminCommand!) )" }.joined(separator: "; ") + "; true"
                let (ok, _) = await Shell.runAsAdmin(script, prompt: "Lustra veut optimiser votre Mac.")
                for task in admin { results[task.id] = ok }
            }
            History.record(kind: "Optimisation", items: chosen.count, bytes: 0)
            running = false
        }
    }

    static let tasks: [OptimizeTask] = {
        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        return [
            OptimizeTask(id: "dns", title: "Vider le cache DNS", detail: "Corrige les sites qui ne s'ouvrent plus ou pointent vers une ancienne adresse.",
                         icon: "network", adminCommand: "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder"),
            OptimizeTask(id: "ram", title: "Libérer la mémoire", detail: "Vide la mémoire inactive. Utile après avoir fermé de grosses applications.",
                         icon: "memorychip", adminCommand: "/usr/sbin/purge"),
            OptimizeTask(id: "quicklook", title: "Réinitialiser les aperçus", detail: "Vide le cache des vignettes Quick Look quand les aperçus sont faux ou vides.",
                         icon: "eye", action: { await Shell.run("/usr/bin/qlmanage", ["-r", "cache"]).0 == 0 }),
            OptimizeTask(id: "fonts", title: "Nettoyer le cache des polices", detail: "Corrige les polices qui s'affichent mal ou en double.",
                         icon: "textformat", action: { await Shell.run("/usr/bin/atsutil", ["databases", "-removeUser"]).0 == 0 }),
            OptimizeTask(id: "dsstore", title: "Pas de .DS_Store sur USB et réseau", detail: "Empêche macOS de semer des fichiers cachés sur les clés USB et partages.",
                         icon: "externaldrive.badge.xmark", action: {
                             let a = await Shell.run("/usr/bin/defaults", ["write", "com.apple.desktopservices", "DSDontWriteNetworkStores", "-bool", "true"])
                             let b = await Shell.run("/usr/bin/defaults", ["write", "com.apple.desktopservices", "DSDontWriteUSBStores", "-bool", "true"])
                             return a.0 == 0 && b.0 == 0
                         }),
            OptimizeTask(id: "launchservices", title: "Réparer \"Ouvrir avec\"", detail: "Reconstruit la base des applications: doublons dans Ouvrir avec, icônes incorrectes.",
                         icon: "square.stack.3d.up",
                         action: { await Shell.run(lsregister, ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"]).0 == 0 },
                         recommended: false),
            OptimizeTask(id: "dock", title: "Relancer Finder et Dock", detail: "Débloque un Finder figé ou un Dock qui ne répond plus.",
                         icon: "arrow.triangle.2.circlepath", action: {
                             await Shell.run("/usr/bin/killall", ["Finder"])
                             await Shell.run("/usr/bin/killall", ["Dock"])
                             return true
                         }, recommended: false),
            OptimizeTask(id: "spotlight", title: "Réindexer Spotlight", detail: "Reconstruit l'index de recherche. La recherche sera lente quelques minutes.",
                         icon: "magnifyingglass.circle", adminCommand: "/usr/bin/mdutil -E /", recommended: false),
            OptimizeTask(id: "snapshots", title: "Instantanés Time Machine locaux", detail: "Libère l'espace \"purgeable\" occupé par les instantanés locaux. Les sauvegardes externes ne sont pas touchées.",
                         icon: "clock.badge.xmark",
                         adminCommand: "for s in $(/usr/bin/tmutil listlocalsnapshotdates / | /usr/bin/grep -E '^[0-9]{4}'); do /usr/bin/tmutil deletelocalsnapshots \"$s\"; done",
                         recommended: false),
            OptimizeTask(id: "simulators", title: "Simulateurs iOS obsolètes", detail: "Supprime les simulateurs dont la version d'iOS n'est plus installée (développeurs).",
                         icon: "iphone.slash", action: {
                             guard FileManager.default.fileExists(atPath: "/Applications/Xcode.app") else { return true }
                             return await Shell.run("/usr/bin/xcrun", ["simctl", "delete", "unavailable"]).0 == 0
                         }, recommended: false),
        ]
    }()
}

// MARK: - Historique

struct HistoryView: View {
    @State private var entries = History.load()

    var body: some View {
        PageScaffold(page: .history, subtitle: "Tout ce que Lustra a fait sur ce Mac.") {
            Text("Total libéré: \(Fmt.bytes(entries.reduce(0) { $0 + $1.bytes }))").font(.headline)
        } content: {
            if entries.isEmpty {
                ContentUnavailableView("Rien pour l'instant", systemImage: "clock",
                                       description: Text("Vos nettoyages et désinstallations apparaîtront ici."))
            } else {
                Table(entries) {
                    TableColumn("Date") { Text($0.date.formatted(date: .abbreviated, time: .shortened)) }.width(min: 120, ideal: 160)
                    TableColumn("Opération") { Text($0.kind) }
                    TableColumn("Éléments") { Text("\($0.items)").monospacedDigit() }.width(min: 60, ideal: 80)
                    TableColumn("Libéré") { Text($0.bytes > 0 ? Fmt.bytes($0.bytes) : "--").monospacedDigit() }.width(min: 70, ideal: 90)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lustraHistoryChanged)) { _ in entries = History.load() }
    }
}

// MARK: - A propos

enum AppInfo {
    static let author = "T0rjant"
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
    static let authorProfile = URL(string: "https://github.com/T0rjant")!
    /// Page du createur, lue dans Info.plist (cle LustraAuthorURL). A defaut, son profil GitHub.
    static var authorURL: URL? {
        (Bundle.main.infoDictionary?["LustraAuthorURL"] as? String).flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil } ?? authorProfile
    }
    /// Adresse du depot GitHub, lue dans Info.plist (cle LustraRepository). Vide = bouton masque.
    static var repository: URL? {
        (Bundle.main.infoDictionary?["LustraRepository"] as? String).flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
    }
}

struct AboutView: View {
    var body: some View {
        PageScaffold(page: .about, subtitle: "Entretien, nettoyage et protection pour macOS. Libre et gratuit.") {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 18) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                            .shadow(color: Theme.indigo.opacity(0.3), radius: 12, y: 4)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Lustra").font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(Theme.gradient)
                            Text("Version \(AppInfo.version)").foregroundStyle(.secondary)
                            Text("Faites briller votre Mac.").font(.callout).foregroundStyle(.secondary)
                            AuthorCredit().font(.callout.weight(.medium))
                            if let repo = AppInfo.repository {
                                Link(destination: repo) { Label("Code source sur GitHub", systemImage: "chevron.left.forwardslash.chevron.right") }
                                    .padding(.top, 4)
                            }
                        }
                    }
                    Card(title: "Sécurité") {
                        Text("Lustra ne touche jamais à vos documents. Les caches et journaux sont supprimés (les apps les recréent), tout le reste va à la corbeille et reste récupérable. Un garde-fou interne refuse les dossiers essentiels, les fichiers système et votre zone protégée, même via un lien symbolique.")
                    }
                    Card(title: "Vie privée") {
                        Text("Aucune donnée collectée, aucun compte, aucune publicité, aucune statistique d'usage. Lustra ne se connecte à Internet que lorsque vous cliquez sur Vérifier dans Mises à jour: il demande alors la dernière version au site de chaque éditeur et à l'App Store.")
                    }
                    Card(title: "Accès complet au disque") {
                        Text("Sans cet accès, macOS empêche Lustra de lire la corbeille, Mail, Safari et les éléments récents.")
                        Button("Ouvrir les réglages") { SystemLinks.open(.fullDiskAccess) }
                    }
                    Card(title: "Licence") {
                        Text("© 2026 T0rjant. Logiciel libre distribué sous licence GNU GPL v3: vous pouvez l'utiliser, l'étudier, le modifier et le partager. Moteur natif écrit en Swift, sans dépendance externe.")
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
            }
        }
    }
}

/// "Cree par T0rjant", cliquable quand la page du createur est connue.
struct AuthorCredit: View {
    var body: some View {
        if let url = AppInfo.authorURL {
            Link(destination: url) {
                Text("Créé par ") + Text(AppInfo.author).bold()
            }
            .help(url.absoluteString)
        } else {
            (Text("Créé par ") + Text(AppInfo.author).bold()).foregroundStyle(.secondary)
        }
    }
}
