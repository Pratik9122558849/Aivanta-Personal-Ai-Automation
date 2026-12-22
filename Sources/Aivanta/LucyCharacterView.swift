import AppKit
import Lottie
import SwiftUI

/// Lucy's supplied vector robot, framed to the same visual footprint as Nova.
/// Soft silver rings shift with the current listening/thinking/speaking state.
struct LucyCharacterView: View {
    var mood: BitView.Mood
    var size: CGFloat

    private var accent: Color {
        switch mood {
        case .listening: return Color(white: 0.96)
        case .thinking, .working: return Color(white: 0.68)
        case .speaking: return Color(white: 0.88)
        case .done: return Color(white: 0.98)
        case .error: return Color(white: 0.58)
        case .idle: return Color(white: 0.74)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: mood == .idle)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let pulse = 0.5 + 0.5 * sin(time * (mood == .speaking ? 9 : 3.4))
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [accent.opacity(mood == .idle ? 0.10 : 0.24 + pulse * 0.13), .clear], center: .center, startRadius: size * 0.12, endRadius: size * 0.52))
                    .frame(width: size, height: size)

                Circle()
                    .stroke(accent.opacity(mood == .listening || mood == .speaking ? 0.22 + pulse * 0.44 : 0.17), lineWidth: max(1, size * 0.018))
                    .frame(width: size * (0.80 + pulse * (mood == .listening ? 0.12 : 0.04)), height: size * (0.80 + pulse * (mood == .listening ? 0.12 : 0.04)))

                LucyLottieView()
                    .frame(width: size, height: size)
                    // Lottie reports the source artboard's native size to AppKit;
                    // scale its drawing down while keeping the Nova-sized layout box.
                    .scaleEffect(0.1)
                    .shadow(color: Color(white: 0.82).opacity(mood == .idle ? 0.08 : 0.18 + pulse * 0.16), radius: size * 0.13)
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Lucy")
    }
}

private struct LucyLottieView: NSViewRepresentable {
    func makeNSView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView(animation: LottieAnimation.named("Lucy", bundle: .module))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.layer?.masksToBounds = false
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = false
        view.loopMode = .loop
        view.play()
        return view
    }

    func updateNSView(_ view: LottieAnimationView, context: Context) {}
}
