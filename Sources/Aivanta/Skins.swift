import SwiftUI

/// Aivanta's companion appearances.
enum Skin: String, CaseIterable, Identifiable {
    case bit, nova, bujji, lucy
    var id: String { rawValue }

    static func resolve(_ raw: String) -> Skin {
        if raw == "iron" || raw == "doom" { return .nova }
        return Skin(rawValue: raw) ?? .bit
    }

    var title: String {
        switch self {
        case .bit: return "Bit"
        case .nova: return "Nova"
        case .bujji: return "Bujji"
        case .lucy: return "Lucy"
        }
    }

    var blurb: String {
        switch self {
        case .bit: return "The little CRT companion · calm and friendly"
        case .nova: return "A small golden galaxy · warm, smooth and responsive"
        case .bujji: return "A lively little robot · reacts as Aivanta thinks and responds"
        case .lucy: return "A gentle silver companion · bright, calm and attentive"
        }
    }

    var voice: String {
        switch self {
        case .bit: return "Kore"
        case .nova: return "Charon"
        case .bujji: return "Puck"
        case .lucy: return "Autonoe"
        }
    }

    func persona(name: String) -> String {
        switch self {
        case .bit: return ""
        case .nova:
            return "Character: you are Nova, Aivanta's calm onboard AI. Be warm, precise, quietly confident and futuristic; address the user as \(name). Keep replies short and natural."
        case .bujji:
            return "Character: you are Bujji, Aivanta's lively onboard AI companion. Be warm, capable, precise and playful in small doses; address the user as \(name). Keep replies short and natural."
        case .lucy:
            return "Character: you are Lucy, Aivanta's thoughtful onboard AI companion. Speak warmly, clearly and naturally, with a gentle Indian English voice; address the user as \(name). Keep replies concise and helpful."
        }
    }

    var grid: [String] { [] }
    var palette: [Character: Color] { [:] }
    var eyes: Color {
        switch self {
        case .bit: return Brand.blue
        case .nova: return Color(red: 1.0, green: 0.59, blue: 0.12)
        case .bujji: return Brand.cyan
        case .lucy: return Color(white: 0.82)
        }
    }
}

/// Pixel character renderer retained for optional art-based skins.
struct SkinView: View {
    var skin: Skin
    var mood: BitView.Mood
    var level: Float = 0
    var cell: CGFloat = 3

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.15)) { tl in
            let tick = Int(tl.date.timeIntervalSinceReferenceDate / 0.15)
            Canvas { ctx, _ in draw(ctx, tick: tick) }
                .frame(width: 16 * cell, height: 18 * cell)
        }
        .accessibilityLabel(skin.title)
    }

    func eyeColor(tick: Int, column x: Int) -> Color {
        switch mood {
        case .error: return Color(red: 1, green: 0.25, blue: 0.2)
        case .idle: return tick % 20 == 0 ? Color.black : skin.eyes.opacity(0.85)
        case .listening: return skin.eyes.opacity(0.55 + 0.45 * Double(min(1, level * 3)))
        case .thinking:
            let scan = [5, 6, 9, 10, 9, 6][tick % 6]
            return abs(x - scan) <= 1 ? skin.eyes : skin.eyes.opacity(0.35)
        case .working, .speaking: return skin.eyes
        case .done: return Color.white
        }
    }

    func draw(_ ctx: GraphicsContext, tick: Int) {
        for (y, row) in skin.grid.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                let color = ch == "E" ? eyeColor(tick: tick, column: x) : (skin.palette[ch] ?? skin.eyes)
                ctx.fill(Path(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell + 0.6, height: cell + 0.6)), with: .color(color))
            }
        }
    }
}
