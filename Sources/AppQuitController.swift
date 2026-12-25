import AppKit
import Combine
import Foundation

struct QuitFeedback: Equatable {
    enum Style: Equatable {
        case success
        case warning
        case failure
        case pending
    }

    let style: Style
    let title: String
    let detail: String
}

/// Sends polite macOS quit requests to user-facing apps. It never calls `forceTerminate`,
/// `kill`, or signals helper processes directly: each app decides how to save and exit.
final class AppQuitController: ObservableObject {
    typealias QuitSender = (_ pid: pid_t, _ expected: AppProcessReading) -> Bool
    typealias ProcessProbe = (_ pid: pid_t) -> Bool

    @Published private(set) var pendingRoots: Set<pid_t> = []
    @Published private(set) var feedback: QuitFeedback?

    private let quitSender: QuitSender
    private let processIsAlive: ProcessProbe
    private var pendingSince: [pid_t: Date] = [:]
    private var feedbackWorkItem: DispatchWorkItem?
    private let pendingLifetime: TimeInterval = 8.0
    private let feedbackLifetime: TimeInterval = 3.2

    var isCoolingDown: Bool { feedback != nil }

    init(quitSender: QuitSender? = nil, processIsAlive: ProcessProbe? = nil) {
        self.quitSender = quitSender ?? Self.sendGracefulQuit
        self.processIsAlive = processIsAlive ?? Self.isStillRunning
    }

    func isPending(_ app: AppProcessReading) -> Bool {
        app.rootPIDs.contains { pendingRoots.contains($0) }
    }

    /// Requests that each app quit normally and returns a summary suitable for inline feedback.
    @discardableResult
    func requestQuit(_ apps: [AppProcessReading]) -> QuitFeedback {
        pruneExpiredPending()

        var requested: [String] = []
        var alreadyPending: [String] = []
        var failed: [String] = []
        var partiallySent: [String] = []
        var newlyPending: [pid_t] = []
        let now = Date()

        for app in apps {
            if isPending(app) {
                alreadyPending.append(app.name)
                continue
            }
            var sentAny = false
            var failures = 0
            for pid in app.rootPIDs where pendingSince[pid] == nil {
                if quitSender(pid, app) {
                    pendingSince[pid] = now
                    newlyPending.append(pid)
                    sentAny = true
                } else {
                    failures += 1
                }
            }
            if sentAny && failures == 0 {
                requested.append(app.name)
            } else if sentAny {
                requested.append(app.name)
                partiallySent.append(app.name)
            } else if failures > 0 || !pendingSince.keys.contains(where: { app.rootPIDs.contains($0) }) {
                failed.append(app.name)
            } else {
                alreadyPending.append(app.name)
            }
        }

        pendingRoots = Set(pendingSince.keys)
        for pid in newlyPending { schedulePendingExpiry(for: pid) }

        let outcome: QuitFeedback
        if !requested.isEmpty {
            let names = requested.joined(separator: "、")
            if failed.isEmpty && partiallySent.isEmpty {
                outcome = QuitFeedback(
                    style: .success,
                    title: "已发送",
                    detail: "已请求正常退出：\(names)。若应用有未保存的内容，可能会先询问你。"
                )
            } else {
                let extra = (failed + partiallySent).joined(separator: "、")
                outcome = QuitFeedback(
                    style: .warning,
                    title: "部分发送",
                    detail: "已请求退出：\(names)。未能向 \(extra) 发送请求，它可能刚刚已经退出，或不允许正常退出。"
                )
            }
        } else if !failed.isEmpty {
            outcome = QuitFeedback(
                style: .failure,
                title: "退出失败",
                detail: "无法向 \(failed.joined(separator: "、")) 发送退出请求。它可能已经退出，或不允许正常退出。"
            )
        } else {
            let names = alreadyPending.isEmpty ? apps.map(\.name).joined(separator: "、") : alreadyPending.joined(separator: "、")
            outcome = QuitFeedback(
                style: .pending,
                title: "退出中",
                detail: "正在等待 \(names) 响应退出请求。若出现保存提示，请在应用中处理。"
            )
        }

        publish(outcome)
        return outcome
    }

    private func publish(_ outcome: QuitFeedback) {
        feedbackWorkItem?.cancel()
        feedback = outcome
        let item = DispatchWorkItem { [weak self] in
            self?.feedback = nil
        }
        feedbackWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + feedbackLifetime, execute: item)
    }

    private func pruneExpiredPending() {
        let now = Date()
        pendingSince = pendingSince.filter { pid, start in
            guard now.timeIntervalSince(start) < pendingLifetime else { return false }
            return processIsAlive(pid)
        }
        pendingRoots = Set(pendingSince.keys)
    }

    private func schedulePendingExpiry(for pid: pid_t) {
        DispatchQueue.main.asyncAfter(deadline: .now() + pendingLifetime) { [weak self] in
            guard let self, self.pendingSince[pid] != nil else { return }
            self.pendingSince.removeValue(forKey: pid)
            self.pendingRoots = Set(self.pendingSince.keys)
        }
    }

    /// Verifies the live process still is the expected regular, non-system app immediately before
    /// asking it to quit. This guards against stale rows and PID reuse.
    private static func sendGracefulQuit(to pid: pid_t, expected: AppProcessReading) -> Bool {
        guard pid > 0, expected.bundleIdentifier != "com.pulsedeck.mac" else { return false }
        let protectedPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/"]
        guard !protectedPrefixes.contains(where: { expected.bundlePath.hasPrefix($0) }) else { return false }
        guard let running = NSRunningApplication(processIdentifier: pid), !running.isTerminated else { return false }
        guard running.activationPolicy == .regular else { return false }
        if let expectedID = expected.bundleIdentifier, let actualID = running.bundleIdentifier, actualID != expectedID {
            return false
        }
        guard let bundleURL = running.bundleURL else { return false }
        let actualPath = bundleURL.resolvingSymlinksInPath().standardizedFileURL.path
        let expectedPath = URL(fileURLWithPath: expected.bundlePath).resolvingSymlinksInPath().standardizedFileURL.path
        guard actualPath == expectedPath else { return false }
        // `terminate()` is the programmatic equivalent of choosing Quit: graceful and save-aware.
        return running.terminate()
    }

    private static func isStillRunning(_ pid: pid_t) -> Bool {
        guard let running = NSRunningApplication(processIdentifier: pid) else { return false }
        return !running.isTerminated
    }
}
