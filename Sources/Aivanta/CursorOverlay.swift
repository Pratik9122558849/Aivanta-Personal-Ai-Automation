import AppKit
import SwiftUI

/// Aivanta's own cursor: a blue pixel arrow that jumps to whatever Aivanta
/// clicks, with a short pixel trail and a square click ripple. It is only a
/// picture over the screen (clicks pass through); the action itself is never
/// delayed by it, and the person's own pointer is left where it was.
@MainActor
final class CursorOverlay: ObservableObject {
    static let shared = CursorOverlay()

    struct Mark: Identifiable { let id = UUID(); var p: CGPoint; var born: Date }
    struct Sketch: Identifiable {
        let id = UUID()
        var shape: String
        var points: [CGPoint]
        var text: String
        var color: String
        var width: CGFloat
        var born = Date()
    }

    @Published var pos: CGPoint?
    @Published var trail: [Mark] = []
    @Published var ripples: [Mark] = []
    @Published var target: CGPoint?
    @Published var label = ""
    @Published var circleCenter: CGPoint?
    @Published var circleRadius: CGFloat = 44
    @Published var circleLabel = ""
    @Published var sketches: [Sketch] = []
    /// Where flights start: Bit's screen (global top-left points).
    var home: CGPoint?
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var targetWork: DispatchWorkItem?
    private var flight = 0

    /// Global top-left points of the main display → this panel's view points.
    private var origin: CGPoint { CGDisplayBounds(CGMainDisplayID()).origin }

    func install() {
        guard panel == nil, let screen = NSScreen.screens.first else { return }
        let p = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = NSHostingView(rootView: OverlayView(m: self))
        p.setFrame(screen.frame, display: false)
        p.orderFrontRegardless()
        panel = p
    }

    /// Fly to a global point (top-left origin) and ripple there.
    func fly(to target: CGPoint, label: String = "") {
        install()
        targetWork?.cancel()
        self.target = nil
        circleCenter = nil; circleLabel = ""
        hideWork?.cancel()
        flight += 1
        let id = flight
        let t = CGPoint(x: target.x - origin.x, y: target.y - origin.y)
        self.label = label
        // Start from the last spot, or a little up and to the left.
        let start = pos ?? home.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) } ?? CGPoint(x: t.x - 160, y: t.y - 110)
        let steps = 10
        let lift = min(90, hypot(t.x - start.x, t.y - start.y) * 0.25)
        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(28 * i)) { [weak self] in
                guard let self, self.flight == id else { return }
                let k = Double(i) / Double(steps), e = 1 - pow(1 - k, 3)
                if let p = self.pos { self.trail.append(Mark(p: p, born: Date())) }
                let x = start.x + (t.x - start.x) * e
                let y = start.y + (t.y - start.y) * e - sin(k * .pi) * lift
                // Snap to a 3-point grid: it moves like a pixel cursor.
                self.pos = CGPoint(x: (x / 3).rounded() * 3, y: (y / 3).rounded() * 3)
                if i == steps {
                    self.pos = t
                    for d in [0, 110, 220] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(d)) {
                            self.ripples.append(Mark(p: t, born: Date()))
                        }
                    }
                }
            }
        }
        let hide = DispatchWorkItem { [weak self] in
            guard let self, self.flight == id else { return }
            self.pos = nil; self.trail = []; self.ripples = []; self.label = ""
        }
        hideWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: hide)
    }

    /// Shows a steady crosshair for coordinate debugging without sending any
    /// mouse or keyboard event. The marker remains visible for five seconds.
    func mark(at point: CGPoint, label: String = "TARGET") {
        install()
        flight += 1
        hideWork?.cancel()
        circleCenter = nil
        pos = nil
        trail = []
        ripples = []
        targetWork?.cancel()
        let p = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        target = p
        self.label = label
        let hide = DispatchWorkItem { [weak self] in
            self?.target = nil
            self?.label = ""
        }
        targetWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: hide)
    }

    /// Draws a circle around a screen target without clicking it.
    func circle(at point: CGPoint, radius: CGFloat = 44, label: String = "HERE") {
        install()
        flight += 1
        hideWork?.cancel()
        targetWork?.cancel()
        pos = nil; target = nil; trail = []; ripples = []; self.label = ""
        circleCenter = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        circleRadius = min(max(radius, 18), 140)
        circleLabel = String(label.prefix(48))
        let id = flight
        let hide = DispatchWorkItem { [weak self] in
            guard let self, self.flight == id else { return }
            self.circleCenter = nil; self.circleLabel = ""
        }
        targetWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: hide)
    }

    /// Adds one or more temporary, noninteractive annotations to the display.
    func sketch(_ requests: [(shape: String, points: [CGPoint], text: String, color: String, width: CGFloat)]) {
        install()
        let allowed: Set<String> = ["line", "rectangle", "circle", "arrow", "freehand", "text"]
        for request in requests.prefix(40) where allowed.contains(request.shape) && !request.points.isEmpty {
            let local = request.points.prefix(500).map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
            guard !local.isEmpty else { continue }
            sketches.append(Sketch(shape: request.shape, points: local, text: String(request.text.prefix(300)),
                                   color: request.color, width: min(max(request.width, 1), 16)))
        }
    }

    func clearAnnotations() {
        flight += 1
        hideWork?.cancel(); targetWork?.cancel()
        target = nil; circleCenter = nil; circleLabel = ""; label = ""
        trail = []; ripples = []; pos = nil; sketches = []
    }

    func prune() {
        let now = Date()
        trail.removeAll { now.timeIntervalSince($0.born) > 0.28 }
        ripples.removeAll { now.timeIntervalSince($0.born) > 0.6 }
        sketches.removeAll { now.timeIntervalSince($0.born) > 20 }
    }
}

