import AppKit
import ApplicationServices

/// Reads the front app's window through macOS accessibility: no screenshot,
/// no model round trip. Buttons, links and fields are found by their names.
enum AX {
    struct Item {
        let element: AXUIElement
        let role: String
        let label: String
        let frame: CGRect
        var inPage = false
        var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
        var isField: Bool { ["AXTextField", "AXSecureTextField", "AXSearchField", "AXTextArea", "AXComboBox"].contains(role) }
    }

    static var trusted: Bool { AXIsProcessTrusted() }

    /// The last `look` result, so the model can click "#12".
    static var lastItems: [Item] = []

    static let actionable: Set<String> = [
        "AXButton", "AXLink", "AXTextField", "AXSearchField", "AXTextArea", "AXComboBox", "AXMenuItem",
        "AXMenuBarItem", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXTab", "AXCell", "AXRow",
        "AXImage", "AXDisclosureTriangle", "AXSlider", "AXIncrementor", "AXMenuButton", "AXStaticText",
        "AXHeading",
    ]

    static func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    static func string(_ e: AXUIElement, _ name: String) -> String {
        (attr(e, name) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func frame(_ e: AXUIElement) -> CGRect? {
        guard let p = attr(e, kAXPositionAttribute), let s = attr(e, kAXSizeAttribute) else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pt)
        AXValueGetValue(s as! AXValue, .cgSize, &sz)
        return CGRect(origin: pt, size: sz)
    }

    static func label(_ e: AXUIElement, role: String) -> String {
        for key in [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute] {
            let s = string(e, key)
            if !s.isEmpty { return s }
        }
        if role == "AXStaticText" || role == "AXHeading" || role == "AXLink" || role == "AXCell" {
            let v = string(e, kAXValueAttribute)
            if !v.isEmpty { return v }
        }
        // A link or button whose name is in a child text.
        if role == "AXLink" || role == "AXButton" || role == "AXCell" || role == "AXRow" {
            if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] {
                for k in kids.prefix(4) {
                    let v = string(k, kAXValueAttribute)
                    if !v.isEmpty { return v }
                    let t = string(k, kAXTitleAttribute)
                    if !t.isEmpty { return t }
                }
            }
        }
        return ""
    }

    static func frontApp() -> NSRunningApplication? { NSWorkspace.shared.frontmostApplication }

    /// Chrome, Edge, Brave and Electron apps only build their web
    /// accessibility tree once an assistive app asks for it.
    static func wakeWebTree(_ app: AXUIElement) {
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }

