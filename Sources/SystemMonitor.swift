import Foundation
import Combine
import AppKit

/// Polls the system on a utility queue and publishes immutable snapshots on the main thread.
final class SystemMonitor: ObservableObject {
    @Published private(set) var snapshot: MetricsSnapshot
    @Published private(set) var isPaused = false

    let hardware: HardwareInfo
    var onSample: ((MetricsSnapshot) -> Void)?
    private(set) var interval: TimeInterval
    private let historyCapacity = 30
    private let sampler: MetricsSampler
    private let queue = DispatchQueue(label: "com.pulsedeck.metrics", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var iconCache: [String: NSImage] = [:]

    init(interval: TimeInterval = 1.0) {
        self.interval = interval
        let hardware = HardwareInfo.current()
        self.hardware = hardware
        self.sampler = MetricsSampler(hardware: hardware)
        var initial = MetricsSnapshot(hardware: hardware)
        initial.cores = (0..<hardware.coreCount).map { index in
            CoreReading(
                id: index,
                kind: hardware.kind(for: index),
                sequence: hardware.sequence(for: index),
                load: 0
            )
        }
        self.snapshot = initial
    }

    func start(interval: TimeInterval? = nil) {
        if let interval { self.interval = interval }
        let chosen = self.interval
        isPaused = false
        queue.async { [weak self] in
            guard let self else { return }
            self.timer?.cancel()
            self.sampler.reset()
            _ = self.sampler.sample() // Establish CPU tick and I/O counter baselines.
            let source = DispatchSource.makeTimerSource(queue: self.queue)
            source.schedule(deadline: .now() + 0.32, repeating: chosen, leeway: .milliseconds(40))
            source.setEventHandler { [weak self] in self?.capture() }
            self.timer = source
            source.resume()
        }
    }

    func pause() {
        isPaused = true
        queue.async { [weak self] in
            self?.timer?.cancel()
            self?.timer = nil
        }
    }

    func resume() {
        start(interval: interval)
    }

    private func capture() {
        let raw = sampler.sample()
        DispatchQueue.main.async { [weak self] in
            self?.apply(raw)
        }
    }

    private func apply(_ raw: RawMetrics) {
        var next = snapshot
        next.updatedAt = raw.timestamp
        next.memory = raw.memory
        next.disk = raw.disk
        next.network = raw.network
        next.topApps = raw.apps.map { reading in
            var app = reading
            app.icon = icon(for: reading.bundlePath)
            return app
        }
        next.cpuTotal = raw.cpuTotal
        next.cores = raw.perCore.enumerated().map { index, usage in
            CoreReading(
                id: index,
                kind: hardware.kind(for: index),
                sequence: hardware.sequence(for: index),
                load: usage
            )
        }
        next.cpuHistory.append(raw.cpuTotal)
        if next.cpuHistory.count > historyCapacity {
            next.cpuHistory.removeFirst(next.cpuHistory.count - historyCapacity)
        }
        snapshot = next
        onSample?(next)
    }

    private func icon(for bundlePath: String) -> NSImage {
        if let cached = iconCache[bundlePath] { return cached }
        let image = NSWorkspace.shared.icon(forFile: bundlePath)
        image.size = NSSize(width: 32, height: 32)
        iconCache[bundlePath] = image
        return image
    }
}
