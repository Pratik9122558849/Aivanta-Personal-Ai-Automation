import AppKit
import SwiftUI

/// A character drawn from a picture (Resources/skins/<name>.png, transparent
/// background) instead of pixels. skins/<name>.json says where the eyes and
/// mouth are, as fractions of the picture: {"eyes": [[0.4,0.42],[0.6,0.42]], "mouth": [0.5,0.62], "eyeSize": 0.06}
struct ImageSkin {
    let image: NSImage
    let eyes: [CGPoint]
    let mouth: CGPoint?
    let eyeSize: CGFloat
    /// Size of a closed eye (blink), as fractions of the height.
    var eyeCover = CGSize(width: 0.1, height: 0.04)
    /// Extra glowing lights (x, y, radius as fractions): reactor, palm...
    var lights: [(CGPoint, CGFloat)] = []
    /// A part that moves on its own (a waving arm): its box and the joint it turns on.
    var arm: (rect: CGRect, pivot: CGPoint)?

    static func load(_ skin: Skin) -> ImageSkin? {
        guard let url = Bundle.main.url(forResource: skin.rawValue, withExtension: "png", subdirectory: "skins"),
              let img = NSImage(contentsOf: url) else { return nil }
        var eyes: [CGPoint] = [], mouth: CGPoint?, size: CGFloat = 0.06
        if let j = Bundle.main.url(forResource: skin.rawValue, withExtension: "json", subdirectory: "skins"),
           let data = try? Data(contentsOf: j),
           let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            eyes = ((o["eyes"] as? [[Double]]) ?? []).compactMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
            if let m = o["mouth"] as? [Double], m.count == 2 { mouth = CGPoint(x: m[0], y: m[1]) }
            if let s = o["eyeSize"] as? Double { size = s }
        }
        var art = ImageSkin(image: img, eyes: eyes, mouth: mouth, eyeSize: size)
        if let j = Bundle.main.url(forResource: skin.rawValue, withExtension: "json", subdirectory: "skins"),
           let data = try? Data(contentsOf: j),
           let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let c = o["eyeCover"] as? [Double], c.count == 2 { art.eyeCover = CGSize(width: c[0], height: c[1]) }
            art.lights = ((o["lights"] as? [[Double]]) ?? []).compactMap { $0.count == 3 ? (CGPoint(x: $0[0], y: $0[1]), CGFloat($0[2])) : nil }
            if let a = o["arm"] as? [String: Any], let r = a["rect"] as? [Double], r.count == 4,
               let pv = a["pivot"] as? [Double], pv.count == 2 {
                art.arm = (CGRect(x: r[0], y: r[1], width: r[2], height: r[3]), CGPoint(x: pv[0], y: pv[1]))
            }
        }
        return art
    }
}

/// The whole frame minus one box (even-odd fill): the picture without the
/// part that moves on its own.
struct HoleMask: Shape {
    var hole: CGRect
    func path(in r: CGRect) -> Path {
        var p = Path(r)
        p.addRect(hole)
        return p
    }
}

