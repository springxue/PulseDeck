import AppKit
import SwiftUI

final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let arguments: [String]
    private let settings: AppSettings
    private let monitor: SystemMonitor
    private let quitter = AppQuitController()
    private var panel: WidgetPanel!
    private var statusItem: NSStatusItem!
    private var showMenuItem: NSMenuItem!
    private var pinMenuItem: NSMenuItem!
    private var pauseMenuItem: NSMenuItem!
    private var intervalMenuItems: [NSMenuItem] = []

    private enum DefaultsKey {
        static let originX = "pulsedeck.origin.x"
        static let originY = "pulsedeck.origin.y"
    }

    init(arguments: [String]) {
        self.arguments = arguments
        let settings = AppSettings()
        self.settings = settings
        self.monitor = SystemMonitor(interval: settings.interval)
        super.init()
    }

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        setupStatusItem()
        setupPanel()
        monitor.onSample = { [weak self] snapshot in
            self?.updateStatusItem(with: snapshot)
        }
        if arguments.contains("--reset-position") {
            UserDefaults.standard.removeObject(forKey: DefaultsKey.originX)
            UserDefaults.standard.removeObject(forKey: DefaultsKey.originY)
        }
        monitor.start(interval: settings.interval)
        panel.orderFrontRegardless()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.pause()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        guard let panel else { return }
        let screens = NSScreen.screens
        let visible = panel.frame.intersection(screens.first?.visibleFrame ?? .zero)
        let onAnyScreen = screens.contains { screen in
            let overlap = panel.frame.intersection(screen.visibleFrame)
            return !overlap.isNull && overlap.width > 120 && overlap.height > 160
        }
        if !onAnyScreen || visible.isNull {
            moveToDefaultPosition(on: screenUnderMouse() ?? NSScreen.main ?? screens.first)
        }
    }

    // MARK: Widget panel

    private func setupPanel() {
        let size = NSSize(
            width: WidgetLayout.width,
            height: WidgetLayout.height(coreCount: monitor.hardware.coreCount)
        )
        let rect = NSRect(origin: .zero, size: size)
        let panel = WidgetPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.animationBehavior = .utilityWindow
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.level = settings.isPinned ? .floating : .normal
        panel.delegate = self

        let root = WidgetView(
            monitor: monitor,
            settings: settings,
            quitter: quitter,
            onTogglePause: { [weak self] in self?.togglePause() },
            onTogglePin: { [weak self] in self?.togglePin() },
            onHide: { [weak self] in self?.hideWidget() },
            onQuit: { [weak self] in self?.quit() }
        )
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        let container = FrostedContainerView(frame: rect, hostingView: hosting)
        panel.contentView = container
        self.panel = panel
        placePanel(forceDefault: arguments.contains("--reset-position"))
    }

    private func placePanel(forceDefault: Bool) {
        let defaults = UserDefaults.standard
        let savedX = defaults.object(forKey: DefaultsKey.originX) as? Double
        let savedY = defaults.object(forKey: DefaultsKey.originY) as? Double
        let requestedBuiltin = argumentValue(for: "--screen") == "builtin"

        if !forceDefault, !requestedBuiltin, let savedX, let savedY {
            let size = panel.frame.size
            let restored = NSRect(x: savedX, y: savedY, width: size.width, height: size.height)
            if let screen = bestScreen(for: restored) {
                let visible = screen.visibleFrame
                let clampedX = min(max(restored.origin.x, visible.minX), max(visible.minX, visible.maxX - size.width))
                let clampedY = min(max(restored.origin.y, visible.minY), max(visible.minY, visible.maxY - size.height))
                panel.setFrameOrigin(NSPoint(x: clampedX, y: clampedY))
                return
            }
        }
        let target: NSScreen?
        if requestedBuiltin {
            target = NSScreen.screens.first
        } else {
            target = screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first
        }
        moveToDefaultPosition(on: target)
    }

    private func moveToDefaultPosition(on screen: NSScreen?) {
        guard let screen else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let origin = NSPoint(
            x: visible.maxX - size.width - 22,
            y: visible.maxY - size.height - 12
        )
        panel.setFrameOrigin(origin)
        saveOrigin()
    }

    private func screenUnderMouse() -> NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }

    private func bestScreen(for frame: NSRect) -> NSScreen? {
        var best: (screen: NSScreen, area: CGFloat)?
        for screen in NSScreen.screens {
            let overlap = frame.intersection(screen.visibleFrame)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > (best?.area ?? 0) { best = (screen, area) }
        }
        guard let best, best.area >= 120 * 160 else { return nil }
        return best.screen
    }

    private func saveOrigin() {
        guard let panel else { return }
        UserDefaults.standard.set(Double(panel.frame.origin.x), forKey: DefaultsKey.originX)
        UserDefaults.standard.set(Double(panel.frame.origin.y), forKey: DefaultsKey.originY)
    }

    func windowDidMove(_ notification: Notification) {
        saveOrigin()
    }

    private func argumentValue(for flag: String) -> String? {
        if let index = arguments.firstIndex(of: flag), index + 1 < arguments.count {
            return arguments[index + 1]
        }
        if let prefixed = arguments.first(where: { $0.hasPrefix(flag + "=") }) {
            return String(prefixed.dropFirst(flag.count + 1))
        }
        return nil
    }

    // MARK: Menu bar

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "PulseDeck")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.imageScaling = .scaleProportionallyDown
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
            button.title = "PulseDeck"
            button.toolTip = "PulseDeck · 桌面性能仪"
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        showMenuItem = menuItem("隐藏桌面小组件", action: #selector(toggleVisibility), key: "")
        menu.addItem(showMenuItem)
        menu.addItem(.separator())

        pinMenuItem = menuItem("始终置顶", action: #selector(togglePin), key: "")
        menu.addItem(pinMenuItem)

        pauseMenuItem = menuItem("暂停更新", action: #selector(togglePause), key: "")
        menu.addItem(pauseMenuItem)

        let intervalRoot = NSMenuItem(title: "更新频率", action: nil, keyEquivalent: "")
        let intervalMenu = NSMenu(title: "更新频率")
        intervalMenu.autoenablesItems = false
        for seconds in [1.0, 2.0, 5.0] {
            let entry = menuItem("每 \(Int(seconds)) 秒", action: #selector(changeInterval(_:)), key: "")
            entry.representedObject = NSNumber(value: seconds)
            intervalMenu.addItem(entry)
            intervalMenuItems.append(entry)
        }
        intervalRoot.submenu = intervalMenu
        menu.addItem(intervalRoot)

        menu.addItem(menuItem("重置位置", action: #selector(resetPosition), key: ""))
        menu.addItem(.separator())
        menu.addItem(menuItem("退出 PulseDeck", action: #selector(quit), key: "q"))

        item.menu = menu
        self.statusItem = item
        refreshMenuState()
    }

    private func menuItem(_ title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = true
        return item
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshMenuState()
    }

    private func refreshMenuState() {
        showMenuItem?.title = panel?.isVisible == true ? "隐藏桌面小组件" : "显示桌面小组件"
        pinMenuItem?.state = settings.isPinned ? .on : .off
        pauseMenuItem?.state = settings.isPaused ? .on : .off
        for item in intervalMenuItems {
            let value = (item.representedObject as? NSNumber)?.doubleValue ?? 0
            item.state = abs(value - settings.interval) < 0.01 ? .on : .off
        }
    }

    private func updateStatusItem(with snapshot: MetricsSnapshot) {
        guard !settings.isPaused, let button = statusItem?.button else { return }
        let cpu = DisplayFormat.percentValue(snapshot.cpuTotal)
        let memory = DisplayFormat.percentValue(snapshot.memory.ratio)
        button.title = " \(cpu)% · \(memory)%"
        button.toolTip = "PulseDeck — CPU \(cpu)% · 内存 \(memory)%"
    }

    private func hideWidget() {
        panel.orderOut(nil)
        refreshMenuState()
    }

    @objc private func toggleVisibility() {
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
        refreshMenuState()
    }

    @objc private func togglePin() {
        settings.isPinned.toggle()
        panel.level = settings.isPinned ? .floating : .normal
        refreshMenuState()
    }

    @objc private func togglePause() {
        settings.isPaused.toggle()
        if settings.isPaused {
            monitor.pause()
            statusItem?.button?.title = " 已暂停"
            statusItem?.button?.toolTip = "PulseDeck · 更新已暂停"
        } else {
            monitor.resume()
        }
        refreshMenuState()
    }

    @objc private func changeInterval(_ sender: NSMenuItem) {
        guard let seconds = (sender.representedObject as? NSNumber)?.doubleValue else { return }
        settings.interval = seconds
        monitor.start(interval: seconds)
        if settings.isPaused {
            settings.isPaused = false
            refreshMenuState()
        }
    }

    @objc private func resetPosition() {
        moveToDefaultPosition(on: screenUnderMouse() ?? NSScreen.main ?? NSScreen.screens.first)
        if !panel.isVisible { panel.orderFrontRegardless() }
        refreshMenuState()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
