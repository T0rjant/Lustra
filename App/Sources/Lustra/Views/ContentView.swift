import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case dashboard
    case clean, privacy, devPurge, installers
    case security, startup, extensions
    case uninstall, updates
    case optimize
    case analyze, largeFiles, duplicates, downloads
    case exclusions, history, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Tableau de bord"
        case .clean: "Nettoyage"
        case .privacy: "Confidentialité"
        case .devPurge: "Projets dev"
        case .installers: "Installeurs"
        case .security: "Bilan sécurité"
        case .startup: "Démarrage"
        case .extensions: "Extensions"
        case .uninstall: "Désinstallation"
        case .updates: "Mises à jour"
        case .optimize: "Optimisation"
        case .analyze: "Analyse du disque"
        case .largeFiles: "Gros fichiers"
        case .duplicates: "Doublons"
        case .downloads: "Téléchargements"
        case .exclusions: "Zone protégée"
        case .history: "Historique"
        case .about: "À propos"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .clean: "sparkles"
        case .privacy: "hand.raised"
        case .devPurge: "hammer"
        case .installers: "shippingbox"
        case .security: "checkmark.shield"
        case .startup: "power.circle"
        case .extensions: "puzzlepiece.extension"
        case .uninstall: "trash.square"
        case .updates: "arrow.triangle.2.circlepath.circle"
        case .optimize: "bolt.horizontal.circle"
        case .analyze: "chart.pie"
        case .largeFiles: "doc.badge.ellipsis"
        case .duplicates: "doc.on.doc"
        case .downloads: "arrow.down.circle"
        case .exclusions: "lock.shield"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }

    var section: PageSection {
        switch self {
        case .dashboard: .home
        case .clean, .privacy, .devPurge, .installers: .clean
        case .security, .startup, .extensions: .protect
        case .uninstall, .updates: .apps
        case .optimize: .speed
        case .analyze, .largeFiles, .duplicates, .downloads: .disk
        case .exclusions, .history, .about: .lustra
        }
    }

    static var sections: [(PageSection, [Page])] {
        PageSection.allCases.map { section in (section, allCases.filter { $0.section == section }) }
    }
}

struct ContentView: View {
    @SceneStorage("page") private var page: Page = .dashboard

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { page }, set: { if let p = $0 { page = p } })) {
                ForEach(Page.sections, id: \.0) { section, pages in
                    Section(section.rawValue) {
                        ForEach(pages) { p in
                            Label {
                                Text(p.title)
                            } icon: {
                                Image(systemName: p.icon).foregroundStyle(section.gradient)
                            }
                            .tag(p)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    BrandMark()
                    AuthorCredit().font(.caption).padding(.leading, 34)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.bottom, 4)
            }
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 270)
        } detail: {
            detail
                .frame(minWidth: 620, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .navigationTitle("")
        }
        .environment(\.openPage) { page = $0 }
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: .lustraShowPage)) { note in
            if let raw = note.object as? String, let p = Page(rawValue: raw) { page = p }
        }
        .onAppear { DebugSnapshot.startIfRequested() }
        #endif
    }

    @ViewBuilder
    private var detail: some View {
        switch page {
        case .dashboard: DashboardView()
        case .clean: CleanView()
        case .privacy: PrivacyView()
        case .security: SecurityView()
        case .extensions: ExtensionsView()
        case .updates: UpdatesView()
        case .exclusions: ExclusionsView()
        case .optimize: OptimizeView()
        case .uninstall: UninstallView()
        case .analyze: DiskAnalyzerView()
        case .largeFiles: LargeFilesView()
        case .duplicates: DuplicatesView()
        case .downloads: DownloadsView()
        case .devPurge: DevPurgeView()
        case .installers: InstallersView()
        case .startup: StartupItemsView()
        case .history: HistoryView()
        case .about: AboutView()
        }
    }
}

/// Bas de la barre laterale: etat du Mac et espace libere, toujours visibles.
private struct SidebarFooter: View {
    @EnvironmentObject private var monitor: SystemMonitor
    @Environment(\.openPage) private var openPage
    @State private var freed = History.totalFreed

    var body: some View {
        let score = monitor.health.score
        Button { openPage(.dashboard) } label: {
            HStack(spacing: 10) {
                HealthRing(score: score, lineWidth: 4, compact: true).frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Santé \(score) / 100").font(.caption.weight(.semibold))
                    Text("\(Fmt.bytes(monitor.diskFree)) libres").font(.caption2).foregroundStyle(.secondary)
                    if freed > 0 { Text("\(Fmt.bytes(freed)) libérés").font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .cardBackground(cornerRadius: 12)
        }
        .buttonStyle(.plain)
        .padding(10)
        .onReceive(NotificationCenter.default.publisher(for: .lustraHistoryChanged)) { _ in freed = History.totalFreed }
    }
}
