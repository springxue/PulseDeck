import AppKit
import SwiftUI

/// Hosts the transparent SwiftUI content above a real, behind-window NSVisualEffectView.
/// The layer mask gives both the live blur and the widget a continuous rounded silhouette.
final class FrostedContainerView: NSView {
    let effectView: NSVisualEffectView
    let hostingView: NSView

    init(frame frameRect: NSRect, hostingView: NSView) {
        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: frameRect.size))
        // A dark HUD material preserves the blur's colour and detail better than the flatter
        // semantic materials while giving white text a dependable contrast floor.
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.isEmphasized = false
        effect.appearance = NSAppearance(named: .darkAqua)
        effect.autoresizingMask = [.width, .height]
        self.effectView = effect
        self.hostingView = hostingView
        super.init(frame: frameRect)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.cornerRadius = WidgetLayout.windowCornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true

        addSubview(effect)
        addSubview(hostingView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func layout() {
        super.layout()
        effectView.frame = bounds
        hostingView.frame = bounds
    }
}

/// A restrained cobalt tint over the live blur. It has no painted scene of its own: every
/// highlight, silhouette and colour shift below comes from whatever is actually behind the window.
struct FrostedAtmosphere: View {
    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x1B2BE0).opacity(0.19), location: 0),
                    .init(color: Color(hex: 0x1719C0).opacity(0.085), location: 0.48),
                    .init(color: Color(hex: 0x3014B0).opacity(0.16), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.085), location: 0),
                    .init(color: .clear, location: 0.26),
                    .init(color: Color(hex: 0x03032F).opacity(0.12), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }
}
