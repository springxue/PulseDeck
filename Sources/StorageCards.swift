import SwiftUI

struct MemoryCompositionCard: View {
    let memory: MemoryReading

    private var rows: [MemoryComponent] {
        [
            MemoryComponent(
                label: "应用内存",
                icon: "square.stack.3d.up.fill",
                bytes: memory.app,
                total: memory.total,
                accent: Palette.sky,
                textAccent: Color(hex: 0xAEEFFF)
            ),
            MemoryComponent(
                label: "联动内存",
                icon: "lock.fill",
                bytes: memory.wired,
                total: memory.total,
                accent: Palette.lilac,
                textAccent: Color(hex: 0xE0DAFF)
            ),
            MemoryComponent(
                label: "压缩内存",
                icon: "arrow.down.right.and.arrow.up.left",
                bytes: memory.compressed,
                total: memory.total,
                accent: Palette.orchid,
                textAccent: Color(hex: 0xFFC2E8)
            )
        ]
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("内存构成")
                        .font(.rounded(14.5, .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.95))

                    Spacer(minLength: 4)

                    HStack(spacing: 4.5) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 8.4, weight: .semibold))
                            .foregroundStyle(Palette.ink.opacity(0.65))
                        Text(swapLabel)
                            .font(.rounded(10.3, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink.opacity(0.80))
                            .lineLimit(1)
                    }
                }
                .frame(height: 19)

                Spacer(minLength: 4)

                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        MemoryComponentRow(component: row)
                            .frame(height: 33)
                            .overlay(alignment: .bottom) {
                                if index < rows.count - 1 {
                                    Rectangle()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color.white.opacity(0.095), Color.white.opacity(0.025)],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(height: 0.7)
                                        .padding(.leading, 32)
                                }
                            }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 9)
        }
        .accessibilityElement(children: .combine)
    }

    private var swapLabel: String {
        if memory.swapUsed > 0 {
            return "交换 \(DisplayFormat.memoryCompact(memory.swapUsed))"
        }
        return "缓存 \(DisplayFormat.memoryCompact(memory.cached))"
    }
}

private struct MemoryComponent: Identifiable {
    let label: String
    let icon: String
    let bytes: UInt64
    let total: UInt64
    let accent: Color
    let textAccent: Color
    var id: String { label }
    var share: Double { total > 0 ? min(1, max(0, Double(bytes) / Double(total))) : 0 }
}

private struct MemoryComponentRow: View {
    let component: MemoryComponent

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [component.accent.opacity(0.26), component.accent.opacity(0.095)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .strokeBorder(component.accent.opacity(0.24), lineWidth: 0.65)
                Image(systemName: component.icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(component.accent.opacity(0.96))
            }
            .frame(width: 24, height: 24)

            Text(component.label)
                .font(.rounded(11.5, .medium))
                .foregroundStyle(Palette.ink.opacity(0.92))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 8)
                .frame(width: 63, alignment: .leading)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.105))
                        .frame(height: 4.5)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [component.accent.opacity(0.55), component.accent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(3, proxy.size.width * CGFloat(component.share)), height: 4.5)
                        .shadow(color: component.accent.opacity(0.42), radius: 2.5)
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.trailing, 10)

            HStack(spacing: 3) {
                Text(DisplayFormat.memoryDetailed(component.bytes))
                    .font(.rounded(11.1, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink.opacity(0.98))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .frame(width: 53, alignment: .trailing)
                Text(DisplayFormat.sharePercent(component.share))
                    .font(.rounded(9.9, .medium))
                    .monospacedDigit()
                    .foregroundStyle(component.textAccent.opacity(0.98))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .frame(width: 35, alignment: .trailing)
            }
        }
    }
}

// MARK: - Storage card

struct DiskCard: View {
    let disk: DiskReading

