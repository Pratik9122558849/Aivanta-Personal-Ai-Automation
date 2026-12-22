import AppKit
import ScreenCaptureKit

/// Is something moving on screen (a playing video)? Two small grey
/// captures half a second apart; the share of pixels that changed.
enum Motion {
    static func gray(_ jpeg: Data) -> [UInt8]? {
        guard let src = NSBitmapImageRep(data: jpeg)?.cgImage else { return nil }
        let w = 160, h = 90
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        return px
    }

    /// Share (0-1) of the screen that changed between two looks, or nil when
    /// the screen can't be captured.
    static func moving() async -> Double? {
        guard let a = await Screen.jpeg(maxWidth: 640), let ga = gray(a) else { return nil }
        try? await Task.sleep(nanoseconds: 500_000_000)
        guard let b = await Screen.jpeg(maxWidth: 640), let gb = gray(b) else { return nil }
        var changed = 0
        for i in 0..<min(ga.count, gb.count) where abs(Int(ga[i]) - Int(gb[i])) > 14 { changed += 1 }
        return Double(changed) / Double(ga.count)
    }

    static let threshold = 0.004

    /// Pause or play, then look at the screen to check it really happened.
    /// The YouTube player's own button says what it would do: "Pause (k)"
    /// while playing, "Play (k)" while paused. Nil when there is none.
    static func playerButton() async -> AX.Item? {
        guard AX.frontIsBrowser else { return nil }
        let items = await MainActorHop.run { AX.items(limit: 400, budget: 0.8) }
        return items.first { it in
            let l = AX.norm(it.label)
            return it.inPage && it.role == "AXButton" && (l.hasPrefix("pause (k") || l.hasPrefix("play (k") || l == "pause" || l == "play")
        }
    }

    static func mediaVerified(play: Bool) async -> String {
        let want = play ? "playing" : "paused"
        // First choice: read the player's button, press it, read it again.
        if let b = await playerButton() {
            let playing = AX.norm(b.label).hasPrefix("pause")
            Trace.log("player_button", ["label": b.label])
            if playing != play {
                await MainActorHop.run { Input.click(b.center) }
                try? await Task.sleep(nanoseconds: 500_000_000)
                if let b2 = await playerButton() {
                    let now = AX.norm(b2.label).hasPrefix("pause")
                    if now == play { return "✓ SEEN ON SCREEN: the player now shows \(want) (its button reads \"\(b2.label)\")" }
                    return "✗ NOT DONE: pressed the player's button but it still reads \"\(b2.label)\""
                }
            } else {
                return "already \(want): the player's button reads \"\(b.label)\" (nothing pressed)"
            }
        }
        let m0 = await moving()
        Trace.log("motion", ["before": m0 ?? -1])
        if let m = m0, play == (m > threshold) {
            return "already \(want): the screen shows it (nothing sent)"
        }
        for attempt in 1...2 {
            _ = Input.media("play_pause")
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard let m1 = await moving() else { return "sent \(want), but could not look at the screen to check" }
            Trace.log("motion", ["after": m1, "attempt": attempt])
            if play == (m1 > threshold) {
                return "✓ SEEN ON SCREEN: video is \(want) now"
            }
            if m0 == nil || (m0! <= threshold && !play) {
                return "sent pause, but no moving video is visible on screen, so it can't be confirmed"
            }
        }
        return "✗ NOT CONFIRMED: after pressing twice the screen still does not look \(want). Say so and offer to try clicking the player"
    }
}
