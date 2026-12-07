import AppKit
import SwiftUI

// MARK: - Bilan securite

struct SecurityView: View {
    @EnvironmentObject private var apps: AppsModel
    @State private var checks: [SecurityCheck] = []
    @State private var suspects: [LaunchItem] = []
    @State private var untrusted: [AppTrust] = []
    @State private var loading = false
    @State private var scannedApps = false

    var body: some View {
        PageScaffold(page: .security, subtitle: "Réglages de protection de macOS, éléments de démarrage suspects et apps d'origine douteuse. Lecture seule.") {
            Button { Task { await load() } } label: { Label("Relancer", systemImage: "arrow.clockwise") }
                .disabled(loading)
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summary
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                        ForEach(checks) { CheckCard(check: $0) }
                    }
                    suspectsSection
                    appsSection
                }
            }
            .overlay { if loading && checks.isEmpty { ProgressView("Vérification...") } }
        }
        .task { if checks.isEmpty { await load() } }
    }

    private var warnings: Int { checks.filter { $0.status == .warning }.count + suspects.filter { $0.risk >= .medium }.count }

    private var summary: some View {
        HStack(spacing: 14) {
            Image(systemName: warnings == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 34))
                .foregroundStyle(warnings == 0 ? AnyShapeStyle(PageSection.protect.gradient) : AnyShapeStyle(Color.orange.gradient))
            VStack(alignment: .leading, spacing: 2) {
                Text(loading ? "Vérification en cours..." : warnings == 0 ? "Aucun problème détecté" : "\(warnings) point(s) à regarder")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                Text("Lustra n'est pas un antivirus: il signale ce qui sort de l'ordinaire, macOS (XProtect) fait le reste.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .cardBackground()
    }

    @ViewBuilder
    private var suspectsSection: some View {
        let flagged = suspects.filter { $0.risk >= .medium }
        Card(title: "Démarrage automatique") {
            if flagged.isEmpty {
                Label(loading ? "Analyse..." : "Aucun service de démarrage suspect (\(suspects.count) vérifiés).", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            ForEach(flagged) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(item.risk == .high ? .red : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.label).font(.headline)
                        Text(item.reasons.joined(separator: " - ")).font(.caption).foregroundStyle(.secondary)
                        Text(item.program ?? Paths.tilde(item.plist)).font(.caption.monospaced()).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    RevealButton(url: item.plist)
                    Button("Supprimer") { remove(item) }
                }
            }
        }
    }

    private var appsSection: some View {
        Card(title: "Apps à vérifier") {
            if !scannedApps {
                HStack {
                    Text("Vérifie la signature et la notarisation de chaque application installée.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Vérifier les apps") { Task { await scanApps() } }
                }
            } else if untrusted.isEmpty {
                Label("Toutes les apps sont signées par un développeur identifié.", systemImage: "checkmark.circle").foregroundStyle(.secondary)
            } else {
                ForEach(untrusted) { trust in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: trust.app.url.path)).resizable().frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(trust.app.name)
                            Text(trust.problem ?? "").font(.caption).foregroundStyle(trust.signature == .invalid ? .red : .secondary)
                        }
                        Spacer()
                        RevealButton(url: trust.app.url)
                    }
                }
                Text("Une app non notarisée n'est pas forcément dangereuse (projets open source, anciennes apps). Supprimez-la seulement si vous ne savez pas d'où elle vient.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func load() async {
        loading = true
        async let audit = SecurityAudit.run()
        let labels = await LaunchItems.loadedLabels()
        suspects = await Task.detached(priority: .userInitiated) { LaunchItems.scan(loaded: labels) }.value
        checks = await audit
        loading = false
    }

    private func scanApps() async {
        apps.loadIfNeeded()
        let list = apps.apps.isEmpty ? await Task.detached { AppInventory.installedApps() }.value : apps.apps
        untrusted = await AppTrustScanner.scan(list)
        scannedApps = true
    }

    private func remove(_ item: LaunchItem) {
        guard Alerts.confirm("Supprimer \(item.label) ?", "Le service sera arrêté et son fichier mis à la corbeille. Vous pourrez le récupérer si besoin.",
                             button: "Supprimer") else { return }
        Task {
            if let error = await LaunchItems.remove(item) { Alerts.info("Échec de la suppression", error) }
            await load()
        }
    }
}

private struct CheckCard: View {
    let check: SecurityCheck

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: check.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(check.title).font(.headline)
                    Spacer()
                    Image(systemName: check.status == .ok ? "checkmark.circle.fill" : check.status == .warning ? "exclamationmark.circle.fill" : "info.circle")
                        .foregroundStyle(color)
                }
                Text(check.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let link = check.link {
                    Button("Ouvrir les réglages") { SystemLinks.open(link) }.controlSize(.small).padding(.top, 2)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground()
    }

    private var color: Color { check.status == .ok ? .green : check.status == .warning ? .orange : .secondary }
}

// MARK: - Elements de demarrage

struct StartupItemsView: View {
    @State private var items: [LaunchItem] = []
    @State private var loading = true

