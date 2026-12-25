import Foundation
import Darwin
import IOKit

// MARK: - sysctl helpers

enum SysCtl {
    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    static func int(_ name: String) -> Int? {
        var value: Int = 0
        var size = MemoryLayout<Int>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }
}

extension HardwareInfo {
    static func current() -> HardwareInfo {
        let ncpu = SysCtl.int("hw.ncpu") ?? ProcessInfo.processInfo.processorCount
        let performance = SysCtl.int("hw.perflevel0.logicalcpu")
            ?? SysCtl.int("hw.perflevel0.physicalcpu") ?? 0
        let efficiency = SysCtl.int("hw.perflevel1.logicalcpu")
            ?? SysCtl.int("hw.perflevel1.physicalcpu") ?? 0
        let clustered = performance > 0 && efficiency > 0 && performance + efficiency == ncpu
        let chip = SysCtl.string("machdep.cpu.brand_string") ?? "Apple Silicon"
        return HardwareInfo(
            chipName: chip.trimmingCharacters(in: .whitespacesAndNewlines),
            coreCount: ncpu,
            performanceCores: clustered ? performance : 0,
            efficiencyCores: clustered ? efficiency : 0,
            memoryBytes: ProcessInfo.processInfo.physicalMemory,
            pageSize: UInt64(vm_kernel_page_size),
            hasPerformanceLevels: clustered
        )
    }
}

// MARK: - CPU sampler

/// Diffs the Mach processor tick counters between calls to obtain total and per-core load.
struct CPUSampler {
    private var previousTicks: [UInt64]?
    private var lastPerCore: [Double] = []
    private var lastTotal: Double = 0

    mutating func reset() {
        previousTicks = nil
        lastPerCore = []
        lastTotal = 0
    }

    mutating func sample() -> (total: Double, perCore: [Double])? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let status = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &info,
            &infoCount
        )
        guard status == KERN_SUCCESS, let info else { return nil }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let coreCount = Int(cpuCount)
        let states = Int(CPU_STATE_MAX)
        guard coreCount > 0 else { return nil }
        var ticks = [UInt64](repeating: 0, count: coreCount * states)
        for core in 0..<coreCount {
            for state in 0..<states {
                ticks[core * states + state] = UInt64(UInt32(bitPattern: info[core * states + state]))
            }
        }

        guard let previous = previousTicks, previous.count == ticks.count else {
            previousTicks = ticks
            lastPerCore = [Double](repeating: 0, count: coreCount)
            return nil
        }

        let idleState = Int(CPU_STATE_IDLE)
        var perCore = [Double](repeating: 0, count: coreCount)
        var totalBusy: UInt64 = 0
        var totalTicks: UInt64 = 0

        for core in 0..<coreCount {
            var busy: UInt64 = 0
            var all: UInt64 = 0
            for state in 0..<states {
                let index = core * states + state
                let now = ticks[index]
                let old = previous[index]
                let delta = now >= old ? now - old : 0
                all &+= delta
                if state != idleState { busy &+= delta }
            }
            if all > 0 {
                perCore[core] = min(1, max(0, Double(busy) / Double(all)))
            } else if core < lastPerCore.count {
                perCore[core] = lastPerCore[core]
            }
            totalBusy &+= busy
            totalTicks &+= all
        }

        previousTicks = ticks
        lastPerCore = perCore
        if totalTicks > 0 {
            lastTotal = min(1, max(0, Double(totalBusy) / Double(totalTicks)))
        }
        return (lastTotal, perCore)
    }
}

// MARK: - Memory sampler

enum MemorySampler {
    static func read(hardware: HardwareInfo) -> MemoryReading {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let status = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard status == KERN_SUCCESS else {
            return MemoryReading(total: hardware.memoryBytes)
        }

        let page = hardware.pageSize
        let internalPages = UInt64(stats.internal_page_count)
        let purgeablePages = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeablePages ? internalPages - purgeablePages : 0

        // Activity Monitor-style accounting: Memory Used = App + Wired + Compressed.
        let app = appPages * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let cached = (UInt64(stats.external_page_count) + purgeablePages) * page
        let total = hardware.memoryBytes
        let used = min(total, app &+ wired &+ compressed)

        return MemoryReading(
            total: total,
            used: used,
            app: app,
            wired: wired,
            compressed: compressed,
            cached: cached,
            swapUsed: readSwapUsed()
        )
    }

    private static func readSwapUsed() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return UInt64(usage.xsu_used)
    }
}

// MARK: - Disk capacity

