import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var monitor: SystemMonitor
    @Environment(\.openPage) private var openPage
    @State private var totalFreed = History.totalFreed

    private let columns = [GridItem(.adaptive(minimum: 190), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                shortcuts
                LazyVGrid(columns: columns, spacing: 12) {
                    StatTile(title: "Processeur", value: Fmt.percent(monitor.cpu),
                             detail: "\(monitor.cpuName) - \(monitor.coreCount) cœurs",
                             progress: monitor.cpu / 100, tint: Theme.lagoon, icon: "cpu")
                    StatTile(title: "Mémoire", value: Fmt.percent(monitor.memoryPercent),
                             detail: "\(Fmt.bytes(monitor.memoryUsed)) sur \(Fmt.bytes(monitor.memoryTotal)) - swap \(Fmt.bytes(monitor.swapUsed))",
                             progress: monitor.memoryPercent / 100, tint: Theme.violet, icon: "memorychip")
                    StatTile(title: "Disque", value: "\(Fmt.bytes(monitor.diskFree)) libres",
                             detail: "\(Fmt.percent(monitor.diskUsedPercent)) utilisés sur \(Fmt.bytes(monitor.diskTotal))",
                             progress: monitor.diskUsedPercent / 100,
                             tint: monitor.diskUsedPercent > 85 ? .red : .orange, icon: "internaldrive")
                    if let b = monitor.battery {
                        StatTile(title: "Batterie", value: Fmt.percent(b.percent), detail: batteryDetail(b),
                                 progress: b.percent / 100, tint: .green, icon: b.charging ? "battery.100.bolt" : "battery.75")
                    }
                    StatTile(title: "Réseau", value: "↓ \(Fmt.rate(monitor.netIn))",
                             detail: "↑ \(Fmt.rate(monitor.netOut))", tint: Theme.indigo, icon: "network")
                    StatTile(title: "Allumé depuis", value: Fmt.duration(monitor.uptime),
                             detail: "Libéré par Lustra: \(Fmt.bytes(totalFreed))", tint: .pink, icon: "clock")
                }

                Card(title: "Processus les plus gourmands") {
                    if monitor.processes.isEmpty {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    ForEach(monitor.processes) { p in
                        HStack {
                            Text(p.name).lineLimit(1)
                            Spacer()
                            Text(String(format: "%.1f %% CPU", p.cpu)).monospacedDigit().foregroundStyle(.secondary)
                            Text(Fmt.bytes(p.memory)).monospacedDigit().frame(width: 90, alignment: .trailing)
                            Button { quit(p) } label: { Image(systemName: "xmark.circle") }
                                .buttonStyle(.borderless)
                                .help("Forcer à quitter \(p.name)")
                        }
                        .font(.callout)
                    }
                }
            }
            .padding(20)
        }
        .background { SectionWash(section: .home) }
        .onAppear { monitor.wantsProcesses += 1; monitor.refresh() }
        .onDisappear { monitor.wantsProcesses -= 1 }
        .onReceive(NotificationCenter.default.publisher(for: .lustraHistoryChanged)) { _ in totalFreed = History.totalFreed }
    }

    private var hero: some View {
        let health = monitor.health
        return HStack(spacing: 22) {
            HealthRing(score: health.score, onGradient: true).frame(width: 108, height: 108)
            VStack(alignment: .leading, spacing: 6) {
                Text(greeting).font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                Text(health.score >= 80 ? "Votre Mac est en forme" : health.score >= 55 ? "Votre Mac mérite un coup d'éclat" : "Votre Mac a besoin d'attention")
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                Text(health.advice).foregroundStyle(.white.opacity(0.85))
                HStack(spacing: 10) {
                    Button { openPage(.clean) } label: { Label("Nettoyer", systemImage: "sparkles") }
                        .buttonStyle(PillButtonStyle())
                    Button { openPage(.optimize) } label: { Label("Optimiser", systemImage: "bolt.horizontal") }
                        .buttonStyle(PillButtonStyle(filled: false))
                    Button { openPage(.security) } label: { Label("Sécurité", systemImage: "checkmark.shield") }
                        .buttonStyle(PillButtonStyle(filled: false))
                }
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .background {
            ZStack {
                Theme.gradient
                // Reflets lumineux: rappel du "lustre" du nom.
                Circle().fill(.white.opacity(0.10)).frame(width: 260).offset(x: 300, y: -90).blur(radius: 2)
                Circle().fill(.white.opacity(0.06)).frame(width: 180).offset(x: 420, y: 60)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .shadow(color: Theme.indigo.opacity(0.25), radius: 14, y: 6)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 6 ? "Bonne nuit" : hour < 18 ? "Bonjour" : "Bonsoir"
    }

    private var shortcuts: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach([Page.updates, .privacy, .largeFiles, .uninstall, .startup, .analyze]) { p in
                Button { openPage(p) } label: {
                    HStack(spacing: 10) {
                        IconBadge(icon: p.icon, section: p.section, size: 30)
                        Text(p.title).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .contentShape(Rectangle())
                    .cardBackground(cornerRadius: 12)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func batteryDetail(_ b: BatteryInfo) -> String {
        var parts: [String] = [b.charging ? "en charge" : (b.onAC ? "branché" : "sur batterie")]
        if let h = b.healthPercent { parts.append("santé \(Int(h)) %") }
        if let c = b.cycles { parts.append("\(c) cycles") }
        if let m = b.minutesLeft, !b.onAC { parts.append("\(m / 60) h \(m % 60) restantes") }
        return parts.joined(separator: " - ")
    }

    private func quit(_ p: ProcessInfoRow) {
        guard Alerts.confirm("Forcer à quitter \(p.name) ?", "Les données non enregistrées de ce processus seront perdues.",
                             button: "Forcer à quitter") else { return }
        if kill(p.pid, SIGTERM) != 0 {
            Alerts.info("Impossible de quitter \(p.name)", "Ce processus appartient au système ou a un autre utilisateur.")
        }
    }
}

struct HealthRing: View {
    let score: Int
    var lineWidth: CGFloat = 10
    var compact = false
    var onGradient = false

    var body: some View {
        ZStack {
            Circle().stroke(onGradient ? AnyShapeStyle(.white.opacity(0.22)) : AnyShapeStyle(.quaternary), lineWidth: lineWidth)
            Circle().trim(from: 0, to: CGFloat(score) / 100)
                .stroke(onGradient ? AnyShapeStyle(.white) : AnyShapeStyle(color.gradient),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut, value: score)
            if compact {
                Text("\(score)").font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit()
            } else {
                VStack(spacing: 0) {
                    Text("\(score)").font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("/ 100").font(.caption2).opacity(0.7)
                }
                .foregroundStyle(onGradient ? .white : .primary)
            }
        }
    }

    private var color: Color { score >= 80 ? .green : score >= 55 ? .orange : .red }
}

struct MenuBarLabel: View {
    @EnvironmentObject var monitor: SystemMonitor

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkles")
            Text(String(format: "%.0f%%", monitor.cpu)).monospacedDigit()
        }
    }
}

struct MenuBarView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                BrandMark().scaleEffect(0.85, anchor: .leading)
                Spacer()
                Text("Santé \(monitor.health.score)").font(.caption).foregroundStyle(.secondary)
            }
            gauge("Processeur", value: monitor.cpu, detail: Fmt.percent(monitor.cpu), tint: Theme.lagoon)
            gauge("Mémoire", value: monitor.memoryPercent,
                  detail: "\(Fmt.bytes(monitor.memoryUsed)) / \(Fmt.bytes(monitor.memoryTotal))", tint: .indigo)
            gauge("Disque", value: monitor.diskUsedPercent, detail: "\(Fmt.bytes(monitor.diskFree)) libres", tint: .orange)
            if let b = monitor.battery {
                gauge("Batterie", value: b.percent, detail: Fmt.percent(b.percent), tint: .green)
            }
            Divider()
            HStack {
                Button("Ouvrir Lustra") {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                Spacer()
                Button("Quitter") { NSApp.terminate(nil) }
            }
            AuthorCredit().font(.caption2).frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(14)
        .frame(width: 280)
    }

    private func gauge(_ title: String, value: Double, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.callout)
                Spacer()
                Text(detail).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: min(max(value / 100, 0), 1)).tint(tint)
        }
    }
}
