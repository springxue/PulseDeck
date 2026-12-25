import SwiftUI
import Combine

enum WidgetLayout {
    static let width: CGFloat = 372
    static let outerPadding: CGFloat = 9
    static let spacing: CGFloat = 8
    static let topRowHeight: CGFloat = 138
    static let networkCardHeight: CGFloat = 46
    static let memoryCardHeight: CGFloat = 143
    static let diskCardHeight: CGFloat = 136
    static let historyCardHeight: CGFloat = 143
    static let appsCardHeight: CGFloat = 118
    static let windowCornerRadius: CGFloat = 40

    static func coreRows(coreCount: Int) -> Int {
        max(1, (coreCount + 5) / 6)
    }

    static func coresCardHeight(coreCount: Int) -> CGFloat {
        max(106, 40 + 53 * CGFloat(coreRows(coreCount: coreCount)))
    }

    static func height(coreCount: Int) -> CGFloat {
        outerPadding * 2
            + topRowHeight
            + coresCardHeight(coreCount: coreCount)
            + networkCardHeight
            + memoryCardHeight
            + diskCardHeight
            + historyCardHeight
            + appsCardHeight
            + spacing * 6
    }
}

final class AppSettings: ObservableObject {
    @Published var isPinned: Bool {
        didSet { defaults.set(isPinned, forKey: Keys.pinned) }
    }
    @Published var isPaused = false
    @Published var interval: TimeInterval {
        didSet { defaults.set(interval, forKey: Keys.interval) }
    }
    @Published var appRanking: ProcessRanking {
        didSet { defaults.set(appRanking.rawValue, forKey: Keys.appRanking) }
    }

    private let defaults: UserDefaults
    private enum Keys {
        static let pinned = "pulsedeck.pinned"
        static let interval = "pulsedeck.interval"
        static let appRanking = "pulsedeck.appRanking"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Keys.pinned) == nil {
            isPinned = true
        } else {
            isPinned = defaults.bool(forKey: Keys.pinned)
        }
        let saved = defaults.double(forKey: Keys.interval)
        interval = [1.0, 2.0, 5.0].contains(saved) ? saved : 1.0
        if let raw = defaults.string(forKey: Keys.appRanking), let savedRanking = ProcessRanking(rawValue: raw) {
            appRanking = savedRanking
        } else {
            appRanking = .combined
        }
    }
}

struct WidgetView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var settings: AppSettings
    @ObservedObject var quitter: AppQuitController
    let onTogglePause: () -> Void
    let onTogglePin: () -> Void
    let onHide: () -> Void
    let onQuit: () -> Void

    @State private var hovering = false

    private var height: CGFloat {
        WidgetLayout.height(coreCount: monitor.snapshot.hardware.coreCount)
    }

    var body: some View {
        let snapshot = monitor.snapshot
        let coreHeight = WidgetLayout.coresCardHeight(coreCount: snapshot.hardware.coreCount)

        ZStack(alignment: .topTrailing) {
            FrostedAtmosphere()

            VStack(spacing: WidgetLayout.spacing) {
                HStack(spacing: WidgetLayout.spacing) {
                    CPUHeroCard(snapshot: snapshot)
                        .frame(height: WidgetLayout.topRowHeight)
                    MemoryHeroCard(memory: snapshot.memory)
                        .frame(height: WidgetLayout.topRowHeight)
                }

                NetworkSpeedCard(network: snapshot.network)
                    .frame(height: WidgetLayout.networkCardHeight)

                ResourceAppsCard(apps: snapshot.topApps, ranking: $settings.appRanking, quitter: quitter)
                    .frame(height: WidgetLayout.appsCardHeight)

                CoresCard(cores: snapshot.cores, hardware: snapshot.hardware)
                    .frame(height: coreHeight)

                MemoryCompositionCard(memory: snapshot.memory)
                    .frame(height: WidgetLayout.memoryCardHeight)

                DiskCard(disk: snapshot.disk)
                    .frame(height: WidgetLayout.diskCardHeight)

                CPUHistoryCard(snapshot: snapshot)
                    .frame(height: WidgetLayout.historyCardHeight)
            }
            .padding(WidgetLayout.outerPadding)

            if hovering || settings.isPaused {
                WidgetToolbar(
                    isPaused: settings.isPaused,
                    isPinned: settings.isPinned,
                    onTogglePause: onTogglePause,
                    onTogglePin: onTogglePin,
                    onHide: onHide
                )
                .padding(.top, WidgetLayout.outerPadding + 11)
                .padding(.trailing, WidgetLayout.outerPadding + 13)
                .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .topTrailing)))
            }
        }
        .frame(width: WidgetLayout.width, height: height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: WidgetLayout.windowCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: WidgetLayout.windowCornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.34), location: 0),
                            .init(color: Color(hex: 0xB7B9FF).opacity(0.13), location: 0.22),
                            .init(color: Color(hex: 0x9DA4FF).opacity(0.08), location: 0.72),
                            .init(color: Color(hex: 0xD1B7FF).opacity(0.22), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle(cornerRadius: WidgetLayout.windowCornerRadius, style: .continuous))
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.18)) {
                hovering = inside
            }
        }
        .animation(.easeOut(duration: 0.18), value: settings.isPaused)
        .contextMenu {
            Button(settings.isPaused ? "继续更新" : "暂停更新", action: onTogglePause)
            Button(settings.isPinned ? "取消置顶" : "始终置顶", action: onTogglePin)
            Divider()
            Button("隐藏小组件", action: onHide)
            Button("退出 PulseDeck", action: onQuit)
        }
    }
}

private struct WidgetToolbar: View {
    let isPaused: Bool
    let isPinned: Bool
    let onTogglePause: () -> Void
    let onTogglePin: () -> Void
    let onHide: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            if isPaused {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Palette.aqua)
                        .frame(width: 5, height: 5)
                        .shadow(color: Palette.aqua.opacity(0.7), radius: 2.5)
                    Text("已暂停")
                        .font(.rounded(9.8, .semibold))
                        .foregroundStyle(Palette.aqua.opacity(0.98))
                        .fixedSize()
                }
                .padding(.leading, 4)
                .padding(.trailing, 3)
            }
            WidgetToolbarButton(
                symbol: isPaused ? "play.fill" : "pause.fill",
                label: isPaused ? "继续更新" : "暂停更新",
                accent: isPaused ? Palette.aqua : nil,
                action: onTogglePause
            )
            WidgetToolbarButton(
                symbol: isPinned ? "pin.fill" : "pin.slash.fill",
                label: isPinned ? "取消置顶" : "始终置顶",
                accent: isPinned ? Palette.lilac : nil,
                action: onTogglePin
            )
            WidgetToolbarButton(
                symbol: "xmark",
                label: "隐藏小组件",
                accent: nil,
                action: onHide
            )
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 4.5)
        .background {
            Capsule(style: .continuous)
                .fill(Color(hex: 0x0B086C).opacity(0.95))
        }
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.7)
        }
        .shadow(color: Color(hex: 0x030242).opacity(0.32), radius: 7, x: 0, y: 3)
    }
}

private struct WidgetToolbarButton: View {
    let symbol: String
    let label: String
    let accent: Color?
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.6, weight: .semibold))
                .foregroundStyle((accent ?? Palette.ink).opacity(0.96))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.white.opacity(isHovered ? 0.16 : 0.001)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}
