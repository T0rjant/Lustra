import Darwin
import Foundation
import IOKit.ps

struct ProcessInfoRow: Identifiable, Hashable {
    let pid: Int32
    let name: String
    let cpu: Double
    let memory: Int64
    var id: Int32 { pid }
}

struct BatteryInfo {
    var percent: Double
    var charging: Bool
    var onAC: Bool
    var cycles: Int?
    var healthPercent: Double?
    var minutesLeft: Int?
}

/// Moniteur systeme natif, partage par le tableau de bord et la barre des menus.
@MainActor
final class SystemMonitor: ObservableObject {
    @Published private(set) var cpu: Double = 0
    @Published private(set) var memoryUsed: Double = 0
    let memoryTotal = Double(ProcessInfo.processInfo.physicalMemory)
    @Published private(set) var swapUsed: Double = 0
    @Published private(set) var diskFree: Double = 0
    @Published private(set) var diskTotal: Double = 0
    @Published private(set) var battery: BatteryInfo?
    @Published private(set) var netIn: Double = 0
    @Published private(set) var netOut: Double = 0
    @Published private(set) var processes: [ProcessInfoRow] = []

    let cpuName = SystemMonitor.sysctlString("machdep.cpu.brand_string") ?? "Processeur"
    let modelID = SystemMonitor.sysctlString("hw.model") ?? "Mac"
    let coreCount = ProcessInfo.processInfo.activeProcessorCount

    /// Nombre de vues qui demandent la liste des processus (tableau de bord visible).
    var wantsProcesses = 0

    private var previousTicks: (used: UInt64, total: UInt64)?
    private var previousNet: (rx: UInt64, tx: UInt64, time: Date)?
    private var timer: Timer?
    private var tick = 0

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    var memoryPercent: Double { memoryTotal > 0 ? memoryUsed / memoryTotal * 100 : 0 }
    var diskUsedPercent: Double { diskTotal > 0 ? (diskTotal - diskFree) / diskTotal * 100 : 0 }
    var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Score de sante sur 100 et le principal point d'attention.
    var health: (score: Int, advice: String) {
        var score = 100
        var advice = "Tout va bien"
        func penalty(_ value: Int, _ text: String) {
            score -= value
            if value >= 10 { advice = text }
        }
        if diskUsedPercent > 95 { penalty(30, "Disque presque plein: lancez un nettoyage") }
        else if diskUsedPercent > 85 { penalty(15, "Disque bien rempli: lancez un nettoyage") }
        if memoryPercent > 90 { penalty(15, "Mémoire saturée: fermez des applications") }
        else if memoryPercent > 80 { penalty(5, "") }
        if swapUsed > 4 * 1_073_741_824 { penalty(10, "Beaucoup de swap: le Mac manque de mémoire") }
        if cpu > 85 { penalty(10, "Processeur très sollicité") }
        if let h = battery?.healthPercent, h < 80 { penalty(10, "Batterie usée (\(Int(h)) %)") }
        if uptime > 14 * 86_400 { penalty(5, "Pensez à redémarrer de temps en temps") }
        return (max(score, 0), advice)
    }

    func refresh() {
        if let ticks = Self.cpuTicks() {
            if let prev = previousTicks, ticks.total > prev.total {
                cpu = Double(ticks.used - prev.used) / Double(ticks.total - prev.total) * 100
            }
            previousTicks = ticks
        }
        memoryUsed = Self.memoryUsed() ?? memoryUsed
        swapUsed = Self.swapUsed()
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) {
            diskFree = Double(v.volumeAvailableCapacityForImportantUsage ?? 0)
            diskTotal = Double(v.volumeTotalCapacity ?? 0)
        }
        let now = Date()
        let net = Self.networkBytes()
        if let prev = previousNet, net.rx >= prev.rx, net.tx >= prev.tx {
            let dt = now.timeIntervalSince(prev.time)
            netIn = Double(net.rx - prev.rx) / dt
            netOut = Double(net.tx - prev.tx) / dt
        }
        previousNet = (net.rx, net.tx, now)

        tick += 1
        if tick % 5 == 1 { battery = Self.batteryInfo() }
        if wantsProcesses > 0 { Task { processes = await Self.topProcesses() } }
    }

    // MARK: Lectures bas niveau

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    private static func cpuTicks() -> (used: UInt64, total: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let user = UInt64(info.cpu_ticks.0), system = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2), nice = UInt64(info.cpu_ticks.3)
        return (user + system + nice, user + system + idle + nice)
    }

    private static func memoryUsed() -> Double? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let used = Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        return used * Double(vm_kernel_page_size)
    }

    private static func swapUsed() -> Double {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return Double(usage.xsu_used)
    }

    private static func networkBytes() -> (rx: UInt64, tx: UInt64) {
        var rx: UInt64 = 0, tx: UInt64 = 0
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return (0, 0) }
        defer { freeifaddrs(addrs) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let name = String(cString: p.pointee.ifa_name)
            if p.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), name.hasPrefix("en"),
               let data = p.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                rx += UInt64(data.pointee.ifi_ibytes)
                tx += UInt64(data.pointee.ifi_obytes)
            }
            ptr = p.pointee.ifa_next
        }
        return (rx, tx)
    }

    private static func batteryInfo() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let current = d[kIOPSCurrentCapacityKey] as? Double ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Double ?? 100
            var info = BatteryInfo(percent: max > 0 ? current / max * 100 : current,
                                   charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                                   onAC: (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue)
            if let t = d[kIOPSTimeToEmptyKey] as? Int, t > 0 { info.minutesLeft = t }
            let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
            if service != 0 {
                defer { IOObjectRelease(service) }
                func prop(_ key: String) -> Int? {
                    IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
                }
                info.cycles = prop("CycleCount")
                if let design = prop("DesignCapacity"), design > 0, let raw = prop("AppleRawMaxCapacity") ?? prop("NominalChargeCapacity") {
                    info.healthPercent = min(100, Double(raw) / Double(design) * 100)
                }
            }
            return info
        }
        return nil
    }

    private static func topProcesses() async -> [ProcessInfoRow] {
        let (code, out) = await Shell.run("/bin/ps", ["-Aceo", "pid=,pcpu=,rss=,comm=", "-r"])
        guard code == 0 else { return [] }
        return out.split(separator: "\n").prefix(8).compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let pid = Int32(parts[0]), let cpu = Double(parts[1]), let rss = Int64(parts[2]) else { return nil }
            return ProcessInfoRow(pid: pid, name: String(parts[3]), cpu: cpu, memory: rss * 1024)
        }
    }
}
