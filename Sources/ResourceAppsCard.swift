import SwiftUI
import AppKit

/// Compact Top-3 list of the applications using the most resources, with save-aware quit actions.
struct ResourceAppsCard: View {
    let apps: [AppProcessReading]
    @Binding var ranking: ProcessRanking
    @ObservedObject var quitter: AppQuitController
    @State private var quitHovered = false

    private var ranked: [AppProcessReading] {
        Array(ranking.sorted(apps).prefix(3))
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .frame(height: 22)

                Spacer(minLength: 3)

                if ranked.isEmpty {
                    HStack(spacing: 7) {
                        Image(systemName: "hourglass")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.lilac.opacity(0.82))
                        Text("正在读取应用占用…")
                            .font(.rounded(11.2, .medium))
                            .foregroundStyle(Palette.ink.opacity(0.74))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(ranked.enumerated()), id: \.element.id) { index, app in
                            AppUsageRow(
                                app: app,
                                isPending: quitter.isPending(app),
                                isLocked: quitter.isCoolingDown,
                                onQuit: { quitter.requestQuit([app]) }
                            )
                            .frame(height: 24)
                            .overlay(alignment: .bottom) {
                                if index < ranked.count - 1 {
                                    Rectangle()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color.white.opacity(0.105), Color.white.opacity(0.02)],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(height: 0.65)
                                        .padding(.leading, 30)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 11)
            .padding(.bottom, 9)
        }
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4.5) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.peach.opacity(0.95))
                    .shadow(color: Palette.peach.opacity(0.35), radius: 3)
                Text("高耗应用")
                    .font(.rounded(14.5, .semibold))
                    .foregroundStyle(Palette.ink.opacity(0.96))
            }

            Spacer(minLength: 4)

            RankingPicker(ranking: $ranking)

            Spacer(minLength: 4)

            quitButton
        }
    }

    private var buttonAccent: Color {
        guard let feedback = quitter.feedback else { return Color(hex: 0xFFBAD2) }
        switch feedback.style {
        case .success: return Palette.mint
        case .warning: return Palette.peach
        case .failure: return Palette.rose
        case .pending: return Palette.lilac
        }
    }

    private var buttonSymbol: String {
        guard let feedback = quitter.feedback else { return "power" }
        switch feedback.style {
        case .success: return "checkmark"
        case .warning: return "exclamationmark"
        case .failure: return "xmark"
        case .pending: return "hourglass"
        }
    }

    private var buttonTitle: String {
        quitter.feedback?.title ?? "一键关闭"
    }

    private var buttonHelp: String {
        if let feedback = quitter.feedback { return feedback.detail }
        guard !ranked.isEmpty else { return "暂无可关闭的应用" }
        return "正常退出当前榜单前 3 个应用：\(ranked.map(\.name).joined(separator: "、"))。不会强制结束进程。"
    }

    private var quitButton: some View {
        Button {
            quitter.requestQuit(ranked)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: buttonSymbol)
                    .font(.system(size: 8.6, weight: .bold))
                Text(buttonTitle)
                    .font(.rounded(10.2, .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(buttonAccent.opacity(quitter.isCoolingDown ? 0.96 : 0.98))
            .padding(.horizontal, 8.5)
            .frame(height: 22)
            .background {
                Capsule(style: .continuous)
                    .fill(buttonAccent.opacity(quitter.feedback != nil ? 0.20 : (quitHovered ? 0.23 : 0.145)))
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(buttonAccent.opacity(quitter.feedback != nil ? 0.58 : (quitHovered ? 0.64 : 0.42)), lineWidth: 0.7)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(ranked.isEmpty || quitter.isCoolingDown)
        .onHover { quitHovered = $0 && !ranked.isEmpty && !quitter.isCoolingDown }
        .help(buttonHelp)
        .accessibilityLabel(buttonHelp)
        .animation(.easeOut(duration: 0.16), value: quitter.isCoolingDown)
    }
}

private struct RankingPicker: View {
    @Binding var ranking: ProcessRanking

    var body: some View {
        HStack(spacing: 1) {
            ForEach(ProcessRanking.allCases) { mode in
                let selected = mode == ranking
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { ranking = mode }
                } label: {
                    Text(mode.title)
                        .font(.rounded(9.2, selected ? .semibold : .medium))
                        .foregroundStyle(Palette.ink.opacity(selected ? 0.98 : 0.60))
                        .padding(.horizontal, 5.5)
                        .frame(height: 18)
                        .background {
                            if selected {
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.175))
                                    .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.19), lineWidth: 0.55))
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("按\(mode.title)排序")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(mode == .combined ? "综合 = CPU% + 内存 GB × 8" : "按\(mode.title)占用从高到低排序")
            }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
        .background(Capsule(style: .continuous).fill(Color(hex: 0x0B087F).opacity(0.26)))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 0.65))
    }
}

