import AppKit
import SwiftUI

/// Etat des mises a jour, conserve quand on change de page.
@MainActor
final class UpdatesModel: ObservableObject {
    @Published var apps: [UpdateItem] = []
    @Published var brew: [UpdateItem] = []
    @Published var system: [UpdateItem] = []
    @Published var checking = false
    @Published var checkingSystem = false
    @Published var progress = 0
    @Published var total = 0
    @Published var lastCheck: Date?
    @Published var upgrading: Set<String> = []

    func check(installed: [InstalledApp]) {
        checking = true
        checkingSystem = true
        progress = 0
        total = installed.count
        Task {
            async let found = UpdateChecker.checkApps(installed) { Task { @MainActor in self.progress += 1 } }
            async let brewFound = UpdateChecker.checkHomebrew()
            apps = await found
            brew = await brewFound
            checking = false
            lastCheck = Date()
        }
        Task {
            system = await UpdateChecker.checkSystem()
            checkingSystem = false
        }
    }

    func upgrade(_ item: UpdateItem) {
        upgrading.insert(item.id)
        Task {
            let (ok, out) = await UpdateChecker.upgrade(item)
            upgrading.remove(item.id)
            if ok { brew.removeAll { $0.id == item.id } } else { Alerts.info("Échec de la mise à jour de \(item.name)", String(out.suffix(600))) }
        }
    }
}

struct UpdatesView: View {
    @EnvironmentObject private var appsModel: AppsModel
    @EnvironmentObject private var model: UpdatesModel

    var body: some View {
        PageScaffold(page: .updates, subtitle: "Apps du site de l'éditeur (Sparkle), de l'App Store, Homebrew et macOS. Rien n'est envoyé à part la demande de version.") {
            if let last = model.lastCheck { Text("Vérifié \(Fmt.relativeDate(last))").font(.caption).foregroundStyle(.secondary) }
            Button { start() } label: {
                if model.checking { ProgressView().controlSize(.small) } else { Label("Vérifier", systemImage: "arrow.clockwise") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.checking)
        } content: {
            if model.lastCheck == nil && !model.checking {
                EmptyAction(icon: "arrow.triangle.2.circlepath.circle", title: "Tout à jour ?",
                            message: "Lustra interroge le site de chaque éditeur et l'App Store pour trouver les nouvelles versions de vos apps. Les mises à jour corrigent souvent des failles de sécurité.",
                            button: "Vérifier les mises à jour") { start() }
            } else {
                List {
                    if model.checking {
                        HStack {
                            ProgressView(value: Double(model.progress), total: Double(max(model.total, 1)))
                            Text("\(model.progress) / \(model.total) apps").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    section("macOS", items: model.system, busy: model.checkingSystem, empty: "macOS est à jour.")
                    section("Applications", items: model.apps, busy: model.checking, empty: "Toutes les apps vérifiables sont à jour.")
                    if UpdateChecker.brewPath != nil {
                        section("Homebrew", items: model.brew, busy: model.checking, empty: "Aucun paquet Homebrew en retard.")
                    }
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                Text("Les apps sans système de mise à jour standard ne peuvent pas être vérifiées. Lustra n'installe rien lui-même, sauf Homebrew à votre demande.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func start() {
        appsModel.loadIfNeeded()
        Task {
            let installed = appsModel.apps.isEmpty ? await Task.detached { AppInventory.installedApps() }.value : appsModel.apps
            model.check(installed: installed)
        }
    }

    @ViewBuilder
    private func section(_ title: String, items: [UpdateItem], busy: Bool, empty: String) -> some View {
        Section {
            if items.isEmpty {
                Text(busy ? "Recherche..." : empty).foregroundStyle(.secondary)
            }
            ForEach(items) { item in row(item) }
        } header: {
            Text(items.isEmpty ? title : "\(title) (\(items.count))")
        }
    }

    private func row(_ item: UpdateItem) -> some View {
        HStack(spacing: 10) {
            if let url = item.appURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 28, height: 28)
            } else {
                Image(systemName: item.source == .system ? "applelogo" : "shippingbox").font(.title3).frame(width: 28)
                    .foregroundStyle(PageSection.apps.gradient)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).lineLimit(1)
                Text(item.source.rawValue).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(item.current).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
            Text(item.latest).fontWeight(.semibold).monospacedDigit().lineLimit(1)
            action(item).frame(width: 120, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func action(_ item: UpdateItem) -> some View {
        switch item.source {
        case .homebrew:
            Button { model.upgrade(item) } label: {
                if model.upgrading.contains(item.id) { ProgressView().controlSize(.small) } else { Text("Mettre à jour") }
            }
            .disabled(model.upgrading.contains(item.id))
        case .system:
            Button("Réglages") { SystemLinks.open(.softwareUpdate) }
        case .appStore:
            Button("App Store") { if let link = item.link { NSWorkspace.shared.open(link) } }
        case .sparkle:
            Button("Ouvrir l'app") { if let url = item.appURL { NSWorkspace.shared.open(url) } }
                .help("L'app propose sa mise à jour au lancement ou dans son menu \"Rechercher les mises à jour\".")
        }
    }
}
