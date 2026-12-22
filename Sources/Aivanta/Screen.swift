import AppKit
import ScreenCaptureKit

/// A JPEG of the main display, only when the model asks to look.
enum Screen {
    /// The main display in global points (top-left origin).
    static var bounds: CGRect {
        let id = CGMainDisplayID()
        return CGDisplayBounds(id)
    }

    /// Pixel dimensions of the downscaled image returned by `jpeg`. Screen
    /// Capture scales the display uniformly, so the display aspect ratio is
    /// the exact bridge from screenshot pixels to Quartz display points.
    static func screenshotSize(maxWidth: Int = 1024) -> CGSize {
        let b = bounds
        let width = min(Double(maxWidth), Double(b.width))
        return CGSize(width: CGFloat(width), height: CGFloat(width * Double(b.height) / max(Double(b.width), 1)))
    }

    /// Converts a point measured in the returned screenshot (top-left origin)
    /// into global display coordinates used by CoreGraphics mouse events.
    static func displayPoint(screenshotX x: Double, screenshotY y: Double, maxWidth: Int = 1024) -> CGPoint {
        let b = bounds
        let size = screenshotSize(maxWidth: maxWidth)
        let width = Double(size.width), height = Double(size.height)
        let px = min(max(x, 0), max(width - 1, 0))
        let py = min(max(y, 0), max(height - 1, 0))
        return CGPoint(x: b.minX + CGFloat(px / max(width, 1)) * b.width,
                       y: b.minY + CGFloat(py / max(height, 1)) * b.height)
    }

    static func jpeg(maxWidth: Int = 1280, quality: Double = 0.6, includeSelf: Bool = false) async -> Data? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first
            else { return nil }
            // Leave our own windows (the pill) out of the picture.
            let mine = includeSelf ? [] : content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
            let filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
            let cfg = SCStreamConfiguration()
            let scale = min(1, Double(maxWidth) / Double(display.width))
            cfg.width = Int(Double(display.width) * scale)
            cfg.height = Int(Double(display.height) * scale)
            cfg.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            let rep = NSBitmapImageRep(cgImage: image)
            return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
        } catch {
            Trace.log("screen_error", ["error": error.localizedDescription])
            return nil
        }
    }

    /// The main display as RGBA pixels (width w, height h), for checks
    /// that look at colours (a button the accessibility tree misplaces).
    static func pixels(maxWidth: Int = 1440) async -> (px: [UInt8], w: Int, h: Int)? {
        guard let data = await jpeg(maxWidth: maxWidth, quality: 0.9), let img = NSBitmapImageRep(data: data)?.cgImage else { return nil }
        let w = img.width, h = img.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (px, w, h)
    }

    static var canCapture: Bool { CGPreflightScreenCaptureAccess() }
}

import Vision

/// Reads the words actually drawn on screen (Apple's on-device text
/// recognition), to check that something the page tree lists is really there.
enum ScreenText {
    /// Recognised text lines with their boxes in global points (top-left).
    static func lines() async -> [(String, CGRect)] {
        guard let data = await Screen.jpeg(maxWidth: 1920, quality: 0.85),
              let img = NSBitmapImageRep(data: data)?.cgImage else { return [] }
        let b = Screen.bounds
        return await withCheckedContinuation { cont in
            let req = VNRecognizeTextRequest { r, _ in
                let obs = (r.results as? [VNRecognizedTextObservation]) ?? []
                cont.resume(returning: obs.compactMap { o in
                    guard let t = o.topCandidates(1).first?.string else { return nil }
                    let bb = o.boundingBox   // normalised, bottom-left origin
                    return (t, CGRect(x: b.minX + bb.minX * b.width, y: b.minY + (1 - bb.maxY) * b.height,
                                      width: bb.width * b.width, height: bb.height * b.height))
                })
            }
            req.recognitionLevel = .fast
            req.usesLanguageCorrection = false
            do { try VNImageRequestHandler(cgImage: img).perform([req]) } catch { cont.resume(returning: []) }
        }
    }
}
