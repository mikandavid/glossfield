import Darwin
import Foundation

// The usual macOS per-process convention: 100% CPU equals one fully busy core.
enum CPUActivity: Int {
    case quiet, working, warm, hot

    static func level(_ current: Double?, after previous: AppUsage?) -> CPUActivity {
        guard let now = current else { return .quiet }
        // Two busy intervals before a warning. A little hysteresis avoids chatter.
        let prior = previous?.cpu ?? 0
        if now >= 85 && prior >= 85 || previous?.activity == .hot && now >= 72 { return .hot }
        if now >= 40 && prior >= 40 || (previous?.activity.rawValue ?? 0) >= 2 && now >= 33 { return .warm }
        if now >= 12 || previous?.activity == .working && now >= 8 { return .working }
        return .quiet
    }
}
struct CPUProcess {
    let pid: pid_t
    let name: String
    let percent: Double
}
struct AppUsage {
    let cpu: Double?
    let bytes: UInt64
    let activity: CPUActivity
    let large: Bool
    var processCount = 1
    var busiest: CPUProcess?
    var showBusiest: Bool { activity != .quiet && (busiest?.percent ?? 0) >= 1 }

    init(cpu: Double?, bytes: UInt64, memory: UInt64, previous: AppUsage?) {
        self.cpu = cpu
        self.bytes = bytes
        activity = CPUActivity.level(cpu, after: previous)
        // The violet mark denotes a large share, not memory pressure.
        large = memory > 0 && bytes >= (previous?.large == true ? memory / 9 : memory / 8)
    }
    var cpuText: String { cpu.map(AppUsage.percent) ?? "…" }
    static func percent(_ cpu: Double) -> String {
        if cpu > 0 && cpu < 1 { return "<1%" }
        return "\(Int(cpu.rounded()))%"
    }
    var memoryText: String {
        if bytes < (1 << 30) { return "\(max(1,Int((Double(bytes)/1_048_576).rounded()))) MB" }
        return String(format: "%.1f GB", Double(bytes) / 1_073_741_824)
    }
}

// One instance confined to a serial utility queue. Build a parent map once per
// poll, then read resource counters for taskbar apps and their descendants only.
// No arguments, window titles, clipboard data or file contents are collected.
final class UsageReader {
    private struct Counter {
        let start: UInt64
        let time: UInt64
        let owner: String
    }
    private var counters = [pid_t: Counter]()
    private var previous = [String: AppUsage]()
    private var last: UInt64 = 0
    private var pids = [pid_t](repeating: 0, count: 1024)
    private var children = [pid_t: [pid_t]]()
    private let memory = ProcessInfo.processInfo.physicalMemory
    private let maximumInterval: UInt64 = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return 18_000_000_000 * UInt64(info.denom) / UInt64(info.numer)
    }()
    private func readTree() {
        children.removeAll(keepingCapacity: true)
        var count = 0
        repeat {
            let bytes = pids.withUnsafeMutableBytes { raw in
                proc_listpids(UInt32(PROC_UID_ONLY), getuid(), raw.baseAddress, Int32(raw.count))
            }
            count = max(0, Int(bytes) / MemoryLayout<pid_t>.stride)
            if count < pids.count - 1 || pids.count >= 32768 { break }
            pids = [pid_t](repeating: 0, count: pids.count * 2)
        } while true
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.stride)
        for pid in pids.prefix(count) where pid > 1 {
            var info = proc_bsdshortinfo()
            guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size, info.pbsi_ppid > 1 else {
                continue
            }
            children[pid_t(info.pbsi_ppid), default: []].append(pid)
        }
    }
    private func shortName(_ pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 256)
        let n = proc_name(pid, &buf, UInt32(buf.count))
        guard n > 0 else { return nil }
        var name = String(cString: buf)
        if n >= 31 {
            if let cut = name.range(of: " Help", options: .backwards) {
                name = String(name[..<cut.lowerBound]) + " helper"
            } else {
                name += "…"
            }
        }
        return name
    }
    func sample(_ roots: [pid_t: String]) -> [String: AppUsage] {
        let now = mach_absolute_time()
        let elapsed = now &- last
        let recent = last > 0 && elapsed > 0 && elapsed < maximumInterval
        readTree()
        var counts = [String: Int]()
        var top = [String: (pid_t, UInt64)]()
        var next = [pid_t: Counter]()
        var footprint = [String: UInt64]()
        var consumed = [String: UInt64]()
        var queue = Array(roots)
        var seen = Set(roots.keys)
        var index = 0
        while index < queue.count {
            let (pid, id) = queue[index]
            index += 1
            guard pid > 1 else { continue }
            var data = rusage_info_v0()
            let rc = withUnsafeMutablePointer(to: &data) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V0, $0)
                }
            }
            guard rc == 0 else { continue }
            counts[id, default: 0] += 1
            footprint[id, default: 0] += data.ri_phys_footprint
            let time = data.ri_user_time + data.ri_system_time
            let start = data.ri_proc_start_abstime
            next[pid] = Counter(start: start, time: time, owner: id)
            if recent {
                var delta: UInt64?
                if let old = counters[pid], old.owner == id, old.start == start, time >= old.time {
                    delta = time - old.time
                } else if start >= last && start <= now {
                    delta = time
                }
                if let delta = delta {
                    consumed[id, default: 0] += delta
                    if delta > (top[id]?.1 ?? 0) { top[id] = (pid, delta) }
                }
            }
            if let descendants = children[pid] {
                for child in descendants where seen.insert(child).inserted { queue.append((child, id)) }
            }
        }
        var result = [String: AppUsage]()
        for (id, bytes) in footprint {
            let cpu = consumed[id].map { 100 * Double($0) / Double(elapsed) }
            var usage = AppUsage(
                cpu: cpu, bytes: bytes, memory: memory, previous: recent ? previous[id] : nil)
            usage.processCount = counts[id] ?? 1
            if usage.activity != .quiet, usage.processCount > 1, let (pid, time) = top[id] {
                let name = roots[pid] == nil ? shortName(pid) : "Main process"
                if let name = name {
                    usage.busiest = CPUProcess(
                        pid: pid, name: name, percent: 100 * Double(time) / Double(elapsed))
                }
            }
            result[id] = usage
        }
        last = now
        previous = result
        counters = next
        return result
    }
}

// Driven by the existing desktop cadence. No extra repeating timer or process.
final class AppSampler {
    private let queue = DispatchQueue(label: "io.github.glossfield.desktop.usage", qos: .utility)
    private var reader = UsageReader()
    private var lastPoll: TimeInterval = -100
    private var sampling = false
    private var roots = [pid_t: String]()
    func track(_ apps: [pid_t: String]) {
        if roots != apps {
            roots = apps
            if apps.isEmpty { reset() }
        }
    }
    func reset() {
        lastPoll = -100
        reader = UsageReader()
        sampling = false
    }
    func poll(_ completed: @escaping ([String: AppUsage]) -> Void) {
        let stamp = ProcessInfo.processInfo.systemUptime
        guard !roots.isEmpty, !sampling, stamp - lastPoll >= 3.65 else { return }
        lastPoll = stamp
        sampling = true
        let apps = roots
        let source = reader
        queue.async {
            let snapshot = source.sample(apps)
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.reader === source else { return }
                self.sampling = false
                if self.roots == apps { completed(snapshot) }
            }
        }
    }
}