    var body: some View {
        GlassCard {
            HStack(spacing: 0) {
                DiskCapacityRing(ratio: disk.ratio)
                    .frame(width: 94, height: 94)
                    .padding(.trailing, 16)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "internaldrive.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Palette.sky.opacity(0.90))
                        Text(disk.volumeName)
                            .font(.rounded(15, .semibold))
                            .foregroundStyle(Palette.ink.opacity(0.95))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 4)
                        Text(disk.fileSystem)
                            .font(.rounded(9.2, .semibold))
                            .tracking(0.45)
                            .foregroundStyle(Palette.ink.opacity(0.82))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.8)
                            .background(Capsule(style: .continuous).fill(Color(hex: 0x100C91).opacity(0.24)))
                            .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.6))
                            .fixedSize()
                    }
                    .frame(height: 20)

                    Spacer(minLength: 4)

                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        let amount = DisplayFormat.diskParts(disk.used)
                        Text(amount.value)
                            .font(.rounded(32, .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink)
                        Text(" \(amount.unit)")
                            .font(.rounded(14.5, .medium))
                            .foregroundStyle(Palette.secondary.opacity(0.76))
                            .padding(.leading, 1)
                        Spacer(minLength: 5)
                        Text("可用 \(DisplayFormat.diskCompact(disk.available))")
                            .font(.rounded(10.3, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink.opacity(0.82))
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .shadow(color: Color(hex: 0x07055E).opacity(0.24), radius: 4, x: 0, y: 2)
                    .frame(height: 37)

                    Spacer(minLength: 5)

                    HStack(spacing: 12) {
                        DiskSpeedView(
                            symbol: "arrow.down",
                            label: "读取",
                            value: DisplayFormat.rate(disk.readRate),
                            accent: Palette.aqua
                        )
                        DiskSpeedView(
                            symbol: "arrow.up",
                            label: "写入",
                            value: DisplayFormat.rate(disk.writeRate),
                            accent: Palette.orchid
                        )
                    }
                    .frame(height: 29)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 11)
            .padding(.bottom, 11)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("存储空间 \(disk.volumeName)")
        .accessibilityValue("已使用 \(DisplayFormat.percent(disk.ratio))，\(DisplayFormat.diskCompact(disk.used))，共 \(DisplayFormat.diskCompact(disk.total))，可用 \(DisplayFormat.diskCompact(disk.available))，读取 \(DisplayFormat.rate(disk.readRate))，写入 \(DisplayFormat.rate(disk.writeRate))")
    }
}

private struct DiskCapacityRing: View {
    let ratio: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: 0x5159FF).opacity(0.13), Color(hex: 0x1410A8).opacity(0.0)],
                        center: .center,
                        startRadius: 14,
                        endRadius: 48
                    )
                )
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 8)
            Circle()
                .trim(from: 0, to: max(0.0001, min(1, ratio)))
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Palette.aqua,
                            Palette.sky,
                            Palette.electric,
                            Palette.lilac,
                            Palette.orchid,
                            Palette.aqua
                        ]),
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .shadow(color: Palette.sky.opacity(0.38), radius: 5)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.65), value: ratio)

            VStack(spacing: 0) {
                Text(DisplayFormat.percent(ratio))
                    .font(.rounded(23, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .shadow(color: Color(hex: 0x07055E).opacity(0.28), radius: 4, x: 0, y: 2)
                Text("已使用")
                    .font(.rounded(9.2, .medium))
                    .tracking(0.4)
                    .foregroundStyle(Palette.ink.opacity(0.76))
                    .padding(.top, 0.5)
            }
        }
    }
}

private struct DiskSpeedView: View {
    let symbol: String
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        HStack(spacing: 6.5) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.15))
                Circle()
                    .strokeBorder(accent.opacity(0.27), lineWidth: 0.65)
                Image(systemName: symbol)
                    .font(.system(size: 8.6, weight: .bold))
                    .foregroundStyle(accent.opacity(0.97))
            }
            .frame(width: 21, height: 21)

            VStack(alignment: .leading, spacing: 0.5) {
                Text(label)
                    .font(.rounded(9.2, .medium))
                    .foregroundStyle(Palette.ink.opacity(0.78))
                Text(value)
                    .font(.rounded(12, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink.opacity(0.98))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
