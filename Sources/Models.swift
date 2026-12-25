import Foundation

// MARK: - Hardware

enum CoreKind: String, Codable {
    case performance
    case efficiency
    case generic

    var prefix: String {
        switch self {
        case .performance: return "P"
        case .efficiency: return "E"
        case .generic: return "C"
        }
    }
}

struct HardwareInfo: Equatable {
    let chipName: String
    let coreCount: Int
    let performanceCores: Int
    let efficiencyCores: Int
    let memoryBytes: UInt64
    let pageSize: UInt64
    let hasPerformanceLevels: Bool

    func kind(for index: Int) -> CoreKind {
        guard hasPerformanceLevels else { return .generic }
        return index < performanceCores ? .performance : .efficiency
    }

    func sequence(for index: Int) -> Int {
        guard hasPerformanceLevels else { return index + 1 }
        return index < performanceCores ? index + 1 : index - performanceCores + 1
    }
}

struct CoreReading: Identifiable, Equatable {
    let id: Int
    let kind: CoreKind
    let sequence: Int
    let load: Double

    var label: String { "\(kind.prefix)\(sequence)" }
}

// MARK: - Metrics

struct MemoryReading: Equatable {
    var total: UInt64 = 0
    var used: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0
    var swapUsed: UInt64 = 0

    var available: UInt64 { total > used ? total - used : 0 }
    var ratio: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(used) / Double(total)))
    }
}

struct DiskReading: Equatable {
    var volumeName: String = "Macintosh HD"
    var fileSystem: String = "APFS"
    var total: UInt64 = 0
    var used: UInt64 = 0
    var available: UInt64 = 0
    var readRate: Double = 0
    var writeRate: Double = 0

    var ratio: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(used) / Double(total)))
    }
}

struct NetworkReading: Equatable {
    var interfaceName: String = ""
    var downloadRate: Double = 0
    var uploadRate: Double = 0
    var receivedBytes: UInt64 = 0
    var sentBytes: UInt64 = 0
}

struct MetricsSnapshot {
    var hardware: HardwareInfo
    var updatedAt = Date()
    var cpuTotal: Double = 0
    var cores: [CoreReading] = []
    var cpuHistory: [Double] = []
    var memory = MemoryReading()
    var disk = DiskReading()
    var network = NetworkReading()
    var topApps: [AppProcessReading] = []

    var averageCPU: Double {
        guard !cpuHistory.isEmpty else { return cpuTotal }
        return cpuHistory.reduce(0, +) / Double(cpuHistory.count)
    }

    var peakCPU: Double { cpuHistory.max() ?? cpuTotal }
}

// MARK: - Formatting

enum DisplayFormat {
    private static func number(_ value: Double, decimals: Int) -> String {
        String(format: "%.\(decimals)f", value)
    }

    private static func trimmed(_ value: String) -> String {
        guard value.contains(".") else { return value }
        var result = value
        while result.last == "0" { result.removeLast() }
        if result.last == "." { result.removeLast() }
        return result
    }

    static func percent(_ ratio: Double) -> String {
        let value = Int((min(1, max(0, ratio)) * 100).rounded())
        return "\(value)%"
    }

    static func percentValue(_ ratio: Double) -> Int {
        Int((min(1, max(0, ratio)) * 100).rounded())
    }

    static func sharePercent(_ ratio: Double) -> String {
        String(format: "%.1f%%", min(1, max(0, ratio)) * 100)
    }

    /// Binary units, used for memory (macOS reports an 18 GB machine as 18.0 GB).
    private static func memoryParts(_ bytes: UInt64) -> (value: Double, unit: String, isBytes: Bool) {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return (value, units[index], index <= 1)
    }

    /// Fixed precision for the memory composition rows, e.g. "4.62 GB".
    static func memoryDetailed(_ bytes: UInt64, decimals: Int = 2) -> String {
        let parts = memoryParts(bytes)
        if parts.isBytes { return "\(number(parts.value, decimals: 0)) \(parts.unit)" }
        return "\(number(parts.value, decimals: decimals)) \(parts.unit)"
    }

    /// Compact precision for headline figures, e.g. "14.9 GB" or "18 GB".
    static func memoryCompact(_ bytes: UInt64, decimals: Int = 1) -> String {
        let parts = memoryParts(bytes)
        if parts.isBytes { return "\(number(parts.value, decimals: 0)) \(parts.unit)" }
        return "\(trimmed(number(parts.value, decimals: decimals))) \(parts.unit)"
    }

    /// Decimal units for storage, matching Finder and drive vendors.
    static func diskParts(_ bytes: UInt64) -> (value: String, unit: String) {
        let decimal = Double(bytes)
        if decimal >= 1_000_000_000_000 {
            return (number(decimal / 1_000_000_000_000, decimals: 2), "TB")
        }
        let gigabytes = decimal / 1_000_000_000
        if gigabytes >= 100 {
            return (number(gigabytes, decimals: 0), "GB")
        }
        return (number(gigabytes, decimals: 1), "GB")
    }

    static func diskCompact(_ bytes: UInt64) -> String {
        let parts = diskParts(bytes)
        return "\(parts.value) \(parts.unit)"
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond > 0 else { return "0 KB/s" }
        let kb = bytesPerSecond / 1_000
        if kb < 1_000 { return "\(Int(kb.rounded())) KB/s" }
        let mb = kb / 1_000
        if mb < 10 { return "\(trimmed(number(mb, decimals: 1))) MB/s" }
        if mb < 1_000 { return "\(Int(mb.rounded())) MB/s" }
        let gb = mb / 1_000
        return "\(number(gb, decimals: 2)) GB/s"
    }
}
