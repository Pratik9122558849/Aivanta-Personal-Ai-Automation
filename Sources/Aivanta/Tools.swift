import AppKit

/// What the voice model can do. Each tool is one fast, direct step.
enum Tools {
    private static var screenshotPID: pid_t?
    private static var screenshotAt = Date.distantPast
    private static var screenshotBounds = CGRect.zero
    private static var screenshotDimensions = CGSize.zero
    private static var screenshotWindowTitle = ""

    static func obj(_ props: [String: [String: Any]], required: [String]) -> [String: Any] {
        ["type": "object", "properties": props, "required": required]
    }
    static let str: [String: Any] = ["type": "string"]

    static let declarations: [[String: Any]] = [
        ["name": "open_app",
         "description": "Open or switch to a Mac app by name (Chrome, Notes, Settings, WhatsApp...). If no such app exists it opens the matching website.",
         "parametersJsonSchema": obj(["name": str], required: ["name"])],
        ["name": "open_url",
         "description": "Open a web address in the browser. Use for any website. Optional browser: Chrome, Safari, Arc, Brave.",
         "parametersJsonSchema": obj(["url": str, "browser": str], required: ["url"])],
        ["name": "search",
         "description": "Search a site directly in one step: youtube, google, amazon, amazon fresh, flipkart, flipkart minutes, blinkit, zepto, flights (Google Flights, e.g. 'flights from Indore to Delhi tomorrow'), instagram, maps, wikipedia, github, reddit, x, linkedin, spotify, gmail, images, news, swiggy, zomato. Always use this instead of clicking a search box.",
         "parametersJsonSchema": obj(["site": str, "query": str, "browser": str], required: ["site", "query"])],
        ["name": "look",
         "description": "See the screen: returns a numbered list of the front window's buttons, links and fields with positions on a 0-1000 grid. A screenshot comes along only when the list is thin or picture is true. Call it only when you need to find something on the screen.",
         "parametersJsonSchema": obj(["picture": ["type": "boolean"]], required: [])],
        ["name": "list_folder",
         "description": "List the names and sizes of files and folders in a local folder. path may be absolute; omit it to list the user's home folder. The Trash folder is ~/.Trash. Read-only.",
         "parametersJsonSchema": obj(["path": str], required: [])],
        ["name": "find_files",
         "description": "Search local file and folder names recursively. query is a name fragment; root is an absolute folder path (default the user's home folder; use / to search the whole Mac). limit is at most 100. Read-only. If macOS blocks protected folders, ask the user to enable Aivanta under Settings > Full Disk Access.",
         "parametersJsonSchema": obj(["query": str, "root": str, "limit": ["type": "integer"]], required: ["query"])],
        ["name": "read_file",
         "description": "Read a local UTF-8 text file or PDF by absolute path. Text is limited to 1 MB and output to 30,000 characters. For other file types use open_file. Read-only.",
         "parametersJsonSchema": obj(["path": str], required: ["path"])],
        ["name": "open_file",
         "description": "Open a local file or folder in its default Mac app. Use ~/.Trash to open the Trash in Finder. This opens but does not modify or delete anything.",
         "parametersJsonSchema": obj(["path": str], required: ["path"])],
        ["name": "stop_listening",
         "description": "Turn the microphone off and end the session. Use when the user says to stop listening, be quiet, go to sleep, bye, 'bas', 'ruko', 'ab mat suno', or that they are talking to someone else.",
         "parametersJsonSchema": obj([:], required: [])],
        ["name": "vault_login",
         "description": "Use whenever the user asks to sign in to a website. site is a saved entry name or the website/domain. action open only opens the website. action login uses a matching saved Keychain login; if none exists, Aivanta opens the site and shows a native secure popup for the user to enter and save username/password, then fills the clearly labeled fields. Never ask for credentials in chat, never use type_text for credentials, and never reveal or log secrets. The tool never returns secrets.",
         "parametersJsonSchema": obj(["site": str, "action": str, "browser": str], required: ["site"])],
        ["name": "click",
         "description": "Click a button, link, tab, menu or field in the front window, by its visible name (\"Subscribe\", \"Compose\") or by number from the last look (\"#12\").",
         "parametersJsonSchema": obj(["target": str, "double": ["type": "boolean"]], required: ["target"])],
        ["name": "click_at",
         "description": "Click a point from the latest look. By default x and y are screenshot pixels from the image's top-left. Set space to screen_grid only when using an element position printed by look (0-1000 grid). A recent screenshot from the current frontmost app is required. Prefer click by accessible name or #number.",
         "parametersJsonSchema": obj(["x": ["type": "number"], "y": ["type": "number"], "space": ["type": "string", "enum": ["screenshot_pixels", "screen_grid"]], "double": ["type": "boolean"]], required: ["x", "y"])],
        ["name": "mark_at",
         "description": "Preview a target location without clicking or typing. Uses the same coordinates as click_at: screenshot pixels from the latest look by default, or set space to screen_grid for a 0-1000 element position. A bright crosshair stays on screen for five seconds so the user can check the location.",
         "parametersJsonSchema": obj(["x": ["type": "number"], "y": ["type": "number"], "space": ["type": "string", "enum": ["screenshot_pixels", "screen_grid"]]], required: ["x", "y"])],
        ["name": "circle_at",
         "description": "Draw a bright circle around an on-screen target without clicking or changing anything. First call look with picture true. x and y are screenshot pixels from that screenshot, unless space is screen_grid for coordinates from the accessibility list. radius is in screen points (default 44; range 18 to 140). label is optional.",
         "parametersJsonSchema": obj(["x": ["type": "number"], "y": ["type": "number"], "space": ["type": "string", "enum": ["screenshot_pixels", "screen_grid"]], "radius": ["type": "number"], "label": str], required: ["x", "y"])],
        ["name": "draw_on_screen",
         "description": "Sketch temporary annotations over the screen without clicking, typing, or changing the underlying app. First call look with picture true. Pass one or more strokes; each has shape freehand, line, rectangle, circle, arrow or text, points in screenshot pixels unless space is screen_grid, optional text, color cyan/red/yellow/white/green and width 1-16. For shape circle, points are center and a point on its edge. Drawings disappear after about 20 seconds.",
         "parametersJsonSchema": obj(["space": ["type": "string", "enum": ["screenshot_pixels", "screen_grid"]], "strokes": ["type": "array", "items": obj(["shape": ["type": "string", "enum": ["freehand", "line", "rectangle", "circle", "arrow", "text"]], "points": ["type": "array", "items": obj(["x": ["type": "number"], "y": ["type": "number"]], required: ["x", "y"])], "text": str, "color": ["type": "string", "enum": ["cyan", "red", "yellow", "white", "green"]], "width": ["type": "number"]], required: ["shape", "points"])]], required: ["strokes"])],
        ["name": "clear_annotations",
         "description": "Clear Aivanta's temporary circles, marks, and sketches from the screen. Does not click, type, or modify the app underneath.",
         "parametersJsonSchema": obj([:], required: [])],
        ["name": "task_memory",
         "description": "Save or resume a non-secret checkpoint for long or multi-step tasks. Use begin with objective and planned steps, progress after meaningful verified steps with completed and next, complete only after checking the final result, and resume only when the user asks to continue a matching paused task. Never include passwords, API keys, private messages, or credential values.",
         "parametersJsonSchema": obj(["action": ["type": "string", "enum": ["begin", "progress", "complete", "resume", "clear"]], "objective": str, "steps": ["type": "array", "items": str], "completed": ["type": "array", "items": str], "next": str, "summary": str], required: ["action"])],
        ["name": "type_text",
         "description": "Type text where the cursor is. Optional into: the name of a field to click first. submit true presses Return after.",
         "parametersJsonSchema": obj(["text": str, "into": str, "submit": ["type": "boolean"]], required: ["text"])],
        ["name": "press_keys",
         "description": "Press a key or shortcut, e.g. return, escape, cmd+t, cmd+w, cmd+l, space, down.",
         "parametersJsonSchema": obj(["keys": str], required: ["keys"])],
        ["name": "add_to_cart",
         "description": "Fast power move: adds several grocery or shopping items to the cart in one call (search, pick the matching product, press Add, + for quantity, check). Never orders or pays. store: flipkart minutes, flipkart, amazon, amazon fresh, blinkit, zepto. items: list of {name, qty}. qty is the number of packets (max 5): '12 eggs' is name '12 eggs' with qty 1; '2 packet milk' is qty 2.",
         "parametersJsonSchema": obj(["store": str, "items": ["type": "array", "items": obj(["name": str, "qty": ["type": "integer"]], required: ["name"])]], required: ["items"])],
        ["name": "copy_links",
         "description": "Fast power move: opens a page, waits for it, and copies the top N link addresses containing a filter to the clipboard. E.g. latest 3 reels: url https://www.instagram.com/<handle>/reels/, contains /reel/, count 3.",
         "parametersJsonSchema": obj(["url": str, "contains": str, "count": ["type": "integer"]], required: ["url"])],
        ["name": "gmail_draft",
         "description": "Fast power move: opens Gmail, presses Compose and types to, subject and body like a person; Gmail saves it as a draft. Never sent. Write {clipboard} in the body to insert what copy_links just copied (use it when both run in the same turn).",
         "parametersJsonSchema": obj(["to": str, "subject": str, "body": str], required: ["to", "body"])],
        ["name": "window",
         "description": "Move, size or minimize a window (the front app's, or app's). action: minimize, restore, minimize_all, full, left_half, right_half, top_half, bottom_half, top_left, top_right, bottom_left, bottom_right, left_third, middle_third, right_third, center. Use for split screen, half screen, corners, minimize, maximize.",
         "parametersJsonSchema": obj(["action": str, "app": str], required: ["action"])],
        ["name": "arrange_windows",
         "description": "Put up to 4 apps on screen at once, one per slot (e.g. the four corners, or left/right halves). Opens apps that are not open, opens a new window when the same app is listed twice or new_window is true, and opens a Chrome profile by name (profile). One call for the whole layout.",
         "parametersJsonSchema": obj(["windows": ["type": "array", "items": obj(["app": str, "slot": str, "profile": str, "new_window": ["type": "boolean"]], required: ["app", "slot"])]], required: ["windows"])],
        ["name": "system",
         "description": "Mac settings: volume (value 0-100), mute, unmute, dark_mode, light_mode, toggle_dark_mode, battery (read), lock_screen.",
         "parametersJsonSchema": obj(["action": str, "value": ["type": "integer"]], required: ["action"])],
        ["name": "youtube_comment",
         "description": "Fast power move: opens a YouTube channel's Nth latest video (index 1 = newest; Shorts if the channel has no long videos) and posts the comment, then checks it shows. Only when the user asked for that exact comment. channel: a handle like @Rajat_Ships, or the channel name.",
         "parametersJsonSchema": obj(["channel": str, "index": ["type": "integer"], "text": str], required: ["channel", "text"])],
        ["name": "read_page",
         "description": "Fast power move: opens a URL (optional) and returns the page's visible text in reading order, to read prices, times or results without a screenshot. For flights use https://www.google.com/travel/flights?q=one%20way%20flights%20from%20Indore%20to%20Delhi%20tomorrow",
         "parametersJsonSchema": obj(["url": str], required: [])],
        ["name": "read_links",
         "description": "Get the real web addresses of the links visible on the page, top to bottom, and copy them to the clipboard. Optional contains filters them, e.g. \"/reel/\" for Instagram reels, \"/watch\" for YouTube videos. Use it to copy or share links.",
         "parametersJsonSchema": obj(["contains": str], required: [])],
        ["name": "media",
         "description": "Control what is playing (YouTube in any browser, Spotify, Music...) like the keyboard's media keys, whatever window has focus: pause, play, play_pause, next, previous, mute, volume_up, volume_down. Always use this to pause, play or skip a video or song. Use pause / play (not play_pause) when the user says which: Aivanta then watches the screen and reports whether the video really stopped or started.",
         "parametersJsonSchema": obj(["action": ["type": "string", "enum": ["pause", "play", "play_pause", "next", "previous", "mute", "volume_up", "volume_down"]]], required: ["action"])],
        ["name": "scroll",
         "description": "Scroll the front window. direction up or down, amount in screens (default 1).",
         "parametersJsonSchema": obj(["direction": str, "amount": ["type": "number"]], required: ["direction"])],
    ]

