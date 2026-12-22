import AppKit
import CoreGraphics

/// Keyboard, mouse and scroll events posted the way a person's would be.
enum Input {
    /// Keys go straight to the front app's process. Posted to the system,
    /// they went to whatever held keyboard focus: an app brought to the front
    /// by Aivanta (macOS cooperative activation) often didn't, and Calculator
    /// ignored every key while still looking active.
    static func postKey(_ e: CGEvent?) {
        guard let e else { return }
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           pid != ProcessInfo.processInfo.processIdentifier {
            e.postToPid(pid)
        } else {
            e.post(tap: .cghidEventTap)
        }
    }

    static let keyCodes: [String: CGKeyCode] = {
        var k: [String: CGKeyCode] = [
            "return": 36, "enter": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51,
            "escape": 53, "esc": 53, "forwarddelete": 117, "home": 115, "end": 119,
            "pageup": 116, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126,
            "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
            "-": 27, "=": 24, "[": 33, "]": 30, ";": 41, "'": 39, ",": 43, ".": 47, "/": 44, "\\": 42, "`": 50,
        ]
        let letters: [CGKeyCode] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6]
        for (i, c) in letters.enumerated() { k[String(UnicodeScalar(97 + i)!)] = c }
        let digits: [CGKeyCode] = [29, 18, 19, 20, 21, 23, 22, 26, 28, 25]
        for (i, c) in digits.enumerated() { k[String(i)] = c }
        return k
    }()

    static let modifiers: [String: CGEventFlags] = [
        "cmd": .maskCommand, "command": .maskCommand, "ctrl": .maskControl, "control": .maskControl,
        "alt": .maskAlternate, "option": .maskAlternate, "opt": .maskAlternate, "shift": .maskShift,
        "fn": .maskSecondaryFn,
    ]

    /// "cmd+l", "return", "cmd+shift+t". Returns an error text or nil.
    static func press(_ combo: String) -> String? {
        let parts = combo.lowercased().replacingOccurrences(of: " ", with: "")
            .split(separator: "+").map(String.init)
        var flags = CGEventFlags()
        var key: CGKeyCode?
        for p in parts {
            if let m = modifiers[p] { flags.insert(m) } else if let c = keyCodes[p] { key = c } else { return "unknown key \(p)" }
        }
        guard let code = key else { return "no key in \(combo)" }
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { return "event failed" }
            e.flags = flags
            postKey(e)
            usleep(8_000)
        }
        return nil
    }

    /// Types any text (Hindi, emoji, English) without depending on the keyboard layout.
    /// One character per key event with a short gap, like a fast typist:
    /// apps such as Calculator drop repeated keys sent as one burst
    /// ("+11111111111" arrived as "+11"). Very long text goes in chunks.
    static func type(_ text: String) {
        let src = CGEventSource(stateID: .hidSystemState)
        func send(_ units: [UInt16]) {
            // A character on the keyboard goes as its real key (with Shift
            // when needed): apps like Calculator only read the key, and
            // ignored every typed digit sent as a generic key.
            let str = String(utf16CodeUnits: units, count: units.count)
            let real = units.count == 1 ? keyFor(str) : nil
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: src, virtualKey: real?.0 ?? 0, keyDown: down)
                e?.flags = real?.1 == true ? .maskShift : []
                units.withUnsafeBufferPointer { e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: $0.baseAddress) }
                postKey(e)
            }
        }
        if text.count <= 400 {
            for ch in text {
                send(Array(String(ch).utf16))
                usleep(9_000)
            }
            return
        }
        let units = Array(text.utf16)
        var i = 0
        while i < units.count {
            var chunk = Array(units[i..<min(i + 16, units.count)])
            if let last = chunk.last, UTF16.isLeadSurrogate(last), i + chunk.count < units.count { chunk.removeLast() }
            send(chunk)
            usleep(6_000)
            i += chunk.count
        }
    }

    /// Middle of the front app's focused window (global, top-left origin).
    static func frontWindowCenter() -> CGPoint? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        var w: AnyObject?
        guard AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &w) == .success, let win = w,
              let f = AX.frame(win as! AXUIElement) else { return nil }
        return CGPoint(x: f.midX, y: f.minY + f.height * 0.55)
    }

    /// The keyboard's media keys (⏯ ⏭ ⏮, mute, volume). Chrome ties ⏯ to the
    /// playing YouTube video, so it pauses whatever has keyboard focus,
    /// even in the background; a Space only worked if the player had focus.
    static let mediaKeys: [String: Int32] = [
        "play_pause": 16, "next": 17, "previous": 18, "mute": 7, "volume_up": 0, "volume_down": 1,
    ]

    static func media(_ action: String) -> String? {
        guard let key = mediaKeys[action] else { return "unknown media action \(action)" }
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((key << 16) | ((down ? 0xa : 0xb) << 8))
            let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                        timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                        data1: data1, data2: -1)
            ev?.cgEvent?.post(tap: .cghidEventTap)
            usleep(10_000)
        }
        return nil
    }

    /// The US-layout key (and Shift) that types `ch`, if there is one.
    static func keyFor(_ ch: String) -> (CGKeyCode, Bool)? {
        let shifted: [String: String] = [
            "+": "=", "*": "8", "(": "9", ")": "0", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6",
            "&": "7", "_": "-", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "{": "[", "}": "]", "|": "\\", "~": "`",
        ]
        if ch == " " { return (49, false) }
        if ch == "\n" { return (36, false) }
        if let base = shifted[ch], let k = keyCodes[base] { return (k, true) }
        if let k = keyCodes[ch] { return (k, false) }
        let lower = ch.lowercased()
        if lower != ch, lower.count == 1, let k = keyCodes[lower] { return (k, true) }
        return nil
    }

    /// Clicks at a global point (top-left origin). Moves the cursor there first.
    static func click(_ p: CGPoint, double: Bool = false, right: Bool = false) {
        // Put the person's pointer back afterwards: Aivanta's own (drawn)
        // cursor shows where it clicked, the real one stays theirs.
        let home = CGEvent(source: nil)?.location
        defer {
            if let h = home {
                usleep(15_000)
                CGWarpMouseCursorPosition(h)
                CGAssociateMouseAndMouseCursorPosition(1)
            }
        }
        CGWarpMouseCursorPosition(p)
        CGAssociateMouseAndMouseCursorPosition(1)
        let src = CGEventSource(stateID: .hidSystemState)
        let (downT, upT): (CGEventType, CGEventType) = right ? (.rightMouseDown, .rightMouseUp) : (.leftMouseDown, .leftMouseUp)
        let button: CGMouseButton = right ? .right : .left
        CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: button)?.post(tap: .cghidEventTap)
        usleep(20_000)
        for n in 1...(double ? 2 : 1) {
            for t in [downT, upT] {
                let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: button)
                e?.setIntegerValueField(.mouseEventClickState, value: Int64(n))
                e?.post(tap: .cghidEventTap)
                usleep(12_000)
            }
        }
    }

    /// Scrolls the window under the pointer (or at `at`). Positive lines go down.
    static func scroll(lines: Int, at: CGPoint? = nil) {
        // Scroll where the app is, not wherever the person's pointer rests
        // (it scrolled the Dock); then give the pointer back.
        let home = CGEvent(source: nil)?.location
        if let p = at ?? frontWindowCenter() { CGWarpMouseCursorPosition(p); CGAssociateMouseAndMouseCursorPosition(1); usleep(20_000) }
        defer { if let h = home { usleep(30_000); CGWarpMouseCursorPosition(h); CGAssociateMouseAndMouseCursorPosition(1) } }
        let steps = max(1, abs(lines) / 3)
        for _ in 0..<steps {
            let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1,
                            wheel1: Int32(lines > 0 ? -3 : 3), wheel2: 0, wheel3: 0)
            e?.post(tap: .cghidEventTap)
            usleep(12_000)
        }
    }
}
