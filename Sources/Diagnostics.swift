import Foundation
import Darwin

enum CommandLineTool {
    static let version = "1.3.0"

    static func printHelp() {
        print("""
        PulseDeck \(version) — 真实毛玻璃风格的 macOS 桌面性能仪

        用法:
          PulseDeck                       启动桌面小组件
          PulseDeck --screen builtin      首次显示在内置屏幕（也可用 --screen=builtin）
          PulseDeck --reset-position      忽略上次位置并重置到当前屏幕右上角
          PulseDeck --telemetry [选项]    在终端采样 CPU、内存、磁盘、网速与应用（不打开窗口）

        采样选项:
          --count N       采样次数，默认 3
          --interval S    采样间隔秒数，默认 1.0
          --json          输出 JSON，便于脚本处理

        其他:
          --help, -h      显示本帮助
          --version       显示版本

        界面操作:
          拖动卡片移动；鼠标悬停右上角显示 暂停 / 置顶 / 隐藏 按钮；
          右键卡片可快速操作；菜单栏波形图标提供完整菜单。
          「高耗应用」卡片可按综合 / CPU / 内存排序；一键关闭会向榜单前 3 个
          应用发送正常退出请求（首次使用需在系统弹窗中允许自动化），每行的
          电源按钮可单独退出该应用。只停止普通用户应用，不强制结束进程。
        """)
    }

