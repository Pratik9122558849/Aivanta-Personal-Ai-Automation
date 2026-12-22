import AppKit

/// Moves, sizes, minimizes and arranges app windows through macOS
/// accessibility, then reads the window back to check it really moved.
enum WindowTools {
    static let slots = ["full", "left_half", "right_half", "top_half", "bottom_half",
                        "top_left", "top_right", "bottom_left", "bottom_right",
                        "left_third", "middle_third", "right_third", "center"]

    /// The usable part of the screen (below the menu bar, beside the Dock)
    /// in global top-left points.
    static func area(_ screen: NSScreen? = nil) -> CGRect {
        let s = screen ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = s.visibleFrame
        let top = NSScreen.screens[0].frame.maxY
        return CGRect(x: vf.minX, y: top - vf.maxY, width: vf.width, height: vf.height)
    }

    static func rect(_ slot: String, in a: CGRect) -> CGRect? {
        let w = a.width, h = a.height, x = a.minX, y = a.minY
        switch slot {
        case "full", "maximize": return a
        case "left_half": return CGRect(x: x, y: y, width: w / 2, height: h)
        case "right_half": return CGRect(x: x + w / 2, y: y, width: w / 2, height: h)
        case "top_half": return CGRect(x: x, y: y, width: w, height: h / 2)
        case "bottom_half": return CGRect(x: x, y: y + h / 2, width: w, height: h / 2)
        case "top_left": return CGRect(x: x, y: y, width: w / 2, height: h / 2)
        case "top_right": return CGRect(x: x + w / 2, y: y, width: w / 2, height: h / 2)
        case "bottom_left": return CGRect(x: x, y: y + h / 2, width: w / 2, height: h / 2)
        case "bottom_right": return CGRect(x: x + w / 2, y: y + h / 2, width: w / 2, height: h / 2)
        case "left_third": return CGRect(x: x, y: y, width: w / 3, height: h)
        case "middle_third": return CGRect(x: x + w / 3, y: y, width: w / 3, height: h)
        case "right_third": return CGRect(x: x + 2 * w / 3, y: y, width: w / 3, height: h)
        case "center": return CGRect(x: x + w * 0.15, y: y + h * 0.1, width: w * 0.7, height: h * 0.8)
        default: return nil
        }
    }

    // MARK: AX helpers

    static func running(_ name: String) -> NSRunningApplication? {
        let key = AX.norm(Apps.aliases[name.lowercased()] ?? name)
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        return apps.first { AX.norm($0.localizedName ?? "") == key }
            ?? apps.first { AX.norm($0.localizedName ?? "").hasPrefix(key) }
            ?? apps.first { AX.norm($0.localizedName ?? "").contains(key) }
    }

    /// A real window (not Finder's desktop, a sheet or a panel).
    static func isStandard(_ w: AXUIElement) -> Bool {
        let sub = AX.string(w, kAXSubroleAttribute)
        return sub.isEmpty || sub == "AXStandardWindow"
    }

