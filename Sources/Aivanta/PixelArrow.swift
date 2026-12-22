import AppKit
import SwiftUI

enum AivantaMenuIcon {
    static var image: NSImage {
        guard let url = Bundle.main.url(forResource: "AivantaLogo", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return PixelArrow.menuImage(active: false) }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = false
        return image
    }
}

/// Aivanta's mark: the classic 1-bit pointer from the CRT icon, drawn on an
/// exact grid so it stays sharp at 16 px. One shape for the menu bar, the
/// on-screen cursor and the pill.
enum PixelArrow {
    /// X = outline, O = fill, . = empty. 11 x 17 cells.
    static let rows = [
        "X..........", "XX.........", "XOX........", "XOOX.......", "XOOOX......", "XOOOOX.....",
        "XOOOOOX....", "XOOOOOOX...", "XOOOOOOOX..", "XOOOOOOOOX.", "XOOOOOXXXXX", "XOOXOOX....",
        "XOX.XOOX...", "XX..XOOX...", "X....XOOX..", ".....XOOX..", "......XX...",
    ]
    static let cols = 11, lines = 17

    /// Draws into the current context, top-left at `origin`, `cell` points per pixel.
    static func draw(origin: CGPoint, cell: CGFloat, fill: NSColor, outline: NSColor?, flipped: Bool) {
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                let color = ch == "O" ? fill : (outline ?? fill)
                color.setFill()
                let yy = flipped ? origin.y + CGFloat(y) * cell : origin.y - CGFloat(y + 1) * cell
                NSRect(x: origin.x + CGFloat(x) * cell, y: yy, width: cell, height: cell).fill()
            }
        }
    }

    /// Menu bar image: a template (adapts to light/dark) or blue while active.
    static func menuImage(active: Bool) -> NSImage {
        let cell: CGFloat = 1
        let size = NSSize(width: CGFloat(cols) * cell + 2, height: 18)
        let img = NSImage(size: size, flipped: true) { _ in
            let top = (18 - CGFloat(lines) * cell) / 2
            if active {
                draw(origin: CGPoint(x: 1, y: top), cell: cell, fill: NSColor(srgbRed: 1, green: 0.384, blue: 0.141, alpha: 1),
                     outline: NSColor(srgbRed: 1, green: 0.384, blue: 0.141, alpha: 1), flipped: true)
            } else {
                draw(origin: CGPoint(x: 1, y: top), cell: cell, fill: .black, outline: .black, flipped: true)
            }
            return true
        }
        img.isTemplate = !active
        return img
    }
}

/// SwiftUI view of the arrow, `cell` points per pixel.
struct PixelArrowView: View {
    var cell: CGFloat = 2
    var fill: Color = Brand.blue
    var outline: Color? = Brand.ink

    var body: some View {
        Canvas { ctx, _ in
            for (y, row) in PixelArrow.rows.enumerated() {
                for (x, ch) in row.enumerated() where ch != "." {
                    let c = ch == "O" ? fill : (outline ?? fill)
                    ctx.fill(Path(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell + 0.05, height: cell + 0.05)), with: .color(c))
                }
            }
        }
        .frame(width: CGFloat(PixelArrow.cols) * cell, height: CGFloat(PixelArrow.lines) * cell)
        .accessibilityHidden(true)
    }
}
