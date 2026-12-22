import AppKit

/// Opening things directly: one step, no clicking through menus.
enum Apps {
    static let aliases: [String: String] = [
        "chrome": "Google Chrome", "google chrome": "Google Chrome", "settings": "System Settings",
        "system preferences": "System Settings", "preferences": "System Settings", "vscode": "Visual Studio Code",
        "vs code": "Visual Studio Code", "code": "Visual Studio Code", "whatsapp": "WhatsApp", "notes": "Notes",
        "terminal": "Terminal", "finder": "Finder", "mail": "Mail", "calendar": "Calendar", "music": "Music",
        "app store": "App Store", "photos": "Photos", "messages": "Messages", "facetime": "FaceTime",
        "calculator": "Calculator", "safari": "Safari", "slack": "Slack", "spotify": "Spotify", "zoom": "zoom.us",
        "figma": "Figma", "notion": "Notion", "telegram": "Telegram", "arc": "Arc", "brave": "Brave Browser",
        "edge": "Microsoft Edge", "firefox": "Firefox", "textedit": "TextEdit", "preview": "Preview",
        "activity monitor": "Activity Monitor", "claude": "Claude", "chatgpt": "ChatGPT", "xcode": "Xcode",
    ]

    /// Sites people name like apps. "open YouTube" opens the site.
    static let sites: [String: String] = [
        "youtube": "https://www.youtube.com", "gmail": "https://mail.google.com", "google": "https://www.google.com",
        "instagram": "https://www.instagram.com", "insta": "https://www.instagram.com",
        "facebook": "https://www.facebook.com", "linkedin": "https://www.linkedin.com", "twitter": "https://x.com",
        "x": "https://x.com", "netflix": "https://www.netflix.com", "amazon": "https://www.amazon.in",
        "flipkart": "https://www.flipkart.com", "github": "https://github.com", "reddit": "https://www.reddit.com",
        "google drive": "https://drive.google.com", "drive": "https://drive.google.com",
        "google docs": "https://docs.google.com", "google sheets": "https://sheets.google.com",
        "sheets": "https://sheets.google.com", "google calendar": "https://calendar.google.com",
        "google meet": "https://meet.google.com", "maps": "https://maps.google.com", "google maps": "https://maps.google.com",
        "hotstar": "https://www.hotstar.com", "zomato": "https://www.zomato.com", "swiggy": "https://www.swiggy.com",
        "wikipedia": "https://www.wikipedia.org", "perplexity": "https://www.perplexity.ai",
        "flipkart minutes": "https://www.flipkart.com/grocery-supermart-store?marketplace=HYPERLOCAL",
        "flipkart minutes cart": "https://www.flipkart.com/viewcart?marketplace=HYPERLOCAL",
        "flipkart cart": "https://www.flipkart.com/viewcart", "amazon cart": "https://www.amazon.in/gp/cart/view.html",
        "chatgpt": "https://chatgpt.com", "google flights": "https://www.google.com/travel/flights",
    ]

    static let searchURLs: [String: String] = [
        "youtube": "https://www.youtube.com/results?search_query=%@",
        "google": "https://www.google.com/search?q=%@",
        "amazon": "https://www.amazon.in/s?k=%@",
        "flipkart": "https://www.flipkart.com/search?q=%@",
        "flipkart minutes": "https://www.flipkart.com/search?q=%@&marketplace=HYPERLOCAL",
        "minutes": "https://www.flipkart.com/search?q=%@&marketplace=HYPERLOCAL",
        "amazon fresh": "https://www.amazon.in/s?k=%@&i=nowstore",
        "blinkit": "https://blinkit.com/s/?q=%@",
        "zepto": "https://www.zeptonow.com/search?query=%@",
        "google flights": "https://www.google.com/travel/flights?q=%@",
        "flights": "https://www.google.com/travel/flights?q=%@",
        "instagram": "https://www.instagram.com/explore/search/keyword/?q=%@",
        "maps": "https://www.google.com/maps/search/%@",
        "wikipedia": "https://en.wikipedia.org/w/index.php?search=%@",
        "github": "https://github.com/search?q=%@",
        "reddit": "https://www.reddit.com/search/?q=%@",
        "twitter": "https://x.com/search?q=%@", "x": "https://x.com/search?q=%@",
        "linkedin": "https://www.linkedin.com/search/results/all/?keywords=%@",
        "spotify": "https://open.spotify.com/search/%@",
        "gmail": "https://mail.google.com/mail/u/0/#search/%@",
        "images": "https://www.google.com/search?tbm=isch&q=%@",
        "news": "https://news.google.com/search?q=%@",
        "swiggy": "https://www.swiggy.com/search?query=%@",
        "zomato": "https://www.zomato.com/search?q=%@",
    ]