enum DiskCapacityReader {
    static func read() -> DiskReading {
        var stats = statfs()
        guard statfs("/", &stats) == 0 else { return DiskReading() }
        let blockSize = UInt64(max(0, stats.f_bsize))
        let total = UInt64(stats.f_blocks) * blockSize
        let free = UInt64(stats.f_bfree) * blockSize
        let available = UInt64(stats.f_bavail) * blockSize
        let fileSystem = withUnsafePointer(to: &stats.f_fstypename) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 16) { String(cString: $0) }
        }

        var volumeName = "Macintosh HD"
        if let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeNameKey]),
           let name = values.volumeName, !name.isEmpty {
            volumeName = name
        }

        return DiskReading(
            volumeName: volumeName,
            fileSystem: fileSystem.isEmpty ? "APFS" : fileSystem.uppercased(),
            total: total,
            used: total > free ? total - free : 0,
            available: available,
            readRate: 0,
            writeRate: 0
        )
    }
}

// MARK: - Disk throughput

/// Reads the live byte counters of the busiest physical storage driver through IOKit.
final class DiskIOSampler {
    struct Totals {
        var read: UInt64
        var write: UInt64
    }

    private var previous: Totals?
    private var previousTime: TimeInterval?
    private var smoothedRead: Double = 0
    private var smoothedWrite: Double = 0
    private var hasMeasuredRate = false

    func reset() {
        previous = nil
        previousTime = nil
        smoothedRead = 0
        smoothedWrite = 0
        hasMeasuredRate = false
    }

    func sample() -> (read: Double, write: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        guard let totals = readCumulative() else { return (smoothedRead, smoothedWrite) }
        guard let old = previous, let oldTime = previousTime else {
            previous = totals
            previousTime = now
            return (smoothedRead, smoothedWrite)
        }
        defer {
            previous = totals
            previousTime = now
        }
        let elapsed = now - oldTime
        guard elapsed > 0.05 else { return (smoothedRead, smoothedWrite) }
        let readDelta = totals.read >= old.read ? totals.read - old.read : 0
        let writeDelta = totals.write >= old.write ? totals.write - old.write : 0
        let rawRead = Double(readDelta) / elapsed
        let rawWrite = Double(writeDelta) / elapsed
        if hasMeasuredRate {
            smoothedRead = rawRead * 0.46 + smoothedRead * 0.54
            smoothedWrite = rawWrite * 0.46 + smoothedWrite * 0.54
        } else {
            smoothedRead = rawRead
            smoothedWrite = rawWrite
            hasMeasuredRate = true
        }
        return (smoothedRead, smoothedWrite)
    }

    private func readCumulative() -> Totals? {
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var best: Totals?
        while case let drive = IOIteratorNext(iterator), drive != 0 {
            defer { IOObjectRelease(drive) }
            var properties: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(drive, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dictionary = properties?.takeRetainedValue() as? [String: Any],
                  let statistics = dictionary["Statistics"] as? [String: Any] else { continue }
            let read = (statistics["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            let write = (statistics["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            let candidate = Totals(read: read, write: write)
            if let current = best {
                if read &+ write > current.read &+ current.write { best = candidate }
            } else {
                best = candidate
            }
        }
        return best
    }
}

// MARK: - Combined sampler (used on the background queue)

struct RawMetrics {
    var timestamp = Date()
    var cpuTotal: Double
    var perCore: [Double]
    var memory: MemoryReading
    var disk: DiskReading
    var network: NetworkReading
    var apps: [AppProcessReading]
}

final class MetricsSampler {
    let hardware: HardwareInfo
    private var cpu = CPUSampler()
    private let diskIO = DiskIOSampler()
    private let processes = ProcessSampler()
    private let network = NetworkSampler()

    init(hardware: HardwareInfo) {
        self.hardware = hardware
    }

    func reset() {
        cpu.reset()
        diskIO.reset()
        processes.reset()
        network.reset()
    }

    func sample() -> RawMetrics {
        let cpuReading = cpu.sample()
        let memory = MemorySampler.read(hardware: hardware)
        var disk = DiskCapacityReader.read()
        let rates = diskIO.sample()
        disk.readRate = rates.read
        disk.writeRate = rates.write
        let apps = processes.sample()
        let networkReading = network.sample()
        return RawMetrics(
            cpuTotal: cpuReading?.total ?? 0,
            perCore: cpuReading?.perCore ?? [Double](repeating: 0, count: hardware.coreCount),
            memory: memory,
            disk: disk,
            network: networkReading,
            apps: apps
        )
    }
}