    /// Visible, named elements of the front window, in reading order.
    /// The page's AXWebArea, found by a quick, shallow search.
    static func webArea(in root: AXUIElement) -> AXUIElement? {
        var level: [AXUIElement] = [root]
        for _ in 0..<7 {
            var next: [AXUIElement] = []
            for e in level {
                if string(e, kAXRoleAttribute) == "AXWebArea" { return e }
                if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] { next.append(contentsOf: kids) }
            }
            if next.isEmpty { return nil }
            level = next
        }
        return nil
    }

    /// Is this element really drawn where its frame says? Hidden parts of a
    /// page (a closed suggestions list) keep frames that sit on top of real
    /// cards. The element at its centre must be it, inside it, or around it.
    static func isShown(_ item: Item) -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return true }
        let app = AXUIElementCreateApplication(pid)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(item.center.x), Float(item.center.y), &hit) == .success, let h = hit else { return true }
        func chain(_ start: AXUIElement, _ n: Int) -> [AXUIElement] {
            var out = [start], e = start
            for _ in 0..<n {
                guard let p = attr(e, kAXParentAttribute) else { break }
                e = p as! AXUIElement
                out.append(e)
            }
            return out
        }
        // The thing drawn there and the item share a close parent (the same
        // card) when the item is really visible; a hidden list elsewhere in
        // the page only meets it far up, at the page itself.
        // How far up from the item the two meet: a card is a few levels up,
        // the page body is many.
        let near = chain(h, 20)
        let mine = chain(item.element, 20)
        let up = mine.firstIndex { m in near.contains { CFEqual(m, $0) } } ?? 99
        let ok = up <= 7
        Trace.log(ok ? "shown" : "not_shown", ["label": String(item.label.prefix(40)), "hit": string(h, kAXRoleAttribute), "up": up])
        return ok
    }

    /// The page actually drawn on screen. Chrome keeps the pages of
    /// background tabs in its tree too, and the first one found was often
    /// another tab (it read Google Flights while Flipkart was showing).
    /// So: take the element drawn in the middle of the window and walk up
    /// to its page.
    static func visibleWebArea(app: AXUIElement, window f: CGRect) -> AXUIElement? {
        guard f != .infinite, f.width > 100, f.height > 150 else { return nil }
        for py in [0.55, 0.7, 0.4] {
            var hit: AXUIElement?
            let pt = CGPoint(x: f.midX, y: f.minY + f.height * py)
            guard AXUIElementCopyElementAtPosition(app, Float(pt.x), Float(pt.y), &hit) == .success, var e = hit else { continue }
            for _ in 0..<60 {
                if string(e, kAXRoleAttribute) == "AXWebArea" { return e }
                guard let parent = attr(e, kAXParentAttribute) else { break }
                e = parent as! AXUIElement
            }
        }
        return nil
    }

    /// When the hit test can't be used (another app covers the window):
    /// the page whose title is the window's title, i.e. the active tab.
    static func titledWebArea(in win: AXUIElement) -> AXUIElement? {
        let wt = string(win, kAXTitleAttribute)
        guard !wt.isEmpty else { return nil }
        var level: [AXUIElement] = [win], found: [AXUIElement] = []
        for _ in 0..<9 {
            var next: [AXUIElement] = []
            for e in level {
                if string(e, kAXRoleAttribute) == "AXWebArea" { found.append(e); continue }
                if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] { next.append(contentsOf: kids) }
            }
            if next.isEmpty { break }
            level = next
        }
        return found.first { let t = string($0, kAXTitleAttribute); return !t.isEmpty && wt.hasPrefix(t) }
    }

    static func items(limit: Int = 400, budget: TimeInterval = 1.0) -> [Item] {
        guard let app = frontApp() else { return [] }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.25)
        wakeWebTree(root)
        let window = (attr(root, kAXFocusedWindowAttribute) as! AXUIElement?)
            ?? (attr(root, kAXMainWindowAttribute) as! AXUIElement?)
        guard let win = window else { return [] }
        let winFrame = frame(win) ?? .infinite
        // Only what is on screen right now: rows scrolled out of view
        // cost tokens and lead the model to click things it can't see.
        let visible = Screen.bounds
        let deadline = Date().addingTimeInterval(budget)
        // Web page content first, the browser's own buttons and tabs after,
        // so "the first video" never matches a tab with the same title.
        var page: [Item] = [], chrome: [Item] = []
        // Start inside the web page when there is one: Chrome's own toolbar
        // and tabs come first in the tree, and on a big page the time ran
        // out before any product or Add button was reached.
        var queue: [(AXUIElement, Bool)] = [(win, false)]
        if let web = visibleWebArea(app: root, window: winFrame) ?? titledWebArea(in: win) ?? webArea(in: win) { queue = [(web, true), (win, false)] }
        var seen = Set<UInt>()
        var visited = 0
        while !queue.isEmpty, page.count + chrome.count < limit, Date() < deadline, visited < 6000 {
            let (e, inPage) = queue.removeFirst()
            let key = UInt(CFHash(e))   // stable per element (pid + element id)
            if seen.contains(key) { continue }
            seen.insert(key)
            visited += 1
            let role = string(e, kAXRoleAttribute)
            let nowInPage = inPage || role == "AXWebArea"
            if actionable.contains(role), let f = frame(e), f.width > 2, f.height > 2,
               f.intersects(winFrame), f.intersects(visible) {
                let l = label(e, role: role)
                if !l.isEmpty || role == "AXTextField" || role == "AXSearchField" || role == "AXTextArea" {
                    let it = Item(element: e, role: role, label: String(l.prefix(80)), frame: f, inPage: nowInPage)
                    if nowInPage { page.append(it) } else { chrome.append(it) }
                }
            }
            if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] {
                queue.append(contentsOf: kids.map { ($0, nowInPage) })
            }
        }
        // Plain text that only repeats a nearby link's name adds nothing.
        // Reading order: top to bottom, then left to right.
        page.sort { a, b in
            let ra = Int(a.frame.midY / 18), rb = Int(b.frame.midY / 18)
            return ra != rb ? ra < rb : a.frame.minX < b.frame.minX
        }
        let linkNames = Set(page.filter { $0.role != "AXStaticText" }.map { norm($0.label) })
        page = page.filter { $0.role != "AXStaticText" || !linkNames.contains(norm($0.label)) }
        return Array((page + chrome.prefix(page.isEmpty ? 60 : 10)).prefix(160))
    }

    /// Addresses of the links on the visible page, in reading order.
    static func links(containing filter: String) -> [(String, String)] {
        var out: [(String, String)] = []
        var seen = Set<String>()
        for it in items(limit: 400, budget: 1.2) where it.inPage && it.role == "AXLink" {
            guard let u = attr(it.element, "AXURL") else { continue }
            let url = (u as? URL)?.absoluteString ?? "\(u)"
            if !filter.isEmpty && !url.lowercased().contains(filter.lowercased()) { continue }
            if seen.insert(url).inserted { out.append((it.label, url)) }
        }
        return out
    }

    /// A cheap fingerprint of the visible page: names and positions of its items.
    static func pageSignature() -> Int {
        var h = Hasher()
        for it in items(limit: 160, budget: 0.2) where it.inPage {
            h.combine(it.label); h.combine(Int(it.frame.minX)); h.combine(Int(it.frame.minY))
        }
        return h.finalize()
    }

    static let browsers: Set<String> = ["com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser",
                                        "com.brave.Browser", "com.microsoft.edgemac", "org.mozilla.firefox",
                                        "com.google.Chrome.canary", "com.vivaldi.Vivaldi", "com.operasoftware.Opera"]
    /// Title of the front window (a browser shows the page title there).
    static var frontWindowTitle: String {
        guard let pid = frontApp()?.processIdentifier else { return "" }
        let app = AXUIElementCreateApplication(pid)
        guard let w = attr(app, kAXFocusedWindowAttribute) else { return "" }
        return string(w as! AXUIElement, kAXTitleAttribute)
    }

    static var frontIsBrowser: Bool { browsers.contains(frontApp()?.bundleIdentifier ?? "") }

    /// The text the model reads in `look`: one line per element, numbered.
    static func describe(_ items: [Item], screen: CGRect) -> String {
        items.enumerated().map { i, it in
            let x = Int((it.center.x - screen.minX) / screen.width * 1000)
            let y = Int((it.center.y - screen.minY) / screen.height * 1000)
            let short = it.role.replacingOccurrences(of: "AX", with: "").lowercased()
            return "#\(i) \(it.inPage ? "" : "browser-")\(short) \"\(it.label)\" @\(x),\(y)"
        }.joined(separator: "\n")
    }

    static func norm(_ s: String) -> String {
        s.lowercased().folding(options: [.diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Best element for a spoken name: exact, then starts with, then contains.
    static func find(_ target: String, in items: [Item]) -> Item? {
        let t = norm(target)
        guard !t.isEmpty else { return nil }
        func score(_ it: Item) -> Int {
            let l = norm(it.label)
            guard !l.isEmpty else { return 0 }
            var s = 0
            if l == t { s = 100 } else if l.hasPrefix(t) { s = 70 } else if l.contains(t) { s = 50 }
            else if t.contains(l), l.count >= 3 { s = 30 } else { return 0 }
            if ["AXButton", "AXLink", "AXMenuItem", "AXTab", "AXSearchField", "AXTextField"].contains(it.role) { s += 10 }
            if it.role == "AXStaticText" { s -= 5 }
            if it.inPage { s += 5 }
            return s
        }
        return items.map { ($0, score($0)) }.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
    }

    /// Press (or focus, for a field) an element. Falls back to a real click.
    /// Shows Aivanta's pixel cursor flying to a point (global, top-left).
    static func show(_ p: CGPoint, _ label: String) {
        let short = label.count > 28 ? String(label.prefix(27)) + "…" : label
        DispatchQueue.main.async { CursorOverlay.shared.fly(to: p, label: short) }
    }

    static func activate(_ it: Item) -> String {
        show(it.center, it.label)
        if it.isField {
            AXUIElementSetAttributeValue(it.element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            Input.click(it.center)
            return "focused \(it.role) \"\(it.label)\""
        }
        let before = frontIsBrowser ? pageSignature() : nil
        let r = AXUIElementPerformAction(it.element, kAXPressAction as CFString)
        if r == .success {
            // Web pages sometimes accept the accessibility press and do
            // nothing (Flipkart's Add buttons). If the page didn't change,
            // click it for real.
            if let b = before {
                usleep(450_000)
                if pageSignature() == b {
                    Input.click(it.center)
                    Trace.log("press_fallback_click", ["label": it.label])
                    return "clicked \"\(it.label)\" (the press alone did nothing)"
                }
            }
            return "pressed \"\(it.label)\""
        }
        Input.click(it.center)
        return "clicked \"\(it.label)\""
    }
}