    static let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                          NSHomeDirectory() + "/Applications", "/Applications/Utilities"]

    static func findApp(_ name: String) -> URL? {
        let want = aliases[name.lowercased()] ?? name
        let key = AX.norm(want)
        var best: (URL, Int)?
        for dir in folders {
            guard let list = try? FileManager.default.contentsOfDirectory(atPath: dir) else { continue }
            for f in list where f.hasSuffix(".app") {
                let n = AX.norm(String(f.dropLast(4)))
                let s = n == key ? 100 : n.hasPrefix(key) ? 70 : n.contains(key) ? 40 : 0
                if s > (best?.1 ?? 0) { best = (URL(fileURLWithPath: dir).appendingPathComponent(f), s) }
            }
        }
        return best?.0
    }

    static func browserURL(_ name: String?) -> URL? {
        guard let n = name, !n.isEmpty else { return nil }
        return findApp(n)
    }

    /// Opens an app, or the website if no such app is installed.
    static func open(_ name: String) async -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if let url = findApp(n) {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            do {
                let app = try await NSWorkspace.shared.openApplication(at: url, configuration: cfg)
                // Keys typed before the window is ready get lost or garbled
                // (a just-launched Calculator read "2+2=" wrong): wait until
                // the app is in front with a focused window (at most 3 s).
                await waitReady(app)
                return "opened \(url.deletingPathExtension().lastPathComponent)"
            } catch { return "error: \(error.localizedDescription)" }
        }
        if let site = sites[n.lowercased()] { return await openURL(site, browser: nil) }
        return "error: no app called \(n) is installed. Use open_url for a website."
    }

    static func waitReady(_ app: NSRunningApplication) async {
        let start = Date()
        while Date().timeIntervalSince(start) < 3 {
            if app.isFinishedLaunching,
               NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
                let ax = AXUIElementCreateApplication(app.processIdentifier)
                var w: AnyObject?
                if AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &w) == .success, w != nil {
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    return
                }
            }
            try? await Task.sleep(nanoseconds: 80_000_000)
        }
        Trace.log("app_not_ready", ["app": app.localizedName ?? "?"])
    }

    static func openURL(_ raw: String, browser: String?) async -> String {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if !s.contains("://") { s = "https://" + s }
        guard let url = URL(string: s) else { return "error: bad url \(raw)" }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        do {
            let app = browserURL(browser) ?? NSWorkspace.shared.urlForApplication(toOpen: url)
            if let app {
                _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: cfg)
                // A link opened from a background app leaves the browser
                // behind the window in front (macOS's cooperative
                // activation); opening the app itself brings it forward.
                _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: cfg)
            } else {
                _ = try await NSWorkspace.shared.open(url, configuration: cfg)
            }
            return "opened \(url.absoluteString)"
        } catch { return "error: \(error.localizedDescription)" }
    }

    static func search(site: String, query: String, browser: String?) async -> String {
        let key = site.lowercased().replacingOccurrences(of: ".com", with: "").replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))) ?? query
        let template = searchURLs[key] ?? "https://www.google.com/search?q=%@"
        let target = template.replacingOccurrences(of: "%@", with: searchURLs[key] == nil ? "\(q)+site:\(key)" : q)
        return await openURL(target, browser: browser)
    }
}
