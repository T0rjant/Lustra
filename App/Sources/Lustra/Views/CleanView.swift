import SwiftUI

/// Etat du nettoyage, conserve quand on change de page.
@MainActor
final class CleanModel: ObservableObject {
    enum Phase: Equatable { case idle, scanning(String), ready, cleaning, done }

    @Published var phase: Phase = .idle
    @Published var categories: [CleanCategory] = []
    @Published var selection: Set<URL> = []
    @Published var expanded: Set<CleanCategory.Kind> = []
    @Published var outcome = FileOps.Outcome()
    private var task: Task<Void, Never>?

    var selectedSize: Int64 {
        categories.flatMap(\.items).filter { selection.contains($0.url) }.reduce(0) { $0 + $1.size }
    }
    var total: Int64 { categories.reduce(0) { $0 + $1.total } }

    func scan() {
        phase = .scanning("Préparation")
        task = Task {
            let result = await CleanEngine.scan { label in
                Task { @MainActor in self.phase = .scanning(label) }
            }
            guard !Task.isCancelled else { return }
            categories = result.filter { !$0.items.isEmpty || !$0.skipped.isEmpty }
            selection = Set(result.filter(\.selectedByDefault).flatMap { $0.items.map(\.url) })
            phase = .ready
        }
    }

    func cancel() {
        task?.cancel()
        phase = categories.isEmpty ? .idle : .ready
    }

    func clean() {
        let categories = self.categories, selection = self.selection
        phase = .cleaning
        Task {
            let outcome = await Task.detached(priority: .userInitiated) { CleanEngine.clean(categories, selection: selection) }.value
            History.record(kind: "Nettoyage", items: outcome.removed, bytes: outcome.freed)
            self.outcome = outcome
            self.categories = []
            self.selection = []
            phase = .done
        }
    }

    func toggle(_ category: CleanCategory, on: Bool) {
        let urls = category.items.map(\.url)
        if on { selection.formUnion(urls) } else { selection.subtract(urls) }
    }
}

struct CleanView: View {
    @EnvironmentObject private var model: CleanModel

    var body: some View {
        PageScaffold(page: .clean, subtitle: "Caches, journaux, navigateurs, outils de dev, restes d'applications. Rien n'est supprimé sans votre accord.") {
            if model.phase == .ready {
                Button { model.scan() } label: { Label("Nouvelle analyse", systemImage: "arrow.clockwise") }
            }
        } content: {
            switch model.phase {
            case .idle:
                EmptyAction(icon: "sparkles", title: "Faites briller votre Mac",
                            message: "Lustra parcourt les caches, journaux et fichiers temporaires pour montrer ce qui peut partir. Vous choisissez ensuite.",
                            button: "Analyser") { model.scan() }
            case .scanning(let label):
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text("Analyse: \(label)...").foregroundStyle(.secondary)
                    Button("Arrêter") { model.cancel() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                results
            case .cleaning:
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text("Nettoyage en cours...").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .done:
                done
            }
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["LUSTRA_SNAPSHOT_AUTOSCAN"] != nil, model.phase == .idle { model.scan() } }
        #endif
    }

    private var results: some View {
        VStack(spacing: 10) {
            List {
                ForEach(model.categories) { category in
                    CategoryRow(category: category)
                }
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack {
                Text("Trouvé: \(Fmt.bytes(model.total))").foregroundStyle(.secondary)
                Spacer()
                Text("Sélection: \(Fmt.bytes(model.selectedSize))").font(.headline).monospacedDigit()
                Button {
                    if Alerts.confirm("Nettoyer \(Fmt.bytes(model.selectedSize)) ?",
                                      "Les caches et journaux sont supprimés définitivement (les apps les recréent). Les restes d'applications et sauvegardes vont à la corbeille.",
                                      button: "Nettoyer") { model.clean() }
                } label: { Label("Nettoyer", systemImage: "sparkles") }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.selection.isEmpty)
            }
        }
    }

    private var done: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 52)).foregroundStyle(.green)
            Text("\(Fmt.bytes(model.outcome.freed)) libérés").font(.largeTitle.bold())
            Text("\(model.outcome.removed) élément(s) nettoyés").foregroundStyle(.secondary)
            if !model.outcome.failures.isEmpty {
                DisclosureGroup("\(model.outcome.failures.count) élément(s) ignorés (protégés par macOS ou en cours d'utilisation)") {
                    ScrollView {
                        Text(model.outcome.failures.joined(separator: "\n")).font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                    }
                    .frame(maxHeight: 160)
                }
                .frame(maxWidth: 560)
            }
            Button("Nouvelle analyse") { model.scan() }.controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct CategoryRow: View {
    @EnvironmentObject private var model: CleanModel
    let category: CleanCategory

    var body: some View {
        DisclosureGroup(isExpanded: Binding(
            get: { model.expanded.contains(category.kind) },
            set: { if $0 { model.expanded.insert(category.kind) } else { model.expanded.remove(category.kind) } }
        )) {
            ForEach(category.skipped, id: \.self) { s in
                Label(s, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
            }
            ForEach(category.items.prefix(300)) { item in
                HStack {
                    Toggle("", isOn: Binding(
                        get: { model.selection.contains(item.url) },
                        set: { if $0 { model.selection.insert(item.url) } else { model.selection.remove(item.url) } }
                    ))
                    .labelsHidden()
                    Text(item.note ?? item.name).lineLimit(1)
                    Text(Paths.tilde(item.url)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(Fmt.bytes(item.size)).monospacedDigit().foregroundStyle(.secondary)
                    RevealButton(url: item.url)
                }
            }
            if category.items.count > 300 {
                Text("+ \(category.items.count - 300) autres éléments").font(.caption).foregroundStyle(.secondary)
            }
        } label: {
            HStack(spacing: 10) {
                Toggle("", isOn: Binding(get: { state == .all }, set: { model.toggle(category, on: $0) }))
                    .labelsHidden()
                    .disabled(category.items.isEmpty)
                Image(systemName: category.icon).foregroundStyle(PageSection.clean.gradient).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(category.title).font(.headline)
                    Text(category.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if state == .some { Text("partiel").font(.caption).foregroundStyle(.secondary) }
                Text(Fmt.bytes(category.total)).font(.headline).monospacedDigit()
            }
            .padding(.vertical, 4)
        }
    }

    private enum SelectionState { case none, some, all }
    private var state: SelectionState {
        let count = category.items.filter { model.selection.contains($0.url) }.count
        return count == 0 ? .none : count == category.items.count ? .all : .some
    }
}
