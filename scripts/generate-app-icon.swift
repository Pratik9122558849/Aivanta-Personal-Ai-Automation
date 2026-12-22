import AppKit

let size = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else { fatalError("No drawing context") }
context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, width: CGFloat = 1) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    fill.setFill(); path.fill()
    if let stroke { stroke.setStroke(); path.lineWidth = width; path.stroke() }
}

func glow(_ rect: CGRect, radius: CGFloat, fill: NSColor, shadow: NSColor, blur: CGFloat) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    let s = NSShadow(); s.shadowColor = shadow; s.shadowBlurRadius = blur; s.shadowOffset = .zero
    s.set(); fill.setFill(); path.fill(); NSShadow().set()
}

// Deep navy base with a restrained blue light source behind the bot.
color(0x071222).setFill()
NSBezierPath(rect: CGRect(x: 0, y: 0, width: size, height: size)).fill()
let backdrop = NSGradient(colors: [color(0x153A72, alpha: 0.92), color(0x0A1C36, alpha: 0.7), color(0x071222, alpha: 0)])!
backdrop.draw(in: CGRect(x: 70, y: 180, width: 884, height: 800), relativeCenterPosition: NSPoint(x: 0, y: 0.22))

// Thin orbital ring, bright nodes, and quiet circuit paths.
let halo = NSBezierPath(ovalIn: CGRect(x: 184, y: 178, width: 656, height: 656))
color(0x4EBAFF, alpha: 0.34).setStroke(); halo.lineWidth = 7; halo.stroke()
let innerHalo = NSBezierPath(ovalIn: CGRect(x: 207, y: 201, width: 610, height: 610))
color(0x2B75D8, alpha: 0.18).setStroke(); innerHalo.lineWidth = 2; innerHalo.stroke()

for (x, y, r): (CGFloat, CGFloat, CGFloat) in [(512, 835, 12), (840, 506, 9), (184, 506, 9), (740, 739, 7), (284, 739, 7)] {
    let dot = NSBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    color(0x6DCEFF, alpha: 0.88).setFill(); dot.fill()
}

let circuit = NSBezierPath()
circuit.lineWidth = 4; circuit.lineCapStyle = .round; circuit.lineJoinStyle = .round
circuit.move(to: NSPoint(x: 222, y: 400)); circuit.line(to: NSPoint(x: 155, y: 400)); circuit.line(to: NSPoint(x: 116, y: 439))
circuit.move(to: NSPoint(x: 802, y: 400)); circuit.line(to: NSPoint(x: 869, y: 400)); circuit.line(to: NSPoint(x: 908, y: 439))
circuit.move(to: NSPoint(x: 303, y: 801)); circuit.line(to: NSPoint(x: 303, y: 865)); circuit.line(to: NSPoint(x: 365, y: 902))
circuit.move(to: NSPoint(x: 721, y: 801)); circuit.line(to: NSPoint(x: 721, y: 865)); circuit.line(to: NSPoint(x: 659, y: 902))
color(0x4C9DEA, alpha: 0.32).setStroke(); circuit.stroke()

// Side modules and the luminous outer shell.
rounded(CGRect(x: 193, y: 432, width: 124, height: 172), radius: 44,
        fill: color(0x173E73), stroke: color(0x78CFFF, alpha: 0.85), width: 8)
rounded(CGRect(x: 707, y: 432, width: 124, height: 172), radius: 44,
        fill: color(0x173E73), stroke: color(0x78CFFF, alpha: 0.85), width: 8)
rounded(CGRect(x: 220, y: 282, width: 584, height: 502), radius: 166,
        fill: color(0xBBD9F4), stroke: color(0xE6F6FF), width: 9)

// Inner face glass: layered navy glass and subtle rim light.
rounded(CGRect(x: 265, y: 327, width: 494, height: 407), radius: 135,
        fill: color(0x07172D), stroke: color(0x427CAC), width: 7)