    static func focusedWindow(_ app: NSRunningApplication) -> AXUIElement? {
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        if let w = AX.attr(ax, kAXFocusedWindowAttribute), isStandard(w as! AXUIElement) { return (w as! AXUIElement) }
        return ((AX.attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? []).first(where: isStandard)
    }

    static func windowCount(_ app: NSRunningApplication) -> Int {
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        return ((AX.attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? []).filter(isStandard).count
    }

    static func frame(_ w: AXUIElement) -> CGRect? {
        var p = CGPoint.zero, s = CGSize.zero
        guard let pv = AX.attr(w, kAXPositionAttribute), let sv = AX.attr(w, kAXSizeAttribute) else { return nil }
        AXValueGetValue(pv as! AXValue, .cgPoint, &p)
        AXValueGetValue(sv as! AXValue, .cgSize, &s)
        return CGRect(origin: p, size: s)
    }

    @discardableResult
    static func setFrame(_ w: AXUIElement, _ r: CGRect) -> CGRect? {
        var p = r.origin, s = r.size
        // Size, then place, then size again: some apps refuse a size that
        // would cross the screen edge from where the window started.
        if let sv = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv) }
        if let pv = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, pv) }
        if let sv = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv) }
        return frame(w)
    }

    static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 40 && abs(a.minY - b.minY) < 40
    }

    // MARK: actions

    /// One window: minimize, restore, or put it in a slot.
    static func place(app name: String?, action: String) async -> String {
        let app: NSRunningApplication?
        if let n = name, !n.isEmpty {
            app = running(n)
            if app == nil { return "✗ NOT DONE: \(n) is not open. Open it first (open_app)." }
        } else {
            app = NSWorkspace.shared.frontmostApplication
        }
        guard let app, let w = focusedWindow(app) else { return "✗ NOT DONE: \(name ?? "the front app") has no window" }
        let appName = app.localizedName ?? "the app"
        switch action {
        case "minimize":
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            try? await Task.sleep(nanoseconds: 400_000_000)
            let done = (AX.attr(w, kAXMinimizedAttribute) as? Bool) == true
            return done ? "✓ SEEN: \(appName)'s window is minimized to the Dock" : "✗ NOT DONE: \(appName) did not minimize"
        case "restore", "unminimize":
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            app.activate()
            return "✓ \(appName)'s window is back on screen"
        case "minimize_all", "show_desktop":
            var n = 0
            for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular && a.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                let ax = AXUIElementCreateApplication(a.processIdentifier)
                for win in (AX.attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? [] {
                    if AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success { n += 1 }
                }
            }
            return "✓ minimized \(n) windows"
        default:
            return await move(w, of: app, to: action)
        }
    }

    static func move(_ w: AXUIElement, of app: NSRunningApplication, to action: String) async -> String {
        let appName = app.localizedName ?? "the app"
        do {
            guard let target = rect(action, in: area()) else { return "error: unknown window action \(action)" }
            if (AX.attr(w, kAXMinimizedAttribute) as? Bool) == true {
                AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            // A full-screen window (its own Space) cannot be moved: leave full screen first.
            if (AX.attr(w, "AXFullScreen") as? Bool) == true {
                AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, kCFBooleanFalse)
                try? await Task.sleep(nanoseconds: 900_000_000)
            }
            var got = setFrame(w, target)
            // A window that is still opening ignores the first move: try again.
            for _ in 0..<4 {
                if let g = got, close(g, target) { break }
                try? await Task.sleep(nanoseconds: 350_000_000)
                got = setFrame(w, target)
            }
            AXUIElementPerformAction(w, kAXRaiseAction as CFString)   // in front, not hidden behind others
            app.activate()
            if let g = got, close(g, target) {
                return "✓ SEEN: \(appName) now fills the \(action.replacingOccurrences(of: "_", with: " ")) of the screen"
            }
            return "✗ NOT DONE: \(appName) did not move to \(action) (it may not allow resizing)"
        }
    }

    static func windows(_ app: NSRunningApplication) -> [AXUIElement] {
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        return ((AX.attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? []).filter(isStandard)
    }

    /// Waits for a window that was not there before; nil after ~4 s.
    static func newWindow(_ app: NSRunningApplication, besides old: [AXUIElement]) async -> AXUIElement? {
        for _ in 0..<32 {
            if let w = windows(app).first(where: { n in !old.contains { CFEqual($0, n) } }) { return w }
            try? await Task.sleep(nanoseconds: 125_000_000)
        }
        return nil
    }

    static func bringFront(_ app: NSRunningApplication) async {
        app.activate()
        for _ in 0..<15 where NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    /// Up to 4 apps, one per slot. Opens what is not open, opens a new window
    /// when the same app is used twice, and Chrome profiles by name.
    static func arrange(_ items: [(app: String, slot: String, profile: String?, newWindow: Bool)]) async -> String {
        var out: [String] = []
        var placed: [AXUIElement] = []   // windows already put somewhere in this layout
        for it in items {
            let isChrome = AX.norm(it.app).contains("chrome")
            var app = running(it.app)
            let old = app.map(windows) ?? []
            var target: AXUIElement?
            if let p = it.profile, !p.isEmpty, isChrome {
                let r = openChromeProfile(p)
                if r.hasPrefix("✗") { out.append(r); continue }
                app = await waitForApp("Google Chrome")
                if let app { target = await newWindow(app, besides: old) }
            } else if app == nil {
                _ = await Apps.open(it.app)
                app = await waitForApp(it.app)
                target = app.flatMap(focusedWindow)
            } else {
                // Reuse a window not used yet in this layout, else make a new one.
                let free = old.first { w in !placed.contains { CFEqual($0, w) } }
                if let free, !it.newWindow {
                    target = free
                } else if let app {
                    await bringFront(app)
                    _ = Input.press("cmd+n")   // Finder, Chrome, TextEdit…: a new window
                    target = await newWindow(app, besides: old)
                }
            }
            guard let app, var w = target else { out.append("\(it.app) → \(it.slot): ✗ NOT DONE: no window to move"); continue }
            var r = await move(w, of: app, to: it.slot)
            if r.hasPrefix("✗") {
                // An old window that won't move (on another desktop, odd
                // state): open a fresh one and move that instead.
                await bringFront(app)
                let now = windows(app)
                _ = Input.press("cmd+n")
                if let fresh = await newWindow(app, besides: now) {
                    w = fresh
                    r = await move(w, of: app, to: it.slot)
                }
            }
            placed.append(w)
            out.append("\(app.localizedName ?? it.app) → \(it.slot): \(r)")
        }
        return out.joined(separator: "\n")
    }

    static func waitForApp(_ name: String) async -> NSRunningApplication? {
        for _ in 0..<30 {
            if let a = running(name), a.isFinishedLaunching, focusedWindow(a) != nil { return a }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        return running(name)
    }

    /// Opens a new Chrome window in the profile whose name best matches.
    static func openChromeProfile(_ wanted: String) -> String {
        let path = NSHomeDirectory() + "/Library/Application Support/Google/Chrome/Local State"
        guard let d = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let cache = (o["profile"] as? [String: Any])?["info_cache"] as? [String: [String: Any]] else {
            return "✗ NOT DONE: could not read Chrome's profiles"
        }
        let w = AX.norm(wanted)
        // The profile's own name counts most; the Google account name less;
        // on a tie the Default profile (the main one) wins.
        func score(_ key: String, _ v: [String: Any]) -> Int {
            func s(_ n: String, _ top: Int) -> Int {
                let n = AX.norm(n)
                if n == w { return top }
                if n.hasPrefix(w + " ") || n.hasPrefix(w) { return top - 20 }
                if n.split(separator: " ").contains(Substring(w)) { return top - 40 }
                if n.contains(w) { return top - 60 }
                return 0
            }
            let best = max(s((v["name"] as? String) ?? "", 100), s((v["gaia_name"] as? String) ?? "", 80))
            return best > 0 ? best * 10 + (key == "Default" ? 5 : 0) : 0
        }
        guard let best = cache.max(by: { score($0.key, $0.value) < score($1.key, $1.value) }), score(best.key, best.value) > 0 else {
            return "✗ NOT DONE: no Chrome profile called \(wanted). Profiles: " + cache.values.compactMap { $0["name"] as? String }.sorted().joined(separator: ", ")
        }
        // Chrome's own program with the profile: a running Chrome takes the
        // request and opens the window itself (one Chrome, not a second copy).
        guard let chrome = Apps.findApp("Google Chrome") else { return "✗ NOT DONE: Google Chrome is not installed" }
        let p = Process()
        p.executableURL = chrome.appendingPathComponent("Contents/MacOS/Google Chrome")
        p.arguments = ["--profile-directory=\(best.key)", "--new-window"]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try? p.run()
        return "opened Chrome profile \"\((best.value["name"] as? String) ?? best.key)\""
    }
}

/// Small Mac settings Aivanta can change or read on request.
enum SystemTools {
    static func run(_ tool: String, _ args: [String]) -> String {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = pipe; p.standardError = pipe
        do { try p.run(); p.waitUntilExit() } catch { return "error: \(error.localizedDescription)" }
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    static func osa(_ script: String) -> String { run("/usr/bin/osascript", ["-e", script]) }

    static func act(_ action: String, value: Int?) -> String {
        switch action {
        case "volume":
            let v = max(0, min(100, value ?? 50))
            _ = osa("set volume output volume \(v) without output muted")
            return "✓ volume is now \(osa("output volume of (get volume settings)"))%"
        case "mute":
            _ = osa("set volume with output muted")
            return osa("output muted of (get volume settings)") == "true" ? "✓ sound muted" : "✗ could not mute"
        case "unmute":
            _ = osa("set volume without output muted")
            return "✓ sound on, volume \(osa("output volume of (get volume settings)"))%"
        case "dark_mode", "light_mode", "toggle_dark_mode":
            let set = action == "dark_mode" ? "true" : action == "light_mode" ? "false" : "not dark mode"
            let r = osa("tell application \"System Events\" to tell appearance preferences to set dark mode to \(set)")
            if r.contains("not allowed") || r.contains("-1743") { return "✗ NOT DONE: macOS asked for permission to control System Events. Allow Aivanta in System Settings → Privacy & Security → Automation, then ask again." }
            let now = osa("tell application \"System Events\" to tell appearance preferences to get dark mode")
            return "✓ dark mode is now \(now == "true" ? "on" : "off")"
        case "battery":
            return run("/usr/bin/pmset", ["-g", "batt"]).replacingOccurrences(of: "\n", with: " ")
        case "lock_screen":
            _ = run("/usr/bin/pmset", ["displaysleepnow"])
            return "✓ screen locked (display asleep)"
        default:
            return "error: unknown system action \(action)"
        }
    }
}
