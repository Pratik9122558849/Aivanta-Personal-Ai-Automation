import SwiftUI

/// Bit: Aivanta's little CRT TV character. Its pixel face acts out what Aivanta is
/// doing, so you can tell at a glance without reading anything.
struct BitView: View {
    enum Mood: Equatable { case idle, listening, thinking, working, speaking, done, error }

    var mood: Mood
    var level: Float = 0
    var scale: CGFloat = 1

    static let cream = Color(red: 0.82, green: 0.89, blue: 0.98)
    static let screen = Color(red: 0.035, green: 0.075, blue: 0.14)
    static let ink = Color(red: 0.025, green: 0.045, blue: 0.085)
    static let red = Color(red: 1, green: 0.35, blue: 0.3)

    var body: some View {
        TimelineView(.periodic(from: .now, by: mood == .listening || mood == .speaking ? 0.12 : 0.26)) { tl in
            let tick = Int(tl.date.timeIntervalSinceReferenceDate / (mood == .listening || mood == .speaking ? 0.12 : 0.26))
            Canvas { ctx, _ in draw(ctx, tick: tick) }
                .frame(width: 48 * scale, height: 52 * scale)
        }
        .accessibilityLabel("Aivanta")
    }

    func draw(_ ctx: GraphicsContext, tick: Int) {
        let s = scale
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * s, y: y * s, width: w * s, height: h * s) }
        // antenna
        var ant = Path()
        ant.move(to: CGPoint(x: 18 * s, y: 6 * s)); ant.addLine(to: CGPoint(x: 13 * s, y: 0.5 * s))
        ctx.stroke(ant, with: .color(Self.ink), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
        ctx.fill(Path(ellipseIn: r(11, -1, 4, 4)), with: .color(mood == .idle ? Self.ink : Brand.blue))
        // body + screen
        let body = Path(roundedRect: r(2, 5, 44, 38), cornerRadius: 9 * s)
        ctx.fill(body, with: .color(Self.cream))
        ctx.stroke(body, with: .color(Self.ink), lineWidth: 2 * s)
        ctx.fill(Path(roundedRect: r(7, 9, 34, 27), cornerRadius: 5 * s), with: .color(Self.screen))
        // faint scanlines
        var y: CGFloat = 10
        while y < 35 { ctx.fill(Path(r(7.5, y, 33, 0.5)), with: .color(.white.opacity(0.05))); y += 2 }
        // vent, power light, feet
        ctx.fill(Path(r(10, 38.5, 10, 1.6)), with: .color(Color(red: 0.48, green: 0.61, blue: 0.76)))
        ctx.fill(Path(r(34, 38, 3, 3)), with: .color(mood == .error ? Self.red : Color(red: 0.49, green: 0.85, blue: 0.34)))
        ctx.fill(Path(roundedRect: r(11, 43, 5, 6), cornerRadius: 2 * s), with: .color(Self.ink))
        ctx.fill(Path(roundedRect: r(32, 43, 5, 6), cornerRadius: 2 * s), with: .color(Self.ink))
        // face: 12 x 9 grid of 2.5-point pixels on the screen
        let glow = mood == .error ? Self.red : Brand.blue
        func px(_ x: Int, _ y: Int) {
            ctx.fill(Path(r(9 + CGFloat(x) * 2.5, 10.5 + CGFloat(y) * 2.5, 2.6, 2.6)), with: .color(glow))
        }
        func eyes(_ dx: Int = 0, open: Bool = true) {
            if open { for (x, y) in [(3, 2), (4, 2), (3, 3), (4, 3), (8, 2), (9, 2), (8, 3), (9, 3)] { px(x + dx, y) } }
            else { for x in [3, 4, 8, 9] { px(x + dx, 3) } }
        }
        switch mood {
        case .idle:
            eyes(open: tick % 12 != 0)
            for x in 5...7 { px(x, 6) }
        case .listening:
            // sound bars that follow the voice
            for i in 0..<7 {
                let wob = (sin(Double(tick) * 0.9 + Double(i) * 1.4) + 1) / 2
                let h = max(1, Int((Double(level) * 9 + 1.5) * (0.45 + 0.55 * wob)))
                for k in 0..<min(6, h) { px(2 + i + (i > 2 ? 1 : 0), 6 - k) }
            }
        case .thinking:
            let d = [0, 1, 2, 1][tick % 4] - 1
            eyes(d)
            px(5, 6); px(6, 6)
        case .working:
            eyes()
            for x in 5...7 { px(x, 6) }
            if tick % 2 == 0 { px(10, 6) }   // a little busy light
        case .speaking:
            eyes()
            if tick % 2 == 0 { for x in 5...7 { px(x, 5); px(x, 6) } } else { for x in 5...7 { px(x, 6) } }
        case .done:
            for (x, y) in [(3, 3), (4, 2), (5, 3), (7, 3), (8, 2), (9, 3)] { px(x, y) }   // ^ ^
            for (x, y) in [(4, 5), (5, 6), (6, 6), (7, 6), (8, 5)] { px(x, y) }             // smile
        case .error:
            for (x, y) in [(3, 2), (5, 2), (4, 3), (3, 4), (5, 4), (7, 2), (9, 2), (8, 3), (7, 4), (9, 4)] { px(x, y) }  // X X
            for x in 5...7 { px(x, 6) }
        }
    }
}