    static func runTelemetry(arguments: [String]) -> Int32 {
        let count = max(1, min(120, integerValue(for: "--count", in: arguments) ?? 3))
        let interval = max(0.2, min(60, doubleValue(for: "--interval", in: arguments) ?? 1.0))
        let jsonOutput = arguments.contains("--json")

        let hardware = HardwareInfo.current()
        let sampler = MetricsSampler(hardware: hardware)
        sampler.reset()
        _ = sampler.sample() // Baselines for tick counters and cumulative disk bytes.

        if !jsonOutput {
            let clusters = hardware.hasPerformanceLevels
                ? "（\(hardware.performanceCores) 性能核 + \(hardware.efficiencyCores) 能效核）"
                : ""
            print("PulseDeck \(version) · 实时采样")
            print("硬件: \(hardware.chipName) · \(hardware.coreCount) 核\(clusters) · 内存 \(DisplayFormat.memoryCompact(hardware.memoryBytes))")
            print("间隔: \(interval)s · 次数: \(count)")
            print("")
        }

        var samples: [[String: Any]] = []
        for index in 1...count {
            Thread.sleep(forTimeInterval: interval)
            let raw = sampler.sample()
            if jsonOutput {
                let cores: [[String: Any]] = raw.perCore.enumerated().map { position, value in
                    let kind = hardware.kind(for: position)
                    let sequence = hardware.sequence(for: position)
                    return [
                        "label": "\(kind.prefix)\(sequence)",
                        "kind": kind.rawValue,
                        "load": value
                    ]
                }
                samples.append([
                    "index": index,
                    "cpuTotal": raw.cpuTotal,
                    "cores": cores,
                    "memory": [
                        "totalBytes": raw.memory.total,
                        "usedBytes": raw.memory.used,
                        "availableBytes": raw.memory.available,
                        "appBytes": raw.memory.app,
                        "wiredBytes": raw.memory.wired,
                        "compressedBytes": raw.memory.compressed,
                        "cachedBytes": raw.memory.cached,
                        "swapUsedBytes": raw.memory.swapUsed,
                        "ratio": raw.memory.ratio
                    ],
                    "disk": [
                        "volume": raw.disk.volumeName,
                        "fileSystem": raw.disk.fileSystem,
                        "totalBytes": raw.disk.total,
                        "usedBytes": raw.disk.used,
                        "availableBytes": raw.disk.available,
                        "ratio": raw.disk.ratio,
                        "readBytesPerSecond": raw.disk.readRate,
                        "writeBytesPerSecond": raw.disk.writeRate
                    ],
                    "network": [
                        "interface": raw.network.interfaceName,
                        "downloadBytesPerSecond": raw.network.downloadRate,
                        "uploadBytesPerSecond": raw.network.uploadRate,
                        "receivedBytes": raw.network.receivedBytes,
                        "sentBytes": raw.network.sentBytes
                    ],
                    "applications": ProcessRanking.combined.sorted(raw.apps).prefix(12).map { app in
                        [
                            "name": app.name,
                            "bundleIdentifier": app.bundleIdentifier ?? "",
                            "mainPID": Int(app.mainPID),
                            "rootPIDs": app.rootPIDs.map { Int($0) },
                            "processCount": app.processCount,
                            "cpuPercent": app.cpuPercent,
                            "memoryBytes": app.memoryBytes,
                            "loadScore": app.loadScore
                        ] as [String: Any]
                    }
                ])
            } else {
                let coreText = raw.perCore.enumerated().map { position, value in
                    "\(hardware.kind(for: position).prefix)\(hardware.sequence(for: position)) \(DisplayFormat.percent(value))"
                }.joined(separator: "  ")
                print("[\(index)] CPU \(DisplayFormat.percent(raw.cpuTotal))")
                print("    每核: \(coreText)")
                print("    内存: \(DisplayFormat.percent(raw.memory.ratio)) · 已用 \(DisplayFormat.memoryCompact(raw.memory.used)) / \(DisplayFormat.memoryCompact(raw.memory.total)) · 可用 \(DisplayFormat.memoryCompact(raw.memory.available))")
                print("    构成: 应用 \(DisplayFormat.memoryDetailed(raw.memory.app)) · 联动 \(DisplayFormat.memoryDetailed(raw.memory.wired)) · 压缩 \(DisplayFormat.memoryDetailed(raw.memory.compressed)) · 缓存 \(DisplayFormat.memoryDetailed(raw.memory.cached)) · 交换 \(DisplayFormat.memoryCompact(raw.memory.swapUsed))")
                print("    磁盘: \(raw.disk.volumeName) \(DisplayFormat.percent(raw.disk.ratio)) · 已用 \(DisplayFormat.diskCompact(raw.disk.used)) / \(DisplayFormat.diskCompact(raw.disk.total)) · 可用 \(DisplayFormat.diskCompact(raw.disk.available)) · 读 \(DisplayFormat.rate(raw.disk.readRate)) · 写 \(DisplayFormat.rate(raw.disk.writeRate))")
                let networkInterface = raw.network.interfaceName.isEmpty ? "未连接" : raw.network.interfaceName
                print("    网络: \(networkInterface) · 下行 \(DisplayFormat.rate(raw.network.downloadRate)) · 上行 \(DisplayFormat.rate(raw.network.uploadRate)) · 累计接收 \(raw.network.receivedBytes) 字节 · 累计发送 \(raw.network.sentBytes) 字节")
                let ranked = ProcessRanking.combined.sorted(raw.apps).prefix(5)
                print("    高耗应用（综合 = CPU% + 内存 GB × 8）:")
                for (rank, app) in ranked.enumerated() {
                    let cpu = app.cpuPercent >= 10 ? String(format: "%.0f%%", app.cpuPercent) : String(format: "%.1f%%", app.cpuPercent)
                    print("      \(rank + 1). \(app.name) · CPU \(cpu) · 内存 \(DisplayFormat.memoryCompact(app.memoryBytes, decimals: 2)) · \(app.processCount) 个进程 · PID \(app.mainPID)")
                }
                print("")
            }
        }

        if jsonOutput {
            let payload: [String: Any] = [
                "tool": "PulseDeck",
                "version": version,
                "timestamp": ISO8601DateFormatter().string(from: Date()),
                "hardware": [
                    "chip": hardware.chipName,
                    "coreCount": hardware.coreCount,
                    "performanceCores": hardware.performanceCores,
                    "efficiencyCores": hardware.efficiencyCores,
                    "memoryBytes": hardware.memoryBytes,
                    "pageSize": hardware.pageSize
                ],
                "samples": samples
            ]
            if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
               let text = String(data: data, encoding: .utf8) {
                print(text)
            } else {
                fputs("PulseDeck: 无法编码采样结果\n", stderr)
                return 1
            }
        }
        return 0
    }

    private static func integerValue(for flag: String, in arguments: [String]) -> Int? {
        value(for: flag, in: arguments).flatMap(Int.init)
    }

    private static func doubleValue(for flag: String, in arguments: [String]) -> Double? {
        value(for: flag, in: arguments).flatMap(Double.init)
    }

    private static func value(for flag: String, in arguments: [String]) -> String? {
        if let index = arguments.firstIndex(of: flag), index + 1 < arguments.count {
            return arguments[index + 1]
        }
        if let prefixed = arguments.first(where: { $0.hasPrefix(flag + "=") }) {
            return String(prefixed.dropFirst(flag.count + 1))
        }
        return nil
    }
}
