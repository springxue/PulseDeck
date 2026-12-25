import SwiftUI

struct CPUHeroCard: View {
    let snapshot: MetricsSnapshot

    private var state: (label: String, color: Color) {
        let value = snapshot.cpuTotal
        if value < 0.25 { return ("轻载", Palette.aqua) }
        if value < 0.55 { return ("平稳", Palette.mint) }
        if value < 0.80 { return ("忙碌", Palette.peach) }
        return ("高载", Palette.rose)
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(Palette.aqua.opacity(0.115))
                        Circle()
                            .strokeBorder(Palette.aqua.opacity(0.24), lineWidth: 0.7)
                        Image(systemName: "cpu")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.aqua.opacity(0.94))
                    }
                    .frame(width: 22, height: 22)

                    Text("处理器")
                        .font(.rounded(12.4, .medium))
                        .foregroundStyle(Palette.ink.opacity(0.90))

                    Spacer(minLength: 2)

                    HStack(spacing: 4.5) {
                        Circle()
                            .fill(state.color)
                            .frame(width: 5.2, height: 5.2)
                            .shadow(color: state.color.opacity(0.72), radius: 3)
                        Text(state.label)
                            .font(.rounded(10.2, .medium))
                            .foregroundStyle(state.color.opacity(0.96))
                    }
                }
                .frame(height: 22)

                Spacer(minLength: 2)

                HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                    Text("\(DisplayFormat.percentValue(snapshot.cpuTotal))")
                        .font(.rounded(50, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text("%")
                        .font(.rounded(23, .medium))
                        .foregroundStyle(Palette.aqua.opacity(0.94))
                        .padding(.leading, 0.5)
                }
                .shadow(color: Color(hex: 0x07055E).opacity(0.30), radius: 5, x: 0, y: 3)
                .frame(height: 56, alignment: .leading)

                Spacer(minLength: 2)

                HStack(spacing: 2) {
                    Text(snapshot.hardware.chipName)
                        .font(.rounded(10.4, .medium))
                        .foregroundStyle(Palette.ink.opacity(0.77))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Spacer(minLength: 2)
                    MiniSparkline(values: snapshot.cpuHistory, accent: Palette.aqua)
                }
                .frame(height: 17)
            }
            .padding(.horizontal, 15)
            .padding(.top, 12)
            .padding(.bottom, 11)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("处理器")
        .accessibilityValue("\(DisplayFormat.percent(snapshot.cpuTotal))，\(state.label)，\(snapshot.hardware.chipName)")
    }
}

struct MemoryHeroCard: View {
    let memory: MemoryReading

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(Palette.lilac.opacity(0.125))
                        Circle()
                            .strokeBorder(Palette.lilac.opacity(0.25), lineWidth: 0.7)
                        Image(systemName: "memorychip")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.lilac.opacity(0.96))
                    }
                    .frame(width: 22, height: 22)

                    Text("内存")
                        .font(.rounded(12.4, .medium))
                        .foregroundStyle(Palette.ink.opacity(0.90))

                    Spacer(minLength: 2)

                    Text(DisplayFormat.memoryCompact(memory.total))
                        .font(.rounded(10.3, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink.opacity(0.70))
                        .lineLimit(1)
                }
                .frame(height: 22)

                Spacer(minLength: 2)

                HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                    Text("\(DisplayFormat.percentValue(memory.ratio))")
                        .font(.rounded(50, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                    Text("%")
                        .font(.rounded(23, .medium))
                        .foregroundStyle(Palette.lilac.opacity(0.95))
                        .padding(.leading, 0.5)
                }
                .shadow(color: Color(hex: 0x07055E).opacity(0.30), radius: 5, x: 0, y: 3)
                .frame(height: 56, alignment: .leading)

                Spacer(minLength: 2)

                VStack(alignment: .leading, spacing: 5.5) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.115))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Palette.sky, Palette.lilac, Palette.orchid],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, proxy.size.width * CGFloat(memory.ratio)))
                                .shadow(color: Palette.lilac.opacity(0.45), radius: 3)
                        }
                    }
                    .frame(height: 4.5)
                    .animation(.easeInOut(duration: 0.55), value: memory.ratio)

                    HStack(spacing: 2) {
                        Text("\(DisplayFormat.memoryCompact(memory.used)) / \(DisplayFormat.memoryCompact(memory.total))")
                            .font(.rounded(10.1, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink.opacity(0.83))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 1)
                        Text("可用 \(DisplayFormat.memoryCompact(memory.available))")
                            .font(.rounded(9.4, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Palette.ink.opacity(0.70))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(height: 13)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 11)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("内存")
        .accessibilityValue("已使用 \(DisplayFormat.percent(memory.ratio))，\(DisplayFormat.memoryCompact(memory.used))，共 \(DisplayFormat.memoryCompact(memory.total))，可用 \(DisplayFormat.memoryCompact(memory.available))")
    }
}
