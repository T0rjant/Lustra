import AppKit
import SwiftUI

// MARK: - Confidentialite

struct PrivacyView: View {
    @State private var items: [PrivacyItem] = []
    @State private var selected: Set<PrivacyItem.Kind> = []
    @State private var loading = false
    @State private var working = false
    @State private var result: FileOps.Outcome?

    var body: some View {
        PageScaffold(page: .privacy, subtitle: "Effacez les traces de votre activité. Les cookies et historiques ne sont jamais cochés par défaut.") {
            Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }.disabled(loading || working)
            Button { erase() } label: {
                if working { ProgressView().controlSize(.small) } else { Label("Effacer (\(selected.count))", systemImage: "hand.raised.fill") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(selected.isEmpty || working)
        } content: {
            ScrollView {
                VStack(spacing: 12) {
                    if let result {
                        Label("\(result.removed) élément(s) effacé(s)" + (result.failures.isEmpty ? "" : ", \(result.failures.count) ignoré(s)"),
                              systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .help(result.failures.joined(separator: "\n"))
                    }
                    ForEach(items) { item in row(item) }
                }
            }
            .overlay { if loading && items.isEmpty { ProgressView() } }
        }
        .task { if items.isEmpty { await load() } }
    }

    private func row(_ item: PrivacyItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: Binding(
                get: { selected.contains(item.kind) },
                set: { if $0 { selected.insert(item.kind) } else { selected.remove(item.kind) } }
            ))
            .labelsHidden()
            .disabled(!item.hasContent)
            Image(systemName: item.icon).font(.title3).foregroundStyle(PageSection.clean.gradient).frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.headline)
                Text(item.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(item.notes, id: \.self) { note in
                    Label(note, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            Text(summary(item)).font(.callout).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(14)
        .cardBackground()
        .opacity(item.hasContent ? 1 : 0.6)
    }

    private func summary(_ item: PrivacyItem) -> String {
        if item.kind == .clipboard { return item.hasContent ? "Contenu présent" : "Vide" }
        if item.files.isEmpty { return "Rien à effacer" }
        return "\(item.files.count) fichier(s)" + (item.size > 0 ? " - \(Fmt.bytes(item.size))" : "")
    }

    private func load() async {
        loading = true
        items = await PrivacyScanner.scan()
        if selected.isEmpty { selected = Set(items.filter { $0.selectedByDefault && $0.hasContent }.map(\.kind)) }
        selected = selected.filter { kind in items.first { $0.kind == kind }?.hasContent == true }
        loading = false
    }

    private func erase() {
        let chosen = items.filter { selected.contains($0.kind) }
        let risky = chosen.contains { $0.kind == .cookies || $0.kind == .browserHistory || $0.kind == .shellHistory }
        guard Alerts.confirm("Effacer \(chosen.count) type(s) de traces ?",
                             (risky ? "Les historiques et cookies effacés ne sont pas récupérables. Les cookies vous déconnectent des sites. " : "")
                                 + "Rien d'autre n'est touché.",
                             button: "Effacer") else { return }
        working = true
        Task {
            result = await PrivacyScanner.clean(chosen)
            working = false
            selected = []
            await load()
        }
    }
}

// MARK: - Zone protegee

struct ExclusionsView: View {
    @State private var paths: [String] = SafetyGuard.exclusions

    var body: some View {
        PageScaffold(page: .exclusions, subtitle: "Dossiers et fichiers que Lustra ne touchera jamais, quelle que soit la page: nettoyage, doublons, désinstallation...") {
            Button { add() } label: { Label("Ajouter...", systemImage: "plus") }
                .buttonStyle(.borderedProminent)
        } content: {
            if paths.isEmpty {
                EmptyAction(icon: "lock.shield", title: "Aucune exception",
                            message: "Ajoutez par exemple le cache d'une app dont vous voulez garder les données hors ligne, ou un dossier de projet à ne jamais nettoyer.",
                            button: "Ajouter un dossier ou un fichier") { add() }
            } else {
                List {
                    ForEach(paths, id: \.self) { path in
                        HStack(spacing: 10) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 20, height: 20)
                            Text(Paths.tilde(URL(fileURLWithPath: path))).lineLimit(1).truncationMode(.middle)
                            if !FileManager.default.fileExists(atPath: path) {
                                Text("introuvable").font(.caption).foregroundStyle(.orange)
                            }
                            Spacer()
                            Button { remove(path) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).help("Retirer de la zone protégée")
                        }
                    }
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                Card(title: "Toujours protégés, sans rien faire") {
                    Text("Votre dossier personnel, Documents, Bureau, Téléchargements, Photos, Musique, iCloud Drive, les trousseaux, la Bibliothèque elle-même et tout ce qui appartient à macOS.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.showsHiddenFiles = true
        panel.prompt = "Protéger"
        guard panel.runModal() == .OK else { return }
        let added = panel.urls.map { $0.standardizedFileURL.path }
        save(Array(Set(paths + added)).sorted())
    }

    private func remove(_ path: String) { save(paths.filter { $0 != path }) }

    private func save(_ list: [String]) {
        paths = list
        UserDefaults.standard.set(list, forKey: SafetyGuard.exclusionsKey)
    }
}