    struct Result {
        var text: String
        var jpeg: Data? = nil
        var ok: Bool { !text.hasPrefix("error") }
    }

    /// When the last page or app was opened, so `look` waits for it to load.
    static var lastNavigation = Date.distantPast

    static func run(_ name: String, _ a: [String: Any]) async -> Result {
        if ["open_app", "open_url", "search", "gmail_draft", "youtube_comment"].contains(name) { lastNavigation = Date() }
        func s(_ k: String) -> String { (a[k] as? String) ?? (a[k].map { "\($0)" } ?? "") }
        func b(_ k: String) -> Bool { (a[k] as? Bool) ?? false }
        func n(_ k: String) -> Double? { (a[k] as? Double) ?? (a[k] as? Int).map(Double.init) }
        let needsAX: Set<String> = ["click", "click_at", "type_text", "press_keys", "scroll", "look", "add_to_cart", "copy_links", "read_page", "youtube_comment", "gmail_draft", "window", "arrange_windows", "vault_login"]
        if needsAX.contains(name) && !AX.trusted {
            return Result(text: "error: Aivanta needs Accessibility permission (System Settings > Privacy & Security > Accessibility). Tell the user.")
        }
        switch name {
        case "task_memory":
            switch s("action") {
            case "begin":
                return Result(text: TaskMemory.begin(objective: s("objective"), steps: a["steps"] as? [String] ?? []))
            case "progress":
                return Result(text: TaskMemory.progress(completed: a["completed"] as? [String] ?? [], next: s("next")))
            case "complete":
                return Result(text: TaskMemory.complete(summary: s("summary")))
            case "resume":
                return Result(text: TaskMemory.resume(matching: s("objective")))
            case "clear":
                return Result(text: TaskMemory.clear())
            default:
                return Result(text: "error: unknown task memory action")
            }
        case "vault_login":
            if s("action").lowercased() == "open" {
                if let entry = Vault.entry(named: s("site")) {
                    return Result(text: await Vault.open(entry, browser: s("browser")))
                }
                return Result(text: await Apps.openURL(s("site"), browser: s("browser")))
            }
            return Result(text: await Vault.loginOrPrompt(site: s("site"), browser: s("browser")))
        case "open_app":
            return Result(text: await Apps.open(s("name")))
        case "open_url":
            return Result(text: await Apps.openURL(s("url"), browser: s("browser")))
        case "search":
            return Result(text: await Apps.search(site: s("site"), query: s("query"), browser: s("browser")))
        case "look":
            return await look(picture: b("picture"))
        case "list_folder":
            return Result(text: LocalFiles.list(s("path")))
        case "find_files":
            return Result(text: LocalFiles.find(s("query"), root: s("root"), limit: Int(n("limit") ?? 40)))
        case "read_file":
            return Result(text: LocalFiles.read(s("path")))
        case "open_file":
            let path = s("path")
            return Result(text: await MainActor.run { LocalFiles.open(path) })
        case "stop_listening":
            return Result(text: "ok, the microphone turns off after your goodbye")
        case "click":
            return await MainActorHop.run { click(s("target"), double: b("double")) }
        case "click_at":
            guard let x = n("x"), let y = n("y") else { return Result(text: "error: x and y needed") }
            guard isCurrentScreenshotTarget() else { return Result(text: "error: the screenshot is missing, stale, or belongs to another app. Call look with picture true again before clicking.") }
            let p = point(x: x, y: y, space: s("space"))
            AX.show(p, "")
            Input.click(p, double: b("double"))
            screenshotPID = nil
            screenshotAt = .distantPast
            return Result(text: "clicked point \(Int(x)),\(Int(y)) in \(s("space").isEmpty ? "screenshot pixel" : s("space")) coordinates")
        case "mark_at":
            guard let x = n("x"), let y = n("y") else { return Result(text: "error: x and y needed") }
            guard isCurrentScreenshotTarget() else { return Result(text: "error: call look with picture true first, then mark a point from that screenshot.") }
            let p = point(x: x, y: y, space: s("space"))
            await MainActor.run { CursorOverlay.shared.mark(at: p, label: "TARGET · NO CLICK") }
            return Result(text: "marked point \(Int(x)),\(Int(y)) in \(s("space").isEmpty ? "screenshot pixel" : s("space")) coordinates for five seconds; no click or typing occurred")
        case "circle_at":
            guard let x = n("x"), let y = n("y") else { return Result(text: "error: x and y needed") }
            guard isCurrentScreenshotTarget() else { return Result(text: "error: call look with picture true first, then circle the target from that current screenshot") }
            let p = point(x: x, y: y, space: s("space"))
            let radius = CGFloat(n("radius") ?? 44)
            let label = s("label").isEmpty ? "HERE" : s("label")
            await MainActor.run { CursorOverlay.shared.circle(at: p, radius: radius, label: label) }
            return Result(text: "circled \(label) at \(Int(x)),\(Int(y)); no click or typing occurred")
        case "draw_on_screen":
            guard isCurrentScreenshotTarget() else { return Result(text: "error: call look with picture true first, then draw using coordinates from that current screenshot") }
            let space = s("space")
            let strokes = (a["strokes"] as? [[String: Any]] ?? []).prefix(40).compactMap { item -> (shape: String, points: [CGPoint], text: String, color: String, width: CGFloat)? in
                let shape = (item["shape"] as? String ?? "").lowercased()
                guard ["line", "rectangle", "circle", "arrow", "freehand", "text"].contains(shape) else { return nil }
                let points = ((item["points"] as? [[String: Any]]) ?? []).prefix(500).compactMap { point -> CGPoint? in
                    guard let x = (point["x"] as? Double) ?? (point["x"] as? Int).map(Double.init),
                          let y = (point["y"] as? Double) ?? (point["y"] as? Int).map(Double.init) else { return nil }
                    return self.point(x: x, y: y, space: space)
                }
                guard !points.isEmpty else { return nil }
                return (shape, points, item["text"] as? String ?? "", item["color"] as? String ?? "cyan",
                        CGFloat((item["width"] as? Double) ?? 4))
            }
            guard !strokes.isEmpty else { return Result(text: "error: provide at least one stroke with valid points") }
            await MainActor.run { CursorOverlay.shared.sketch(strokes) }
            return Result(text: "drew \(strokes.count) temporary screen annotation(s); no click or typing occurred")
        case "clear_annotations":
            await MainActor.run { CursorOverlay.shared.clearAnnotations() }
            return Result(text: "cleared Aivanta's temporary screen annotations")
        case "type_text":
            if !s("into").isEmpty {
                let r = click(s("into"), double: false)
                if !r.ok { return r }
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
            Input.type(s("text"))
            // Text that already ends in "=" has been worked out: a Return
            // would be a second "=", which repeats the last operation in
            // Calculator (it added the last number twice).
            let submit = b("submit") && !s("text").hasSuffix("=")
            if submit { usleep(40_000); _ = Input.press("return") }
            return Result(text: "typed \(s("text").count) characters" + (submit ? " and pressed return" : ""))
        case "add_to_cart":
            let raw = (a["items"] as? [[String: Any]]) ?? []
            let items = raw.compactMap { d -> (String, Int)? in
                guard let n = d["name"] as? String, !n.isEmpty else { return nil }
                return (n, max(1, (d["qty"] as? Int) ?? Int((d["qty"] as? Double) ?? 1)))
            }
            guard !items.isEmpty else { return Result(text: "error: no items") }
            return Result(text: await Macros.addToCart(store: s("store").isEmpty ? "flipkart minutes" : s("store"), items: items))
        case "copy_links":
            return Result(text: await Macros.copyLinks(url: s("url"), contains: s("contains"), count: Int(n("count") ?? 3)))
        case "window":
            return Result(text: await WindowTools.place(app: s("app"), action: s("action").lowercased()))
        case "arrange_windows":
            let raw = (a["windows"] as? [[String: Any]]) ?? []
            let items = raw.prefix(6).map { d in
                (app: (d["app"] as? String) ?? "", slot: ((d["slot"] as? String) ?? "full").lowercased(),
                 profile: d["profile"] as? String, newWindow: (d["new_window"] as? Bool) ?? false)
            }.filter { !$0.app.isEmpty }
            return Result(text: await WindowTools.arrange(items))
        case "system":
            return Result(text: SystemTools.act(s("action").lowercased(), value: n("value").map { Int($0) }))
        case "youtube_comment":
            return Result(text: await Macros.youtubeComment(channel: s("channel"), index: Int(n("index") ?? 1), text: s("text")))
        case "gmail_draft":
            return Result(text: await Macros.gmailDraft(to: s("to"), subject: s("subject"), body: s("body")))
        case "read_page":
            return Result(text: await Macros.readPage(url: s("url")))
        case "read_links":
            // Just opened the page: wait until its links stop changing.
            var ls: [(String, String)] = []
            let stop = Date().addingTimeInterval(max(0.6, 4 - Date().timeIntervalSince(lastNavigation)))
            var previous = -1
            repeat {
                ls = await MainActorHop.run { AX.links(containing: s("contains")) }
                if !ls.isEmpty && ls.count == previous { break }
                previous = ls.count
                try? await Task.sleep(nanoseconds: 350_000_000)
            } while Date() < stop
            if !ls.isEmpty {
                let text = ls.prefix(30).map(\.1).joined(separator: "\n")
                await MainActorHop.run {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
            }
            if ls.isEmpty { return Result(text: "no matching links visible; scroll or open the right page first") }
            return Result(text: "Copied to the clipboard:\n" + ls.prefix(30).enumerated().map { "\($0.offset + 1). \($0.element.1)  (\($0.element.0.prefix(50)))" }.joined(separator: "\n"))
        case "media":
            let act = s("action")
            if act == "pause" || act == "play" { return Result(text: await Motion.mediaVerified(play: act == "play")) }
            if let err = Input.media(act) { return Result(text: "error: \(err)") }
            return Result(text: "sent \(act) to what is playing")
        case "press_keys":
            if let err = Input.press(s("keys")) { return Result(text: "error: \(err)") }
            return Result(text: "pressed \(s("keys"))")
        case "scroll":
            let screens = n("amount") ?? 1
            let lines = Int(screens * 15) * (s("direction").lowercased().hasPrefix("u") ? -1 : 1)
            Input.scroll(lines: lines)
            return Result(text: "scrolled \(s("direction"))")
        default:
            return Result(text: "error: unknown tool \(name)")
        }
    }

    static func click(_ target: String, double: Bool) -> Result {
        let t = target.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("#"), let i = Int(t.dropFirst()), i >= 0, i < AX.lastItems.count {
            let it = AX.lastItems[i]
            if double { AX.show(it.center, it.label); Input.click(it.center, double: true); return Result(text: "double-clicked \"\(it.label)\"") }
            return Result(text: AX.activate(it))
        }
        let items = AX.items()
        guard let it = AX.find(t, in: items) else {
            AX.lastItems = items
            let names = items.prefix(40).map { "\"\($0.label)\"" }.filter { $0 != "\"\"" }.joined(separator: ", ")
            return Result(text: "error: nothing called \"\(t)\" in the front window. Visible: \(names). Call look to see the screen.")
        }
        if double { AX.show(it.center, it.label); Input.click(it.center, double: true); return Result(text: "double-clicked \"\(it.label)\"") }
        return Result(text: AX.activate(it))
    }

    static func look(picture: Bool) async -> Result {
        // Just opened something: wait until the window stops changing.
        // Web pages: until their content count holds (0.8-3.5 s).
        // Native apps: their accessibility list is ready almost at once.
        let since = Date().timeIntervalSince(lastNavigation)
        var items: [AX.Item] = []
        if since < 3.5 {
            if since < 0.5 { try? await Task.sleep(nanoseconds: UInt64((0.5 - since) * 1e9)) }
            var previous = -1
            let stop = lastNavigation.addingTimeInterval(3.5)
            while Date() < stop {
                items = await MainActorHop.run { AX.items() }
                // In a browser only the page counts: Chrome's own buttons are
                // there long before the page has loaded.
                let browser = AX.frontIsBrowser
                let count = browser ? items.filter(\.inPage).count : items.count
                if count > 3 && count == previous && (!browser || Date().timeIntervalSince(lastNavigation) > 0.8) { break }
                previous = count
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
            Trace.log("look_waited", ["ms": Int(Date().timeIntervalSince(lastNavigation) * 1000), "items": items.count,
                                      "page_items": items.filter(\.inPage).count])
        } else {
            items = await MainActorHop.run { AX.items() }
        }
        AX.lastItems = items
        let app = NSWorkspace.shared.frontmostApplication?.localizedName ?? "unknown"
        // A screenshot costs far more than the list. Send one only when the
        // list is thin (images, canvases, video) or the model asked for it.
        let named = items.filter { !$0.label.isEmpty }.count
        let sendPicture = picture || named < 12
        let image = sendPicture ? await Screen.jpeg(maxWidth: 1024, quality: 0.5) : nil
        let imageSize: CGSize = image.flatMap { NSBitmapImageRep(data: $0).map { CGSize(width: CGFloat($0.pixelsWide), height: CGFloat($0.pixelsHigh)) } }
            ?? .zero
        let text = "Front app: \(app). Elements (number, kind, name, position on 0-1000 grid). Page content comes first; browser- items are the browser's own tabs and buttons."
            + (image != nil ? " Screenshot is \(Int(imageSize.width))×\(Int(imageSize.height)) pixels; click_at uses pixel coordinates from its top-left." : " No screenshot attached: call look with picture true if you need to see images or layout.")
            + "\n" + (items.isEmpty ? "(no accessible elements; use the screenshot)" : AX.describe(items, screen: Screen.bounds))
        if image != nil {
            screenshotPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
            screenshotAt = Date()
            screenshotBounds = Screen.bounds
            screenshotDimensions = imageSize
            screenshotWindowTitle = focusedWindowTitle() ?? ""
        } else {
            screenshotPID = nil
            screenshotAt = .distantPast
            screenshotBounds = .zero
            screenshotDimensions = .zero
            screenshotWindowTitle = ""
        }
        return Result(text: text, jpeg: image)
    }

    private static func isCurrentScreenshotTarget() -> Bool {
        guard let screenshotPID, Date().timeIntervalSince(screenshotAt) < 25,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == screenshotPID,
              Screen.bounds == screenshotBounds,
              focusedWindowTitle() == screenshotWindowTitle else { return false }
        return true
    }

    private static func focusedWindowTitle() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = AX.attr(root, kAXFocusedWindowAttribute) as! AXUIElement? else { return nil }
        return AX.string(window, kAXTitleAttribute)
    }

    private static func point(x: Double, y: Double, space: String) -> CGPoint {
        if space == "screen_grid" {
            let bounds = screenshotBounds
            let gx = min(max(x, 0), 1000) / 1000
            let gy = min(max(y, 0), 1000) / 1000
            return CGPoint(x: bounds.minX + CGFloat(gx) * bounds.width, y: bounds.minY + CGFloat(gy) * bounds.height)
        }
        let bounds = screenshotBounds
        let dims = screenshotDimensions
        let width = Double(dims.width), height = Double(dims.height)
        let px = min(max(x, 0), max(width - 1, 0))
        let py = min(max(y, 0), max(height - 1, 0))
        return CGPoint(x: bounds.minX + CGFloat(px / max(width, 1)) * bounds.width,
                       y: bounds.minY + CGFloat(py / max(height, 1)) * bounds.height)
    }
}

/// Accessibility calls are safest on one thread.
enum MainActorHop {
    static func run<T>(_ body: @escaping () -> T) async -> T {
        await withCheckedContinuation { c in DispatchQueue.main.async { c.resume(returning: body()) } }
    }
}
