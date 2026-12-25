import SwiftUI

struct CoresCard: View {
    let cores: [CoreReading]
    let hardware: HardwareInfo

    private var rows: [[CoreReading]] {
        // Keep performance and efficiency clusters together, then wrap each cluster at six columns.
        // On an 11-core M3 Pro this reads as a row of P1–P5 followed by a row of E1–E6.
        var clusters: [[CoreReading]] = []
        for core in cores {
            if let lastKind = clusters.last?.first?.kind, lastKind == core.kind {
                clusters[clusters.count - 1].append(core)
            } else {
                clusters.append([core])
            }
        }
        return clusters.flatMap { cluster in
            stride(from: 0, to: cluster.count, by: 6).map { start in
                Array(cluster[start..<min(start + 6, cluster.count)])
            }
        }
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("核心脉搏")
                        .font(.rounded(14.5, .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.95))

                    Spacer(minLength: 6)

                    if hardware.hasPerformanceLevels {
                        HStack(spacing: 11) {
                            legend(color: Palette.aqua, text: "性能核 \(hardware.performanceCores)")
                            legend(color: Palette.lilac, text: "能效核 \(hardware.efficiencyCores)")
                        }
                    } else {
                        Text("\(cores.count) 核心 · 实时负载")
                            .font(.rounded(10.4, .medium))
                            .foregroundStyle(Palette.ink.opacity(0.78))
                    }
                }
                .frame(height: 20)

                Spacer(minLength: 5)

                VStack(spacing: 4) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 16) {
                            ForEach(row) { core in
                                CoreGauge(core: core)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 15)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("处理器核心负载")
        .accessibilityValue(cores.map { "\($0.label) \(DisplayFormat.percent($0.load))" }.joined(separator: "，"))
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4.5) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
                .shadow(color: color.opacity(0.65), radius: 2.5)
            Text(text)
                .font(.rounded(10.3, .medium))
                .foregroundStyle(Palette.ink.opacity(0.80))
        }
    }
}

private struct CoreGauge: View {
    let core: CoreReading

    private var colors: [Color] {
        switch core.kind {
        case .performance: return [Palette.aqua, Color(hex: 0x61AEFF)]
        case .efficiency: return [Color(hex: 0xC4B6FF), Color(hex: 0xA28CFF)]
        case .generic: return [Palette.sky, Palette.lilac]
        }
    }

    private var accent: Color {
        switch core.kind {
        case .performance: return Palette.aqua
        case .efficiency: return Palette.lilac
        case .generic: return Palette.sky
        }
    }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.135), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: max(0.0001, min(1, core.load)))
                    .stroke(
                        LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 3.1, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: accent.opacity(core.load > 0.04 ? 0.42 : 0), radius: 2.6)
                    .animation(.easeInOut(duration: 0.52), value: core.load)

                Text("\(DisplayFormat.percentValue(core.load))%")
                    .font(.rounded(9.3, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink.opacity(0.93))
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
            }
            .frame(width: 36, height: 36)

            Text(core.label)
                .font(.rounded(9.1, .medium))
                .monospacedDigit()
                .foregroundStyle(Palette.ink.opacity(core.kind == .performance ? 0.78 : 0.68))
                .frame(height: 11)
        }
        .frame(width: 38)
    }
}
