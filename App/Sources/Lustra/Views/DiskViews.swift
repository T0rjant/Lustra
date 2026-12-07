import AppKit
import SwiftUI

// MARK: - Analyse du disque

struct DiskAnalyzerView: View {
    @State private var dir = Paths.home
    @State private var entries: [DiskEntry] = []
    @State private var loading = false
    @State private var back: [URL] = []
    @State private var task: Task<Void, Never>?

    var body: some View {
        PageScaffold(page: .analyze, subtitle: "Où part votre espace ? Cliquez sur un dossier pour descendre dedans.") {
            Menu("Raccourcis") {
                Button("Dossier personnel") { open(Paths.home) }
                Button("Applications") { open(URL(fileURLWithPath: "/Applications")) }
                Button("Bibliothèque") { open(Paths.library) }
                Button("Disques externes") { open(URL(fileURLWithPath: "/Volumes")) }
            }
            .fixedSize()
            Button("Choisir...") { choose() }
        } content: {
            HStack {
                Button { if let prev = back.popLast() { open(prev, push: false) } } label: { Image(systemName: "chevron.left") }
                    .disabled(back.isEmpty)
                Text(Paths.tilde(dir)).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle)
                Spacer()
                if loading { ProgressView().controlSize(.small); Text("Calcul des tailles...").foregroundStyle(.secondary) }
                else if !entries.isEmpty { Text("Total: \(Fmt.bytes(total))").font(.headline).monospacedDigit() }
            }

            List(entries) { e in
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: e.url.path)).resizable().frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.name).lineLimit(1)
                        GeometryReader { geo in
                            Capsule().fill(Theme.gradient)
                                .frame(width: max(3, geo.size.width * CGFloat(e.size) / CGFloat(max(total, 1))), height: 5)
                        }
                        .frame(height: 5)
                    }
                    Text(Fmt.bytes(e.size)).monospacedDigit().frame(width: 90, alignment: .trailing)
                    RevealButton(url: e.url)
                    Button { trash(e) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Mettre à la corbeille")
                    Image(systemName: "chevron.right").foregroundStyle(.secondary).opacity(e.isDirectory ? 1 : 0)
                }
                .contentShape(Rectangle())
                .onTapGesture { if e.isDirectory { open(e.url) } }
            }
            .listStyle(.inset)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay { if loading && entries.isEmpty { ProgressView() } }
        }
        .onAppear { if entries.isEmpty { open(dir, push: false) } }
        .onDisappear { task?.cancel() }
    }

    private var total: Int64 { entries.reduce(0) { $0 + $1.size } }

    private func open(_ url: URL, push: Bool = true) {
        if push, url != dir { back.append(dir) }
        dir = url
        entries = []
        loading = true
        task?.cancel()
        task = Task {
            let result = await DiskScanner.scan(url)
            guard !Task.isCancelled, dir == url else { return }
            entries = result
            loading = false
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    private func trash(_ e: DiskEntry) {
        guard Alerts.confirm("Mettre \"\(e.name)\" à la corbeille ?", "\(Fmt.bytes(e.size)) - \(Paths.tilde(e.url))", button: "Mettre à la corbeille") else { return }
        let outcome = FileOps.remove([(e.url, e.size)], mode: .trash)
        if outcome.removed == 1 {
            entries.removeAll { $0.url == e.url }
            History.record(kind: "Analyse du disque", items: 1, bytes: e.size)
        } else {
            Alerts.info("Impossible de déplacer \(e.name)", outcome.failures.joined(separator: "\n"))
        }
    }
}

// MARK: - Recherche generique (gros fichiers, doublons, projets...)

/// Etat commun des outils qui parcourent beaucoup de fichiers.
@MainActor
final class SearchState: ObservableObject {
    @Published var items: [FileItem] = []
    @Published var selected: Set<URL> = []
    @Published var running = false
    @Published var done = false
    @Published var scanned = 0
    private var progress: Progress?

    func run(_ work: @escaping @Sendable (Progress) async -> [FileItem], preselect: @escaping ([FileItem]) -> Set<URL> = { _ in [] }) {
        progress?.cancel()
        let progress = Progress()
        self.progress = progress
        running = true
        done = false
        scanned = 0
        items = []
        selected = []
        Task {
            let poll = Task { while !Task.isCancelled { scanned = Int(progress.completedUnitCount); try? await Task.sleep(for: .milliseconds(250)) } }
            let result = await Task.detached(priority: .userInitiated) { await work(progress) }.value
            poll.cancel()
            guard !progress.isCancelled else { return }
            items = result
            selected = preselect(result)
            running = false
            done = true
        }
    }

    func stop() {
        progress?.cancel()
        running = false
    }
}

private func chooseFolder() -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    return panel.runModal() == .OK ? panel.url : nil
}

struct LargeFilesView: View {
    @StateObject private var state = SearchState()
    @State private var minSizeMB = 500
    @State private var includeLibrary = false
    @State private var root = Paths.home

