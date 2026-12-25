import Foundation
import Darwin
import AppKit

/// One user-facing application, with the CPU and memory of all of its helper processes folded in.
struct AppProcessReading: Identifiable {
    /// The outermost application bundle path is a stable identity across launches and helper churn.
    var id: String { bundlePath }
    let bundlePath: String
    let bundleIdentifier: String?
    let name: String
    /// Every regular app process whose executable is the bundle's main binary (normally one,
    /// more for apps such as Edge that host several independent browser instances).
    let rootPIDs: [pid_t]
    let processCount: Int
    let cpuPercent: Double
    let memoryBytes: UInt64
    var icon: NSImage?

    var mainPID: pid_t { rootPIDs.first ?? 0 }
    var memoryGiB: Double { Double(memoryBytes) / 1_073_741_824 }

    /// Combined ranking used by the compact card: 1% of one core ≈ 0.125 GiB of resident memory.
    /// Equivalently, one GiB of memory contributes 8 points. This favours apps that tax either
    /// CPU or memory while still surfacing an app that is busy on several cores.
    var loadScore: Double { max(0, cpuPercent) + memoryGiB * 8.0 }
}

enum ProcessRanking: String, CaseIterable, Identifiable {
    case combined
    case cpu
    case memory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .combined: return "综合"
        case .cpu: return "CPU"
        case .memory: return "内存"
        }
    }

    func sorted(_ apps: [AppProcessReading]) -> [AppProcessReading] {
        apps.sorted { lhs, rhs in
            let left: Double
            let right: Double
            switch self {
            case .combined:
                left = lhs.loadScore
                right = rhs.loadScore
            case .cpu:
                left = lhs.cpuPercent
                right = rhs.cpuPercent
            case .memory:
                left = lhs.memoryBytes > 0 ? Double(lhs.memoryBytes) : 0
                right = rhs.memoryBytes > 0 ? Double(rhs.memoryBytes) : 0
            }
            if abs(left - right) > 0.0001 { return left > right }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}

/// Samples per-process CPU time and physical footprint with libproc, then groups helpers by
/// their outermost `.app` bundle. Only regular, non-system applications owned by the current
/// user and readable without elevated privileges are returned.
final class ProcessSampler {
    private struct ProcessUsage {
        let cpuNanos: UInt64
        let footprint: UInt64
        let startAbstime: UInt64
    }

    private struct Group {
        var cpuPercent: Double = 0
        var footprint: UInt64 = 0
        var rootPIDs: Set<pid_t> = []
        var processCount: Int = 0
    }

    private var previous: [pid_t: ProcessUsage] = [:]
    private var previousTime: TimeInterval?

    private static let gib: Double = 1_073_741_824
    private static let selfBundlePath = Bundle.main.bundleURL.standardizedFileURL.path

    func reset() {
        previous = [:]
        previousTime = nil
    }

    func sample() -> [AppProcessReading] {
        let now = ProcessInfo.processInfo.systemUptime
        let pids = Self.allPIDs()
        var current: [pid_t: ProcessUsage] = [:]
        current.reserveCapacity(pids.count * 2)
        var paths: [pid_t: String] = [:]
        paths.reserveCapacity(pids.count)

        for pid in pids {
            guard let usage = Self.readUsage(pid) else { continue }
            current[pid] = usage
            if let path = Self.executablePath(pid) { paths[pid] = path }
        }

        let elapsed = previousTime.map { now - $0 } ?? 0
        var groups: [String: Group] = [:]

        for (pid, usage) in current {
            guard let path = paths[pid], let bundlePath = Self.outermostAppPath(path) else { continue }
            let isMainExecutable = path.hasPrefix(bundlePath + "/Contents/MacOS/")

            var group = groups[bundlePath] ?? Group()
            group.processCount += 1
            group.footprint &+= usage.footprint
            if isMainExecutable { group.rootPIDs.insert(pid) }

            if elapsed > 0.05, let old = previous[pid], old.startAbstime == usage.startAbstime {
                let delta = usage.cpuNanos >= old.cpuNanos ? usage.cpuNanos - old.cpuNanos : 0
                group.cpuPercent += Double(delta) / (elapsed * 1_000_000_000) * 100
            }
            groups[bundlePath] = group
        }

        previous = current
        previousTime = now

        var readings: [AppProcessReading] = []
        for (bundlePath, group) in groups {
            guard !group.rootPIDs.isEmpty else { continue }
            let roots = group.rootPIDs.sorted()
            // Not every binary under Contents/MacOS is a regular Dock application; keep only
            // those that AppKit itself identifies as regular user-facing apps.
            let regularRoots = roots.filter { pid in
                NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
            }
            guard let primary = regularRoots.first,
                  let application = NSRunningApplication(processIdentifier: primary) else { continue }
            let bundleID = application.bundleIdentifier
            guard bundleID != "com.pulsedeck.mac" else { continue }
            guard bundlePath != Self.selfBundlePath else { continue }
            guard !Self.isSystemPath(bundlePath) else { continue }
            let name = application.localizedName
                ?? (Bundle(path: bundlePath)?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
            let cpu = group.cpuPercent.isFinite ? max(0, group.cpuPercent) : 0
            readings.append(
                AppProcessReading(
                    bundlePath: bundlePath,
                    bundleIdentifier: bundleID,
                    name: name,
                    rootPIDs: regularRoots,
                    processCount: group.processCount,
                    cpuPercent: cpu < 0.05 ? 0 : cpu,
                    memoryBytes: group.footprint,
                    icon: nil
                )
            )
        }
        return readings
    }

    // MARK: libproc

    private static func allPIDs() -> [pid_t] {
        let stride = MemoryLayout<pid_t>.size
        let estimate = Int(proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0))
        let capacity = max(256, estimate / stride + 128)
        var pids = [pid_t](repeating: 0, count: capacity)
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(capacity * stride))
        guard bytes > 0 else { return [] }
        let count = min(capacity, Int(bytes) / stride)
        return Array(pids.prefix(count)).filter { $0 > 0 }
    }

    private static func readUsage(_ pid: pid_t) -> ProcessUsage? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
            }
        }
        guard result == 0 else { return nil }
        return ProcessUsage(
            cpuNanos: info.ri_user_time &+ info.ri_system_time,
            footprint: info.ri_phys_footprint,
            startAbstime: info.ri_proc_start_abstime
        )
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(cString: buffer)
    }

    /// `/Applications/Microsoft Edge.app/Contents/Frameworks/…/Helper.app/Contents/MacOS/Helper`
    /// resolves to `/Applications/Microsoft Edge.app`, folding every helper into its parent app.
    static func outermostAppPath(_ executablePath: String) -> String? {
        guard let range = executablePath.range(of: ".app/Contents/") else { return nil }
        return String(executablePath[..<range.lowerBound]) + ".app"
    }

    private static func isSystemPath(_ path: String) -> Bool {
        let systemPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/"]
        return systemPrefixes.contains { path.hasPrefix($0) }
    }
}
