import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Palette {
    static let ink = Color(hex: 0xF5F3FF)
    static let secondary = Color(hex: 0xD6D3FF)
    static let muted = Color(hex: 0xBEBAFF)

    static let aqua = Color(hex: 0x7BE9FF)
    static let sky = Color(hex: 0x65D8FF)
    static let electric = Color(hex: 0x5FA4FF)
    static let periwinkle = Color(hex: 0xA4ADFF)
    static let lilac = Color(hex: 0xBBB0FF)
    static let orchid = Color(hex: 0xFF9AD8)
    static let blush = Color(hex: 0xFFB8E4)
    static let mint = Color(hex: 0x7FF1DB)
    static let peach = Color(hex: 0xFFD3A1)
    static let rose = Color(hex: 0xFF9EB3)
}

extension Font {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - Glass card

struct GlassCard<Content: View>: View {
    var radius: CGFloat = 30
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color(hex: 0x2C2FEA).opacity(0.36), location: 0),
                                    .init(color: Color(hex: 0x2423DC).opacity(0.30), location: 0.38),
                                    .init(color: Color(hex: 0x221BD0).opacity(0.23), location: 0.72),
                                    .init(color: Color(hex: 0x2A20D0).opacity(0.16), location: 1)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color(hex: 0xA6B0FF).opacity(0.12), location: 0),
                                    .init(color: Color(hex: 0x7078FF).opacity(0.035), location: 0.38),
                                    .init(color: .clear, location: 0.7)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.clear, Color(hex: 0x0A0875).opacity(0.035)],
                                startPoint: .center,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(0.54), location: 0),
                                .init(color: Color(hex: 0xD0D5FF).opacity(0.22), location: 0.28),
                                .init(color: Color(hex: 0xAEB7FF).opacity(0.105), location: 0.68),
                                .init(color: Color(hex: 0xE0E2FF).opacity(0.24), location: 1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
            }
            .shadow(color: Color(hex: 0x050454).opacity(0.20), radius: 12, x: 0, y: 7)
    }
}

// MARK: - Small chart helpers

/// A featherweight sparkline used inside the CPU headline card.
struct MiniSparkline: View {
    let values: [Double]
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let points = Array(values.suffix(24))
            guard !points.isEmpty else { return }
            let w = size.width
            let h = size.height
            let inset: CGFloat = 2.2

            if points.count == 1 {
                let y = h * 0.58
                var line = Path()
                line.move(to: CGPoint(x: 1, y: y))
                line.addLine(to: CGPoint(x: w - 1, y: y))
                context.stroke(line, with: .color(accent.opacity(0.55)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                context.fill(Path(ellipseIn: CGRect(x: w - 4.2, y: y - 2.2, width: 4.4, height: 4.4)), with: .color(accent))
                return
            }

            let maxValue = max(0.16, (points.max() ?? 0) * 1.12)
            let stepX = (w - 2) / CGFloat(points.count - 1)
            var line = Path()
            var area = Path()
            for (index, value) in points.enumerated() {
                let x = 1 + CGFloat(index) * stepX
                let normalized = CGFloat(min(1, max(0, value / maxValue)))
                let y = h - inset - normalized * (h - inset * 2)
                if index == 0 {
                    line.move(to: CGPoint(x: x, y: y))
                    area.move(to: CGPoint(x: x, y: h))
                    area.addLine(to: CGPoint(x: x, y: y))
                } else {
                    line.addLine(to: CGPoint(x: x, y: y))
                    area.addLine(to: CGPoint(x: x, y: y))
                }
            }
            area.addLine(to: CGPoint(x: w - 1, y: h))
            area.closeSubpath()
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [accent.opacity(0.30), accent.opacity(0.0)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: h)
                )
            )
            context.stroke(
                line,
                with: .linearGradient(
                    Gradient(colors: [accent.opacity(0.65), accent]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: w, y: 0)
                ),
                style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round)
            )
            if let last = points.last {
                let normalized = CGFloat(min(1, max(0, last / maxValue)))
                let y = h - inset - normalized * (h - inset * 2)
                let dot = Path(ellipseIn: CGRect(x: w - 4.4, y: y - 2.2, width: 4.4, height: 4.4))
                context.fill(dot, with: .color(accent))
            }
        }
        .frame(width: 46, height: 17)
        .accessibilityHidden(true)
    }
}
