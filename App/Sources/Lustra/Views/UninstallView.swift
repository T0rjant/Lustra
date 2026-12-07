import AppKit
import SwiftUI

@MainActor
final class AppsModel: ObservableObject {
    @Published var apps: [InstalledApp] = []
    @Published var loading = false
    private var loaded = false

    func loadIfNeeded() { if !loaded { reload() } }

    func reload() {
        loaded = true
        loading = true
        Task {
            let list = await Task.detached(priority: .userInitiated) { AppInventory.installedApps() }.value
            apps = list
            loading = false
            let sizes = await FileOps.sizes(of: list.map(\.url))
            apps = apps.map { var a = $0; a.size = sizes[a.url]; return a }
        }
    }

    func remove(_ app: InstalledApp) { apps.removeAll { $0.url == app.url } }
}

struct UninstallView: View {
    enum Sort: String, CaseIterable { case name = "Nom", size = "Taille", used = "Dernière utilisation" }

    @EnvironmentObject private var model: AppsModel
    @State private var search = ""
    @State private var sort: Sort = .name
    @State private var onlyUnused = false
    @State private var selection: InstalledApp.ID?

    var body: some View {
        PageScaffold(page: .uninstall, subtitle: "Supprime une app et tout ce qu'elle a laissé, ou la réinitialise comme au premier jour.") {
            Button { model.reload() } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
        } content: {
            HStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack {
                        TextField("Rechercher", text: $search).textFieldStyle(.roundedBorder)
                        Picker("", selection: $sort) { ForEach(Sort.allCases, id: \.self) { Text($0.rawValue) } }
                            .labelsHidden().fixedSize()
                    }
                    Toggle(isOn: $onlyUnused) {
                        Text("Inutilisées depuis 3 mois (\(model.apps.filter(\.unused).count))").font(.callout)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    List(filtered, selection: $selection) { app in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 28, height: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(app.name).lineLimit(1)
                                Text(app.version.map { "Version \($0)" } ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if app.unused { Image(systemName: "moon.zzz").font(.caption).foregroundStyle(.secondary).help("Pas ouverte depuis 3 mois") }
                            if app.fromAppStore { Image(systemName: "bag").font(.caption).foregroundStyle(.secondary).help("App Store") }
                            Text(app.size.map(Fmt.bytes) ?? "...").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .tag(app.id)
                    }
                    .overlay { if model.loading { ProgressView("Inventaire des applications...") } }
                }
                .frame(width: 320)

                Divider().padding(.horizontal, 12)

                Group {
                    if let app = model.apps.first(where: { $0.id == selection }) {
                        AppDetail(app: app) { model.remove(app); selection = nil }
                            .id(app.id)
                    } else {
                        ContentUnavailableView("Choisissez une application", systemImage: "app.dashed",
                                               description: Text("Lustra listera tous les fichiers qu'elle a laissés sur votre Mac."))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { model.loadIfNeeded() }
    }

    private var filtered: [InstalledApp] {
        var list = search.isEmpty ? model.apps : model.apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
        if onlyUnused { list = list.filter(\.unused) }
        switch sort {
        case .name: return list
        case .size: return list.sorted { ($0.size ?? 0) > ($1.size ?? 0) }
        case .used: return list.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
        }
    }
}

private struct AppDetail: View {
    let app: InstalledApp
    let onRemoved: () -> Void
    @State private var files: [RelatedFile]?
    @State private var selected: Set<URL> = []
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name).font(.title3.bold())
                    Text(Paths.tilde(app.url)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Text("Utilisée \(Fmt.relativeDate(app.lastUsed))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                RevealButton(url: app.url)
            }

            if let files {
                List {
                    HStack {
                        Image(systemName: "app").frame(width: 18)
                        Text("Application").lineLimit(1)
                        Spacer()
                        Text(app.size.map(Fmt.bytes) ?? "--").monospacedDigit().foregroundStyle(.secondary)
                    }
                    ForEach(files) { file in
                        HStack {
                            Toggle("", isOn: Binding(
                                get: { selected.contains(file.url) },
                                set: { if $0 { selected.insert(file.url) } else { selected.remove(file.url) } }
                            ))
                            .labelsHidden()
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(file.kind)
                                    if file.system { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary) }
                                }
                                Text(Paths.tilde(file.url)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            Text(Fmt.bytes(file.size)).monospacedDigit().foregroundStyle(.secondary)
                            RevealButton(url: file.url)
                        }
                    }
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack {
                    Text(files.isEmpty ? "Aucun fichier associé trouvé." : "\(files.count) fichier(s) associé(s)").foregroundStyle(.secondary)
                    Spacer()
                    Text("Total: \(Fmt.bytes(totalSize))").font(.headline).monospacedDigit()
                    Button { reset() } label: { Label("Réinitialiser", systemImage: "arrow.counterclockwise") }
                        .controlSize(.large)
                        .disabled(working || selected.isEmpty)
                        .help("Garde l'app mais efface ses réglages et données: elle repart comme au premier lancement.")
                    Button(role: .destructive) { uninstall() } label: {
                        if working { ProgressView().controlSize(.small) } else { Label("Désinstaller", systemImage: "trash") }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.large)
                    .disabled(working)
                }
            } else {
                ProgressView("Recherche des fichiers associés...").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            let app = self.app
            let found = await Task.detached(priority: .userInitiated) { AppInventory.relatedFiles(for: app) }.value
            files = found
            selected = Set(found.map(\.url))
        }
    }

    private var totalSize: Int64 {
        (app.size ?? 0) + (files ?? []).filter { selected.contains($0.url) }.reduce(0) { $0 + $1.size }
    }

    private func reset() {
        guard Alerts.confirm("Réinitialiser \(app.name) ?",
                             "L'app est conservée. Ses \(selected.count) fichier(s) associé(s) (réglages, caches, données) vont à la corbeille: elle repartira comme neuve. L'app sera quittée si elle est ouverte.",
                             button: "Réinitialiser") else { return }
        working = true
        Task {
            let chosen = (files ?? []).filter { selected.contains($0.url) }
            let result = await AppInventory.uninstall(app, files: chosen, keepApp: true)
            working = false
            if !result.failures.isEmpty { Alerts.info("Réinitialisation incomplète", result.failures.joined(separator: "\n")) }
            let remaining = await Task.detached { [app] in AppInventory.relatedFiles(for: app) }.value
            files = remaining
            selected = Set(remaining.map(\.url))
        }
    }

    private func uninstall() {
        guard Alerts.confirm("Désinstaller \(app.name) ?",
                             "L'application et \(selected.count) fichier(s) associé(s) (\(Fmt.bytes(totalSize))) seront mis à la corbeille. L'application sera quittée si elle est ouverte.",
                             button: "Désinstaller") else { return }
        working = true
        Task {
            let chosen = (files ?? []).filter { selected.contains($0.url) }
            let result = await AppInventory.uninstall(app, files: chosen)
            working = false
            if result.failures.isEmpty {
                onRemoved()
            } else {
                Alerts.info("Désinstallation incomplète", result.failures.joined(separator: "\n"))
                if !FileOps.exists(app.url) { onRemoved() }
            }
        }
    }
}