rounded(CGRect(x: 282, y: 344, width: 460, height: 373), radius: 120,
        fill: color(0x0B2442, alpha: 0.84), stroke: color(0x9EDFFF, alpha: 0.17), width: 2)

// Brow arc and a small blue crown sensor.
let brow = NSBezierPath()
brow.lineWidth = 9; brow.lineCapStyle = .round
brow.move(to: NSPoint(x: 377, y: 664)); brow.curve(to: NSPoint(x: 647, y: 664), controlPoint1: NSPoint(x: 435, y: 710), controlPoint2: NSPoint(x: 589, y: 710))
color(0x83D6FF, alpha: 0.64).setStroke(); brow.stroke()
glow(CGRect(x: 495, y: 744, width: 34, height: 12), radius: 6,
     fill: color(0x9BE5FF), shadow: color(0x36A8FF, alpha: 0.9), blur: 22)

// Expressive but minimal eyes and a soft waveform mouth.
glow(CGRect(x: 365, y: 500, width: 106, height: 28), radius: 14,
     fill: color(0x74D8FF), shadow: color(0x258CFF, alpha: 0.95), blur: 28)
glow(CGRect(x: 553, y: 500, width: 106, height: 28), radius: 14,
     fill: color(0x74D8FF), shadow: color(0x258CFF, alpha: 0.95), blur: 28)
let mouth = NSBezierPath()
mouth.lineWidth = 13; mouth.lineCapStyle = .round; mouth.lineJoinStyle = .round
mouth.move(to: NSPoint(x: 415, y: 414)); mouth.curve(to: NSPoint(x: 609, y: 414), controlPoint1: NSPoint(x: 460, y: 383), controlPoint2: NSPoint(x: 564, y: 383))
color(0xB4E9FF, alpha: 0.92).setStroke(); mouth.stroke()

// Tiny cheek indicators make the face read clearly at dock-icon sizes.
for x in [335.0, 689.0] {
    for i in 0..<3 {
        rounded(CGRect(x: x + CGFloat(i) * 12, y: 441, width: 6, height: 6), radius: 3,
                fill: color(0x6BC8FF, alpha: 0.55))
    }
}

image.unlockFocus()
guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not encode Aivanta icon")
}
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let destination = root.appendingPathComponent("Resources/icon1024.png")
try png.write(to: destination, options: .atomic)
print("Wrote \(destination.path)")

// Build a complete ICNS container directly from PNG representations. This
// avoids depending on iconutil's iconset parser in restricted build shells.
let sourceRep = NSBitmapImageRep(data: png)!
let sourceCG = sourceRep.cgImage!
func appendUInt32(_ value: Int, to data: inout Data) {
    var n = UInt32(value).bigEndian
    withUnsafeBytes(of: &n) { data.append(contentsOf: $0) }
}
var chunks = Data()
for (type, pixels) in [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                       ("ic08", 256), ("ic09", 512), ("ic10", 1024)] {
    guard let bitmap = CGContext(data: nil, width: pixels, height: pixels,
                                 bitsPerComponent: 8, bytesPerRow: 0,
                                 space: CGColorSpaceCreateDeviceRGB(),
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fatalError("Could not resize icon to \(pixels)")
    }
    bitmap.interpolationQuality = .high
    bitmap.draw(sourceCG, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let resized = NSBitmapImageRep(cgImage: bitmap.makeImage()!)
    let payload = resized.representation(using: .png, properties: [:])!
    chunks.append(contentsOf: type.utf8)
    appendUInt32(payload.count + 8, to: &chunks)
    chunks.append(payload)
}
var icns = Data("icns".utf8)
appendUInt32(chunks.count + 8, to: &icns)
icns.append(chunks)
let iconPath = root.appendingPathComponent("Resources/AppIcon.icns")
try icns.write(to: iconPath, options: .atomic)
print("Wrote \(iconPath.path)")