struct OverlayView: View {
    @ObservedObject var m: CursorOverlay

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { tl in
            let now = tl.date
            ZStack(alignment: .topLeading) {
                Color.clear
                if let p = m.target {
                    Circle().stroke(Brand.cyan, lineWidth: 3).frame(width: 34, height: 34).position(p)
                    Circle().fill(Color.red).frame(width: 7, height: 7).position(p)
                    Rectangle().fill(Brand.cyan).frame(width: 54, height: 2).position(p)
                    Rectangle().fill(Brand.cyan).frame(width: 2, height: 54).position(p)
                    Text(m.label).font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(Color.black.opacity(0.88)))
                        .position(x: p.x + 48, y: p.y - 30)
                }
                if let p = m.circleCenter {
                    Circle().stroke(Brand.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: m.circleRadius * 2, height: m.circleRadius * 2).position(p)
                        .shadow(color: Brand.cyan.opacity(0.7), radius: 5)
                    if !m.circleLabel.isEmpty {
                        Text(m.circleLabel).font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.88)))
                            .position(x: p.x, y: p.y - m.circleRadius - 16)
                    }
                }
                ForEach(m.sketches) { stroke in
                    let color = sketchColor(stroke.color)
                    if stroke.shape == "text", let p = stroke.points.first {
                        Text(stroke.text).font(.system(size: max(14, stroke.width * 2), weight: .bold, design: .rounded))
                            .foregroundStyle(color).shadow(color: .black.opacity(0.9), radius: 3)
                            .position(p)
                    } else {
                        sketchPath(stroke).stroke(color, style: StrokeStyle(lineWidth: stroke.width, lineCap: .round, lineJoin: .round))
                            .shadow(color: color.opacity(0.65), radius: 3)
                    }
                }
                ForEach(m.trail) { t in
                    let age = now.timeIntervalSince(t.born) / 0.28
                    Rectangle().fill(Brand.blue.opacity(max(0, 0.55 * (1 - age))))
                        .frame(width: 6, height: 6)
                        .position(x: t.p.x + 3, y: t.p.y + 3)
                }
                ForEach(m.ripples) { r in
                    let age = min(1, now.timeIntervalSince(r.born) / 0.55)
                    // Stepped growth: the ripple is square and pixelated.
                    let size = 10 + (age * 6).rounded(.down) * 11
                    Rectangle().stroke(Brand.blue, lineWidth: 3)
                        .frame(width: size, height: size)
                        .opacity(1 - age)
                        .position(r.p)
                }
                if let p = m.pos {
                    PixelArrowView(cell: 2.4)
                        .shadow(color: Brand.blue.opacity(0.7), radius: 4)
                        .position(x: p.x + 13, y: p.y + 20)
                    if !m.label.isEmpty {
                        Text(m.label)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.82)))
                            .fixedSize()
                            .position(x: p.x + 34 + CGFloat(m.label.count) * 3.3, y: p.y + 48)
                    }
                }
            }
            .onChange(of: tl.date) { _, _ in m.prune() }
        }
        .allowsHitTesting(false)
    }

    private func sketchColor(_ key: String) -> Color {
        switch key.lowercased() {
        case "red": return Color(red: 1, green: 0.28, blue: 0.3)
        case "yellow": return Color(red: 1, green: 0.78, blue: 0.2)
        case "white": return .white
        case "green": return Color(red: 0.26, green: 0.9, blue: 0.52)
        default: return Brand.cyan
        }
    }

    private func sketchPath(_ sketch: CursorOverlay.Sketch) -> Path {
        let points = sketch.points
        var path = Path()
        guard let first = points.first else { return path }
        switch sketch.shape {
        case "rectangle":
            guard let last = points.last else { return path }
            path.addRect(CGRect(x: min(first.x, last.x), y: min(first.y, last.y),
                                width: abs(last.x - first.x), height: abs(last.y - first.y)))
        case "circle":
            let edge = points.count > 1 ? points[1] : CGPoint(x: first.x + 44, y: first.y)
            let radius = max(3, hypot(edge.x - first.x, edge.y - first.y))
            path.addEllipse(in: CGRect(x: first.x - radius, y: first.y - radius, width: radius * 2, height: radius * 2))
        case "freehand":
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
        case "arrow":
            guard let end = points.last else { return path }
            path.move(to: first); path.addLine(to: end)
            let angle = atan2(end.y - first.y, end.x - first.x)
            let size: CGFloat = 13
            for delta in [-Double.pi / 6, Double.pi / 6] {
                path.move(to: end)
                path.addLine(to: CGPoint(x: end.x - size * cos(angle + delta), y: end.y - size * sin(angle + delta)))
            }
        default:
            guard let end = points.last else { return path }
            path.move(to: first); path.addLine(to: end)
        }
        return path
    }
}
