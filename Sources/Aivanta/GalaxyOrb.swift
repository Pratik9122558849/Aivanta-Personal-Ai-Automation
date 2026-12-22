import SwiftUI

/// Nova's supplied animated galaxy. The imported SVG keeps its own smooth
/// orbital motion; these soft halos react to Aivanta's current voice state.
struct GalaxyOrb: View {
    var mood: BitView.Mood
    var level: Float = 0
    var diameter: CGFloat = 72

    private var energyColor: Color {
        switch mood {
        case .error: return Color(red: 1, green: 0.18, blue: 0.12)
        case .done: return Color(red: 1, green: 0.9, blue: 0.5)
        case .speaking: return Brand.cyan
        default: return Color(red: 1, green: 0.58, blue: 0.12)
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [energyColor.opacity(0.28), energyColor.opacity(0.10), .clear], center: .center, startRadius: 2, endRadius: diameter * 0.7))
                .frame(width: diameter * 1.5, height: diameter * 1.5)

            NovaAnimationView(mood: mood, level: level)
                .frame(width: diameter, height: diameter)

            TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let pulse: Double = switch mood {
                case .idle: 0.08 + 0.04 * sin(time * 1.8)
                case .listening: 0.08 + Double(min(1, max(0, level))) * 0.18
                case .thinking: 0.12 + 0.06 * (0.5 + 0.5 * sin(time * 4))
                case .working: 0.12 + 0.08 * (0.5 + 0.5 * sin(time * 8))
                case .speaking: 0.12 + 0.14 * (0.5 + 0.5 * sin(time * 11))
                case .done: 0.24 + 0.12 * (0.5 + 0.5 * sin(time * 5))
                case .error: 0.10 + 0.08 * abs(sin(time * 4))
                }
                let active = mood != .idle
                ZStack {
                    if active {
                        Circle()
                            .stroke(AngularGradient(colors: [energyColor.opacity(0.05), energyColor.opacity(0.8), Color.white.opacity(0.85), energyColor.opacity(0.08)], center: .center), lineWidth: 1.6)
                            .frame(width: diameter * (1.0 + pulse), height: diameter * (1.0 + pulse))
                            .rotationEffect(.degrees(time * (mood == .working ? 52 : 24)))
                            .opacity(mood == .speaking ? 0.88 : 0.58)
                        if mood == .speaking || mood == .listening {
                            Circle().stroke(energyColor.opacity(0.42), lineWidth: 1)
                                .frame(width: diameter * (1.14 + pulse), height: diameter * (1.14 + pulse))
                                .scaleEffect(0.94 + 0.06 * sin(time * (mood == .speaking ? 8 : 3)))
                        }
                    }
                }
                .frame(width: diameter * 1.5, height: diameter * 1.5)
            }
            .allowsHitTesting(false)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeInOut(duration: 0.32), value: mood)
        .accessibilityLabel("Nova, animated galaxy companion")
    }
}