/// Animates a picture character: breathing, a hop when done, eyes that glow
/// with the mood and the voice, and a light behind the mouth while it talks.
struct ImageSkinView: View {
    let art: ImageSkin
    var skin: Skin
    var mood: BitView.Mood
    var level: Float = 0
    var height: CGFloat = 62

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let aspect = art.image.size.width / max(1, art.image.size.height)
            let w = height * aspect
            ZStack(alignment: .topLeading) {
                if let arm = art.arm {
                    let box = CGRect(x: arm.rect.minX * w, y: arm.rect.minY * height, width: arm.rect.width * w, height: arm.rect.height * height)
                    Image(nsImage: art.image).resizable().interpolation(.high).frame(width: w, height: height)
                        .mask(HoleMask(hole: box).fill(style: FillStyle(eoFill: true)))
                    Image(nsImage: art.image).resizable().interpolation(.high).frame(width: w, height: height)
                        .mask(Rectangle().frame(width: box.width, height: box.height).position(x: box.midX, y: box.midY))
                        .overlay {
                            // the palm light moves with the hand
                            ForEach(Array(art.lights.enumerated()), id: \.offset) { i, l in
                                if box.contains(CGPoint(x: l.0.x * w, y: l.0.y * height)) {
                                    glowDot(at: CGPoint(x: l.0.x * w, y: l.0.y * height), r: l.1 * height, a: lightGlow(t: t, index: i))
                                }
                            }
                        }
                        .rotationEffect(.degrees(armAngle(t)), anchor: UnitPoint(x: arm.pivot.x, y: arm.pivot.y))
                } else {
                    Image(nsImage: art.image).resizable().interpolation(.high).frame(width: w, height: height)
                }
                // body lights (chest reactor...) that are not on the moving arm
                ForEach(Array(art.lights.enumerated()), id: \.offset) { i, l in
                    let p = CGPoint(x: l.0.x * w, y: l.0.y * height)
                    let onArm = art.arm.map { CGRect(x: $0.rect.minX * w, y: $0.rect.minY * height, width: $0.rect.width * w, height: $0.rect.height * height).contains(p) } ?? false
                    if !onArm { glowDot(at: p, r: l.1 * height, a: lightGlow(t: t, index: i)) }
                }
                ForEach(Array(art.eyes.enumerated()), id: \.offset) { i, e in
                    let a = eyeGlow(t: t, index: i, x: e.x)
                    Circle()
                        .fill(RadialGradient(colors: [eyeColor.opacity(a), eyeColor.opacity(0)], center: .center, startRadius: 0, endRadius: art.eyeSize * height))
                        .frame(width: art.eyeSize * height * 2, height: art.eyeSize * height * 2)
                        .position(x: e.x * w, y: e.y * height)
                        .blendMode(.plusLighter)
                }
                // Blink: the glow switches off for a moment, like the pixel faces.
                if blinking(t) {
                    ForEach(Array(art.eyes.enumerated()), id: \.offset) { _, e in
                        Capsule().fill(Color(red: 0.17, green: 0.18, blue: 0.19))
                            .frame(width: art.eyeCover.width * height, height: art.eyeCover.height * height)
                            .position(x: e.x * w, y: e.y * height)
                    }
                }
                if let m = art.mouth, mood == .speaking {
                    let a = 0.35 + 0.35 * (sin(t * 18) + 1) / 2
                    Capsule().fill(eyeColor.opacity(a)).blur(radius: 2)
                        .frame(width: height * 0.16, height: height * 0.035)
                        .position(x: m.x * w, y: m.y * height)
                        .blendMode(.plusLighter)
                }
            }
            .frame(width: w, height: height)
            // breathing, and a little hop when a task is done
            .scaleEffect(1 + 0.014 * sin(t * 2.2), anchor: .bottom)
            .rotationEffect(.degrees(mood == .working ? 2.5 * sin(t * 9) : 1.2 * sin(t * 0.9)), anchor: .bottom)
            .offset(y: mood == .done ? -4 * abs(sin(t * 6)) : 0)
        }
        .accessibilityLabel(skin.title)
    }

    func glowDot(at p: CGPoint, r: CGFloat, a: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [skin.eyes.opacity(a), skin.eyes.opacity(a * 0.4), skin.eyes.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: r * 1.6))
            .frame(width: r * 3.2, height: r * 3.2)
            .position(p)
            .blendMode(.plusLighter)
    }

    /// Reactor and palm: a slow pulse, brighter while working or talking,
    /// a flash when done.
    func lightGlow(t: Double, index: Int) -> Double {
        switch mood {
        case .idle: return 0.45 + 0.2 * sin(t * 2 + Double(index))
        case .listening: return 0.55 + 0.45 * Double(min(1, level * 3))
        case .thinking: return 0.4 + 0.5 * max(0, sin(t * 5 + Double(index) * .pi))
        case .working: return 0.75 + 0.25 * sin(t * 14)
        case .speaking: return 0.7 + 0.2 * sin(t * 10)
        case .done: return 0.95
        case .error: return 0.3
        }
    }

    /// The raised arm: a lazy wave now and then while idle, a friendly wave
    /// when done or talking, held up and ready while it works.
    func armAngle(_ t: Double) -> Double {
        switch mood {
        case .idle:
            let cycle = t.truncatingRemainder(dividingBy: 7)
            return cycle < 1.6 ? 11 * sin(cycle * 2 * .pi / 0.8) : 2 * sin(t * 1.3)
        case .listening: return 4 * sin(t * 2.5)
        case .thinking: return -4 + 3 * sin(t * 1.5)
        case .working: return -6 + 2 * sin(t * 18)        // braced, a small recoil like firing
        case .speaking: return 7 * sin(t * 5)
        case .done: return 14 * sin(t * 2 * .pi / 0.7)
        case .error: return -10
        }
    }

    /// A short blink every few seconds while idle or listening.
    func blinking(_ t: Double) -> Bool {
        guard mood == .idle || mood == .listening else { return false }
        let phase = t.truncatingRemainder(dividingBy: 3.7)
        return phase < 0.13 || (phase > 0.32 && phase < 0.42 && Int(t / 3.7) % 3 == 0)
    }

    var eyeColor: Color {
        switch mood {
        case .error: return Color(red: 1, green: 0.2, blue: 0.15)
        case .done: return .white
        default: return skin.eyes
        }
    }

    func eyeGlow(t: Double, index: Int, x: CGFloat) -> Double {
        switch mood {
        case .idle: return 0.35 + 0.15 * sin(t * 1.5)
        case .listening: return 0.45 + 0.55 * Double(min(1, level * 3))
        case .thinking: return 0.3 + 0.7 * max(0, sin(t * 6 + Double(index) * .pi))
        case .working, .speaking: return 0.85
        case .done: return 0.9
        case .error: return 0.9
        }
    }
}
