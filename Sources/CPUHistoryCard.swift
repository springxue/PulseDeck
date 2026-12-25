import SwiftUI

struct CPUHistoryCard: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("平均")
                                .font(.rounded(14, .medium))
                                .foregroundStyle(Palette.secondary.opacity(0.86))
                            Text("\(DisplayFormat.percentValue(snapshot.averageCPU))")
                                .font(.rounded(32, .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Palette.ink)
                                .shadow(color: Color(hex: 0x07055E).opacity(0.26), radius: 4, x: 0, y: 2)
                            Text("%")
                                .font(.rounded(15, .medium))
                                .foregroundStyle(Palette.secondary.opacity(0.88))
                                .padding(.leading, -1)
                        }
                        .frame(height: 35, alignment: .leading)

                        HStack(spacing: 5) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 9.4, weight: .semibold))
                                .foregroundStyle(Palette.aqua.opacity(0.86))
                            Text("CPU 活动 · 最近 30 秒")
                                .font(.rounded(10.3, .medium))
                                .foregroundStyle(Palette.ink.opacity(0.78))
                        }
                        .frame(height: 12)
                    }

                    Spacer(minLength: 4)

                    VStack(alignment: .leading, spacing: 5) {
                        HistoryLegendRow(color: Palette.aqua, label: "当前", value: DisplayFormat.percent(snapshot.cpuTotal))
                        HistoryLegendRow(color: Palette.lilac, label: "峰值", value: DisplayFormat.percent(snapshot.peakCPU))
                    }
                    .frame(width: 91)
                }

                Spacer(minLength: 3)

                CPUHistoryChart(values: snapshot.cpuHistory)
                    .frame(height: 70)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("CPU 活动，最近 30 秒")
        .accessibilityValue("平均 \(DisplayFormat.percent(snapshot.averageCPU))，当前 \(DisplayFormat.percent(snapshot.cpuTotal))，峰值 \(DisplayFormat.percent(snapshot.peakCPU))")
    }
}

private struct HistoryLegendRow: View {
    let color: Color
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 5.5, height: 5.5)
                .shadow(color: color.opacity(0.65), radius: 2.5)
            Text(label)
                .font(.rounded(10.2, .medium))
                .foregroundStyle(Palette.ink.opacity(0.82))
            Spacer(minLength: 2)
            Text(value)
                .font(.rounded(11.1, .semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink.opacity(0.98))
        }
    }
}

/// One bar per second for the most recent 30 samples, with a scale that adapts to the observed peak.
struct CPUHistoryChart: View {
    let values: [Double]
    private let capacity = 30

    var body: some View {
        Canvas { context, size in
            let axisWidth: CGFloat = 35
            let xLabelHeight: CGFloat = 15
            let plotWidth = max(1, size.width - axisWidth)
            let plotHeight = max(1, size.height - xLabelHeight)
            let axisX = plotWidth + 8.5
            let axisColor = Color(hex: 0xEBE8FF).opacity(0.78)

            let recent = Array(values.suffix(capacity))
            let peak = recent.max() ?? 0
            let target = max(0.05, peak) * 1.14
            let steps: [Double] = [0.2, 0.4, 0.6, 0.8, 1.0]
            let yMax = steps.first(where: { $0 >= target - 0.0001 }) ?? 1.0

            // Grid lines and right-hand scale labels.
            for fraction in [0.0, 0.5, 1.0] {
                let y = plotHeight * (1 - CGFloat(fraction))
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: plotWidth, y: y))
                if fraction == 0 {
                    context.stroke(line, with: .color(Color.white.opacity(0.14)), style: StrokeStyle(lineWidth: 0.7))
                } else {
                    context.stroke(
                        line,
                        with: .color(Color.white.opacity(0.125)),
                        style: StrokeStyle(lineWidth: 0.7, dash: [2.2, 3.4])
                    )
                }
            }

            let topLabel = Text("\(Int((yMax * 100).rounded()))%")
                .font(.rounded(9.3, .medium))
                .foregroundColor(axisColor)
            let midLabel = Text("\(Int((yMax * 50).rounded()))%")
                .font(.rounded(9.3, .medium))
                .foregroundColor(axisColor)
            let zeroLabel = Text("0")
                .font(.rounded(9.3, .medium))
                .foregroundColor(axisColor)
            context.draw(topLabel, at: CGPoint(x: axisX, y: 5.4), anchor: .leading)
            context.draw(midLabel, at: CGPoint(x: axisX, y: plotHeight * 0.5), anchor: .leading)
            context.draw(zeroLabel, at: CGPoint(x: axisX, y: plotHeight - 0.5), anchor: .leading)

            // Bars: newest sample sits at the right edge, so early history fills from right to left.
            let gap: CGFloat = 3.15
            let slot = plotWidth / CGFloat(capacity)
            let barWidth = max(2, slot - gap)
            let offset = capacity - recent.count
            for (index, value) in recent.enumerated() {
                let slotIndex = offset + index
                let normalized = CGFloat(min(1, max(0, value / yMax)))
                let rawHeight = normalized * plotHeight
                let barHeight = max(2.4, rawHeight)
                let x = CGFloat(slotIndex) * slot + (slot - barWidth) / 2
                let rect = CGRect(x: x, y: plotHeight - barHeight, width: barWidth, height: barHeight)
                let radius = min(barWidth / 2, barHeight / 2, 3.0)
                let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)

                let progress = CGFloat(slotIndex) / CGFloat(capacity - 1)
                let alpha = 0.68 + 0.27 * progress
                let gradient = Gradient(stops: [
                    .init(color: Color(hex: 0xD9F8FF).opacity(alpha), location: 0),
                    .init(color: Color(hex: 0xB4CDFF).opacity(alpha * 0.96), location: 0.52),
                    .init(color: Color(hex: 0x87A9FF).opacity(alpha * 0.88), location: 1)
                ])
                context.fill(
                    path,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: x, y: plotHeight - barHeight),
                        endPoint: CGPoint(x: x, y: plotHeight)
                    )
                )
            }

            // Time labels below the plot.
            let xColor = Color(hex: 0xEBE8FF).opacity(0.72)
            let leftLabel = Text("30 秒前").font(.rounded(9.2, .medium)).foregroundColor(xColor)
            let centerLabel = Text("15 秒前").font(.rounded(9.2, .medium)).foregroundColor(xColor)
            let rightLabel = Text("现在").font(.rounded(9.3, .semibold)).foregroundColor(Palette.ink.opacity(0.96))
            let labelY = plotHeight + 9
            context.draw(leftLabel, at: CGPoint(x: 0, y: labelY), anchor: .leading)
            context.draw(centerLabel, at: CGPoint(x: plotWidth * 0.5, y: labelY), anchor: .center)
            context.draw(rightLabel, at: CGPoint(x: plotWidth, y: labelY), anchor: .trailing)
        }
        .accessibilityHidden(true)
    }
}
