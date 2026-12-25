import SwiftUI

/// A slim frosted status rail showing current download and upload throughput.
struct NetworkSpeedCard: View {
    let network: NetworkReading

    var body: some View {
        GlassCard(radius: 23) {
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Palette.aqua.opacity(0.24), Palette.lilac.opacity(0.22)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Circle()
                            .strokeBorder(Color.white.opacity(0.21), lineWidth: 0.65)
                        Image(systemName: "network")
                            .font(.system(size: 10.2, weight: .semibold))
                            .foregroundStyle(Palette.ink.opacity(0.95))
                    }
                    .frame(width: 24, height: 24)

                    Text("网络")
                        .font(.rounded(12.5, .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.94))
                        .fixedSize()
                }

                Spacer(minLength: 8)

                HStack(spacing: 0) {
                    NetworkRateItem(
                        symbol: "arrow.down",
                        label: "下行",
                        value: DisplayFormat.rate(network.downloadRate),
                        accent: Palette.aqua
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.04), Color.white.opacity(0.18), Color.white.opacity(0.04)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 0.7, height: 22)
                        .padding(.horizontal, 8)

                    NetworkRateItem(
                        symbol: "arrow.up",
                        label: "上行",
                        value: DisplayFormat.rate(network.uploadRate),
                        accent: Palette.orchid
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("网络速度")
        .accessibilityValue("下行 \(DisplayFormat.rate(network.downloadRate))，上行 \(DisplayFormat.rate(network.uploadRate))" + (network.interfaceName.isEmpty ? "，未连接" : "，接口 \(network.interfaceName)"))
    }
}

private struct NetworkRateItem: View {
    let symbol: String
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.17))
                Circle()
                    .strokeBorder(accent.opacity(0.34), lineWidth: 0.65)
                Image(systemName: symbol)
                    .font(.system(size: 9.2, weight: .bold))
                    .foregroundStyle(accent.opacity(0.98))
            }
            .frame(width: 24, height: 24)
            .shadow(color: accent.opacity(0.25), radius: 3.5)

            VStack(alignment: .leading, spacing: -0.8) {
                Text(label)
                    .font(.rounded(8.9, .medium))
                    .foregroundStyle(Palette.ink.opacity(0.76))
                    .lineLimit(1)
                Text(value)
                    .font(.rounded(13.3, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink.opacity(0.98))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .allowsTightening(true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