    var body: some View {
        PageScaffold(page: .largeFiles, subtitle: "Les fichiers les plus lourds: videos oubliées, images disque, archives...") {
            if state.running { ScanStatus(count: state.scanned) { state.stop() } }
        } content: {
            HStack {
                Picker("Plus de", selection: $minSizeMB) {
                    Text("50 Mo").tag(50); Text("100 Mo").tag(100); Text("500 Mo").tag(500); Text("1 Go").tag(1024); Text("5 Go").tag(5120)
                }
                .fixedSize()
                Toggle("Inclure la Bibliothèque", isOn: $includeLibrary)
                Button("Dans: \(root.lastPathComponent)") { if let u = chooseFolder() { root = u } }
                Spacer()
                Button { search() } label: { Label("Rechercher", systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent).disabled(state.running)
            }
            if state.done && state.items.isEmpty {
                ContentUnavailableView("Aucun fichier au-dessus de ce seuil", systemImage: "checkmark.circle")
            } else {
                SelectableFileList(items: $state.items, selected: $state.selected, historyLabel: "Gros fichiers")
            }
        }
    }

    private func search() {
        let root = self.root, threshold = Int64(minSizeMB) * 1_048_576, skip = !includeLibrary
        state.run { FileScanner.largeFiles(in: root, threshold: threshold, skipLibrary: skip, progress: $0) }
    }
}

struct DuplicatesView: View {
    @StateObject private var state = SearchState()
    @State private var root = Paths.home.appendingPathComponent("Downloads")
    @State private var minSizeMB = 1

    var body: some View {
        PageScaffold(page: .duplicates, subtitle: "Compare le contenu exact (SHA-256). La copie la plus ancienne de chaque groupe est gardée par défaut.") {
            if state.running { ScanStatus(count: state.scanned) { state.stop() } }
        } content: {
            HStack {
                Button("Dans: \(root.lastPathComponent)") { if let u = chooseFolder() { root = u } }
                Picker("Plus de", selection: $minSizeMB) {
                    Text("1 octet").tag(0); Text("1 Mo").tag(1); Text("10 Mo").tag(10); Text("100 Mo").tag(100)
                }
                .fixedSize()
                Spacer()
                Button { search() } label: { Label("Rechercher", systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent).disabled(state.running)
            }
            if state.done && state.items.isEmpty {
                ContentUnavailableView("Aucun doublon", systemImage: "checkmark.circle")
            } else {
                SelectableFileList(items: $state.items, selected: $state.selected, historyLabel: "Doublons")
            }
        }
    }

    private func search() {
        let root = self.root, minSize = max(Int64(minSizeMB) * 1_048_576, 1)
        state.run({ progress in
            FileScanner.duplicates(in: root, minSize: minSize, progress: progress).enumerated().flatMap { index, group in
                group.enumerated().map { i, item in
                    var copy = item
                    copy.note = i == 0 ? "Groupe \(index + 1) - original" : "Groupe \(index + 1) - copie"
                    return copy
                }
            }
        }, preselect: { items in Set(items.filter { $0.note?.hasSuffix("copie") == true }.map(\.url)) })
    }
}

struct DownloadsView: View {
    @StateObject private var state = SearchState()
    @State private var days = 30

    var body: some View {
        PageScaffold(page: .downloads, subtitle: "Ce qui traine dans Téléchargements sans avoir été ouvert depuis longtemps.") {
            Button("Ouvrir le dossier") { NSWorkspace.shared.open(Paths.home.appendingPathComponent("Downloads")) }
        } content: {
            HStack {
                Picker("Pas ouverts depuis", selection: $days) {
                    Text("7 jours").tag(7); Text("30 jours").tag(30); Text("90 jours").tag(90); Text("1 an").tag(365)
                }
                .fixedSize()
                Spacer()
                if state.running { ProgressView().controlSize(.small) }
                else { Text("\(state.items.count) élément(s) - \(Fmt.bytes(state.items.reduce(0) { $0 + $1.size }))").foregroundStyle(.secondary) }
            }
            SelectableFileList(items: $state.items, selected: $state.selected, dateLabel: "Ajouté", historyLabel: "Téléchargements")
        }
        .task(id: days) { let d = days; state.run { _ in FileScanner.oldDownloads(olderThan: d) } }
    }
}

struct DevPurgeView: View {
    @StateObject private var state = SearchState()
    @State private var roots = DevPurge.defaultRoots

    var body: some View {
        PageScaffold(page: .devPurge, subtitle: "node_modules, target, .build, Pods, venv... Recréables à tout moment. Les projets modifiés cette semaine ne sont pas cochés.") {
            if state.running { ScanStatus(count: state.scanned) { state.stop() } }
        } content: {
            HStack {
                Text(roots.isEmpty ? "Aucun dossier" : roots.map(\.lastPathComponent).joined(separator: ", "))
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                Button("Ajouter un dossier...") { if let u = chooseFolder(), !roots.contains(u) { roots.append(u) } }
                Spacer()
                Button { search() } label: { Label("Rechercher", systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent).disabled(state.running || roots.isEmpty)
            }
            if state.done && state.items.isEmpty {
                ContentUnavailableView("Aucun artefact de projet trouvé", systemImage: "checkmark.circle")
            } else {
                SelectableFileList(items: $state.items, selected: $state.selected, dateLabel: "Projet modifié", historyLabel: "Projets dev")
            }
        }
    }

    private func search() {
        let roots = self.roots
        let recent = Date().addingTimeInterval(-7 * 86_400)
        state.run({ await DevPurge.scan(roots: roots, progress: $0) },
                  preselect: { Set($0.filter { ($0.date ?? .distantFuture) < recent }.map(\.url)) })
    }
}

struct InstallersView: View {
    @StateObject private var state = SearchState()

    var body: some View {
        PageScaffold(page: .installers, subtitle: "Images disque et paquets d'installation (.dmg, .pkg, .iso, .xip) oubliés après usage.") {
            Button { load() } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
        } content: {
            if state.done && state.items.isEmpty {
                ContentUnavailableView("Aucun installeur qui traine", systemImage: "checkmark.circle")
            } else {
                SelectableFileList(items: $state.items, selected: $state.selected, historyLabel: "Installeurs")
            }
        }
        .onAppear { if !state.done { load() } }
    }

    private func load() { state.run({ _ in FileScanner.installers() }, preselect: { Set($0.map(\.url)) }) }
}
