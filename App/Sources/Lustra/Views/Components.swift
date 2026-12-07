import AppKit
import SwiftUI

enum Fmt {
    /// Tailles en unites francaises (base 1000, comme le Finder): 0 o, 512 Ko, 1,4 Go.
    static func bytes(_ value: Int64) -> String {
        let units = ["o", "Ko", "Mo", "Go", "To"]
        var v = Double(max(value, 0))
        var i = 0
        while v >= 1000, i < units.count - 1 { v /= 1000; i += 1 }
        let digits = i == 0 || v >= 100 ? 0 : 1
        return v.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "fr_FR"))) + " " + units[i]
    }

    static func bytes(_ value: Double) -> String { bytes(Int64(value)) }

    static func percent(_ value: Double) -> String { String(format: "%.0f %%", value) }

    static func rate(_ bytesPerSecond: Double) -> String { bytes(bytesPerSecond) + "/s" }

    static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "--" }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let days = Int(seconds) / 86_400, hours = Int(seconds) % 86_400 / 3600
        return days > 0 ? "\(days) j \(hours) h" : "\(hours) h \(Int(seconds) % 3600 / 60) min"
    }
}

/// Navigation entre pages depuis n'importe quelle vue.
struct OpenPageKey: EnvironmentKey {
    static let defaultValue: (Page) -> Void = { _ in }
}

extension EnvironmentValues {
    var openPage: (Page) -> Void {
        get { self[OpenPageKey.self] }
        set { self[OpenPageKey.self] = newValue }
    }
}

/// Conteneur standard: en-tete + contenu qui remplit la page sans jamais forcer la taille de la fenetre.
struct PageScaffold<Trailing: View, Content: View>: View {
    let page: Page
    let subtitle: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                IconBadge(icon: page.icon, section: page.section)
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.title).font(.system(.title2, design: .rounded).weight(.bold))
                    Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                trailing().fixedSize()
            }
            content()
        }
        .padding(20)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .background { SectionWash(section: page.section) }
        .tint(page.section == .home || page.section == .lustra ? Theme.accent : page.section.colors[1])
    }
}

extension PageScaffold where Trailing == EmptyView {
    init(page: Page, subtitle: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(page: page, subtitle: subtitle, trailing: { EmptyView() }, content: content)
    }
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline).foregroundStyle(.secondary) }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

extension View {
    /// Fond de carte commun: surface legerement relevee + fin liseré.
    func cardBackground(cornerRadius: CGFloat = Theme.corner) -> some View {
        background(.background.secondary, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.quaternary.opacity(0.6)))
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var detail = ""
    var progress: Double?
    var tint: Color = .accentColor
    var icon: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon ?? "circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 24, height: 24)
                    .background(tint.opacity(0.15), in: Circle())
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Text(value).font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            if let progress { ProgressView(value: min(max(progress, 0), 1)).tint(tint) }
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).help(detail) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 132, maxHeight: 132, alignment: .topLeading)
        .cardBackground()
    }
}

/// Etat vide centre avec un bouton d'action.
struct EmptyAction: View {
    let icon: String
    let title: String
    let message: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.gradient).opacity(0.14).frame(width: 110, height: 110)
                Image(systemName: icon).font(.system(size: 46, weight: .medium)).foregroundStyle(Theme.gradient)
            }
            Text(title).font(.system(.title3, design: .rounded).weight(.bold))
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            Button(button, action: action).buttonStyle(.borderedProminent).controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct RevealButton: View {
    let url: URL
    var body: some View {
        Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.borderless)
            .help("Afficher dans le Finder")
    }
}

enum Alerts {
    static func confirm(_ title: String, _ message: String, button: String, destructive: Bool = true) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = destructive ? .warning : .informational
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Annuler")
        if destructive { alert.buttons.first?.hasDestructiveAction = true }
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func info(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}

/// Tableau a cocher + mise a la corbeille, partage par plusieurs outils.
struct SelectableFileList: View {
    @Binding var items: [FileItem]
    @Binding var selected: Set<URL>
    var dateLabel = "Modifié"
    var historyLabel: String

    var body: some View {
        VStack(spacing: 8) {
            Table(items) {
                TableColumn("") { item in
                    Toggle("", isOn: Binding(
                        get: { selected.contains(item.url) },
                        set: { if $0 { selected.insert(item.url) } else { selected.remove(item.url) } }
                    ))
                    .labelsHidden()
                }
                .width(22)
                TableColumn("Nom") { item in
                    HStack(spacing: 6) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 16, height: 16)
                        Text(item.name).lineLimit(1)
                        if let note = item.note { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .help(item.url.path)
                }
                TableColumn("Emplacement") { item in
                    Text(Paths.tilde(item.url.deletingLastPathComponent()))
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                TableColumn(dateLabel) { Text(Fmt.relativeDate($0.date)).foregroundStyle(.secondary) }.width(min: 80, ideal: 120)
                TableColumn("Taille") { Text(Fmt.bytes($0.size)).monospacedDigit() }.width(min: 60, ideal: 80)
                TableColumn("") { RevealButton(url: $0.url) }.width(22)
            }

            HStack {
                Button("Tout cocher") { selected = Set(items.map(\.url)) }.disabled(items.isEmpty)
                Button("Tout décocher") { selected.removeAll() }.disabled(selected.isEmpty)
                Spacer()
                Text("\(selected.count) sélectionné(s) - \(Fmt.bytes(selectedSize))").foregroundStyle(.secondary).monospacedDigit()
                Button(role: .destructive) { trashSelected() } label: { Label("Mettre à la corbeille", systemImage: "trash") }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(selected.isEmpty)
            }
        }
    }

    private var selectedSize: Int64 { items.filter { selected.contains($0.url) }.reduce(0) { $0 + $1.size } }

    private func trashSelected() {
        let chosen = items.filter { selected.contains($0.url) }
        guard Alerts.confirm("Mettre \(chosen.count) élément(s) à la corbeille ?",
                             "\(Fmt.bytes(selectedSize)) seront déplacés dans la corbeille. Vous pourrez les récupérer tant qu'elle n'est pas vidée.",
                             button: "Mettre à la corbeille") else { return }
        let outcome = FileOps.remove(chosen.map { ($0.url, $0.size) }, mode: .trash)
        let gone = Set(chosen.map(\.url).filter { !FileOps.exists($0) })
        items.removeAll { gone.contains($0.url) }
        selected.subtract(gone)
        History.record(kind: historyLabel, items: outcome.removed, bytes: outcome.freed)
        if !outcome.failures.isEmpty {
            Alerts.info("\(outcome.failures.count) élément(s) n'ont pas pu être déplacés", outcome.failures.prefix(8).joined(separator: "\n"))
        }
    }
}

/// Progression d'une recherche longue: compteur de fichiers + bouton Arreter.
struct ScanStatus: View {
    let count: Int
    let stop: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("\(count) fichiers parcourus").monospacedDigit().foregroundStyle(.secondary)
            Button("Arrêter", action: stop)
        }
    }
}