    var body: some View {
        PageScaffold(page: .startup, subtitle: "Services lancés automatiquement. Orange: orphelin ou à vérifier. Rouge: comportement suspect.") {
            Button("Ouverture (Réglages)") { SystemLinks.open(.loginItems) }
            Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
        } content: {
            let orphans = items.filter(\.programMissing).count
            if orphans > 0 {
                Label("\(orphans) élément(s) orphelin(s): leur programme n'existe plus, ils peuvent être supprimés.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Table(items) {
                TableColumn("Nom") { item in
                    HStack(spacing: 6) {
                        Circle().fill(dot(item)).frame(width: 8, height: 8)
                        Text(item.label).lineLimit(1)
                    }
                    .help(item.reasons.isEmpty ? (item.loaded ? "Actif" : "Inactif") : item.reasons.joined(separator: "\n"))
                }
                TableColumn("Programme") { item in
                    Text(item.program ?? "--").foregroundStyle(item.programMissing ? .orange : .secondary).lineLimit(1).truncationMode(.middle)
                }
                TableColumn("Signature") { item in
                    Text(item.signature?.label ?? (item.reasons.first ?? "--")).foregroundStyle(.secondary).lineLimit(1)
                }
                .width(min: 90, ideal: 150)
                TableColumn("Portée") { Text($0.scope.rawValue).foregroundStyle(.secondary) }.width(min: 90, ideal: 120)
                TableColumn("") { item in
                    HStack {
                        RevealButton(url: item.plist)
                        Button { remove(item) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Désactiver et supprimer")
                    }
                }
                .width(50)
            }
            .overlay { if loading { ProgressView() } }
        }
        .task { await load() }
    }

    private func dot(_ item: LaunchItem) -> Color {
        switch item.risk {
        case .high: .red
        case .medium: .orange
        case .low: item.programMissing ? .orange : .yellow
        case .none: item.loaded ? .green : .gray
        }
    }

    private func load() async {
        loading = true
        let labels = await LaunchItems.loadedLabels()
        items = await Task.detached { LaunchItems.scan(loaded: labels) }.value
        loading = false
    }

    private func remove(_ item: LaunchItem) {
        guard Alerts.confirm("Supprimer \(item.label) ?",
                             item.scope == .user ? "Le service sera arrêté et son fichier mis à la corbeille."
                                 : "Service installé pour tout le Mac: le mot de passe administrateur sera demandé. Le fichier ira dans votre corbeille.",
                             button: "Supprimer") else { return }
        Task {
            if let error = await LaunchItems.remove(item) { Alerts.info("Échec de la suppression", error) }
            await load()
        }
    }
}

// MARK: - Extensions

struct ExtensionsView: View {
    @State private var items: [ExtensionItem] = []
    @State private var loading = true
    @State private var filter: ExtensionItem.Kind?

    var body: some View {
        PageScaffold(page: .extensions, subtitle: "Modules ajoutés à macOS par vos apps. Les extensions d'apps se désactivent sans rien supprimer.") {
            Picker("", selection: $filter) {
                Text("Tout (\(items.count))").tag(ExtensionItem.Kind?.none)
                ForEach(ExtensionItem.Kind.allCases, id: \.self) { kind in
                    let count = items.filter { $0.kind == kind }.count
                    if count > 0 { Text("\(kind.rawValue) (\(count))").tag(Optional(kind)) }
                }
            }
            .labelsHidden()
            .fixedSize()
            Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
        } content: {
            if !loading && items.isEmpty {
                ContentUnavailableView("Aucune extension tierce", systemImage: "puzzlepiece.extension",
                                       description: Text("Votre Mac n'a que les modules d'Apple."))
            } else {
                Table(shown) {
                    TableColumn("Actif") { item in
                        if item.kind == .appExtension {
                            Toggle("", isOn: Binding(get: { item.enabled }, set: { toggle(item, $0) })).labelsHidden()
                        } else {
                            Image(systemName: "checkmark").foregroundStyle(.secondary)
                        }
                    }
                    .width(44)
                    TableColumn("Nom") { item in
                        HStack(spacing: 6) {
                            Image(systemName: item.kind.icon).foregroundStyle(PageSection.protect.gradient).frame(width: 18)
                            Text(item.name).lineLimit(1)
                        }
                        .help(item.identifier ?? item.url.path)
                    }
                    TableColumn("Fournie par") { Text($0.host ?? Paths.tilde($0.url.deletingLastPathComponent())).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                    TableColumn("Type") { Text($0.kind.rawValue).foregroundStyle(.secondary) }.width(min: 110, ideal: 150)
                    TableColumn("") { item in
                        HStack {
                            RevealButton(url: item.url)
                            if item.kind != .appExtension {
                                Button { remove(item) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Mettre à la corbeille")
                            }
                        }
                    }
                    .width(50)
                }
                .overlay { if loading { ProgressView() } }
                Text("Pour retirer une extension d'app, désinstallez l'app qui la fournit. Les extensions Safari se gèrent aussi dans Safari > Réglages > Extensions.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .task { await load() }
    }

    private var shown: [ExtensionItem] { filter.map { kind in items.filter { $0.kind == kind } } ?? items }

    private func load() async {
        loading = true
        items = await ExtensionScanner.scan()
        loading = false
    }

    private func toggle(_ item: ExtensionItem, _ on: Bool) {
        Task {
            if await ExtensionScanner.setEnabled(item, on), let i = items.firstIndex(of: item) { items[i].enabled = on }
        }
    }

    private func remove(_ item: ExtensionItem) {
        guard Alerts.confirm("Mettre \(item.name) à la corbeille ?", item.system ? "Module installé pour tout le Mac: le mot de passe administrateur sera demandé." : "Le module sera déplacé dans la corbeille.",
                             button: "Mettre à la corbeille") else { return }
        Task {
            var failures: [String] = []
            if item.system {
                let result = await AdminTrash.move([item.url], prompt: "Lustra veut retirer \(item.name).")
                failures = result.failures
            } else {
                failures = FileOps.remove([(item.url, 0)], mode: .trash).failures
            }
            if failures.isEmpty { History.record(kind: "Extension: \(item.name)", items: 1, bytes: 0) } else { Alerts.info("Échec", failures.joined(separator: "\n")) }
            await load()
        }
    }
}