private struct AppUsageRow: View {
    let app: AppProcessReading
    let isPending: Bool
    let isLocked: Bool
    let onQuit: () -> Void
    @State private var hovered = false

    private var disabled: Bool { isPending || isLocked }

    var body: some View {
        HStack(spacing: 0) {
            appIcon
                .frame(width: 23, height: 23)

            Text(app.name)
                .font(.rounded(11.4, .medium))
                .foregroundStyle(Palette.ink.opacity(isPending ? 0.62 : 0.96))
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, 7)

            Spacer(minLength: 4)

            metric(label: "CPU", color: Palette.aqua, value: Self.cpuText(app.cpuPercent))
                .frame(width: 61, alignment: .trailing)

            metric(label: "内存", color: Color(hex: 0xFFB3E1), value: DisplayFormat.memoryCompact(app.memoryBytes, decimals: 2))
                .frame(width: 73, alignment: .trailing)
                .padding(.leading, 3)

            Button(action: onQuit) {
                ZStack {
                    Circle()
                        .fill(disabled ? Color.white.opacity(0.035) : Color.white.opacity(hovered ? 0.17 : 0.085))
                    Circle()
                        .strokeBorder(
                            disabled ? Color.white.opacity(0.09) : Color.white.opacity(hovered ? 0.36 : 0.16),
                            lineWidth: 0.65
                        )
                    Image(systemName: isPending ? "hourglass" : "power")
                        .font(.system(size: 8.2, weight: .bold))
                        .foregroundStyle(
                            disabled ? Palette.ink.opacity(0.40) : (hovered ? Palette.rose : Palette.ink.opacity(0.82))
                        )
                }
                .frame(width: 21, height: 21)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(disabled)
            .onHover { inside in hovered = inside && !disabled }
            .padding(.leading, 7)
            .help(isPending ? "正在等待 \(app.name) 退出…" : "正常退出 \(app.name)")
            .accessibilityLabel(isPending ? "\(app.name) 正在退出" : "关闭 \(app.name)")
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var appIcon: some View {
        if let icon = app.icon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .aspectRatio(contentMode: .fit)
                .opacity(isPending ? 0.58 : 1)
                .shadow(color: Color(hex: 0x090666).opacity(0.24), radius: 2.5, x: 0, y: 1.5)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 6.2, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.sky.opacity(0.74), Palette.lilac.opacity(0.86)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(String(app.name.prefix(1)).uppercased())
                    .font(.rounded(11, .bold))
                    .foregroundStyle(Palette.ink)
            }
        }
    }

    private func metric(label: String, color: Color, value: String) -> some View {
        HStack(spacing: 2.5) {
            Text(label)
                .font(.rounded(8.4, .semibold))
                .foregroundStyle(color.opacity(0.96))
            Spacer(minLength: 0)
            Text(value)
                .font(.rounded(10.8, .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink.opacity(isPending ? 0.68 : 0.97))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .lineLimit(1)
    }

    private static func cpuText(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "0%" }
        if value >= 10 { return String(format: "%.0f%%", value) }
        if value < 0.05 { return "0%" }
        return String(format: "%.1f%%", value)
    }
}
