import AppKit

/// Power moves: whole jobs done in code in one call, so the model doesn't
/// need a round trip (1-3 s) for every click. This is where Skydive-like
/// speed comes from.
enum Macros {
    // MARK: - Navigation in the current browser tab

    /// Opens `url` in the front browser's current tab (no pile of new tabs),
    /// or in a new tab when no browser is in front.
    /// Types an address in the browser's address bar and goes. Chrome
    /// completes a typed address with one it visited before (once it added
    /// an old message to a Gmail link): Forward Delete drops that guess.
    static func typeAddress(_ url: String) {
        Input.type(url)
        usleep(120_000)
        _ = Input.press("forwarddelete")
        usleep(30_000)
        _ = Input.press("return")
    }

    /// Searches with the site's own search box, the way a person does once
    /// the site is open. Returns false when the page has no search box.
    static func searchOnPage(_ query: String) async -> Bool {
        let items = await MainActorHop.run { AX.items(limit: 300, budget: 0.8) }
        let top = Screen.bounds.height * 0.3
        let fields = items.filter { $0.inPage && $0.isField && $0.frame.minY < top && $0.frame.width > 120 }
        guard let box = fields.first(where: { AX.norm($0.label).contains("search") }) ?? fields.first else { return false }
        await MainActorHop.run { Input.click(box.center) }
        usleep(150_000)
        _ = Input.press("cmd+a"); usleep(40_000)
        Input.type(query); usleep(80_000)
        _ = Input.press("return")
        Tools.lastNavigation = Date()
        Trace.log("site_search", ["query": query, "box": box.label])
        return true
    }

    /// The browser's address bar shows this site (by its name in the window title).
    static func onSite(_ word: String) -> Bool {
        AX.frontIsBrowser && AX.frontWindowTitle.lowercased().contains(word)
    }

    static func go(_ url: String) async {
        if AX.frontIsBrowser {
            _ = Input.press("cmd+l")
            usleep(60_000)
            typeAddress(url)
        } else {
            _ = await Apps.openURL(url, browser: "Google Chrome")
        }
        Tools.lastNavigation = Date()
    }

    /// Waits until the page shows at least `want` items matching `ok`
    /// (or the time runs out). Returns the last items read.
    static func settle(timeout: Double = 5, min want: Int = 1, _ ok: @escaping (AX.Item) -> Bool) async -> [AX.Item] {
        let stop = Date().addingTimeInterval(timeout)
        try? await Task.sleep(nanoseconds: 350_000_000)
        var items: [AX.Item] = []
        repeat {
            items = await MainActorHop.run { AX.items(limit: 400, budget: 0.8) }
            if items.filter(ok).count >= want { return items }
            try? await Task.sleep(nanoseconds: 250_000_000)
        } while Date() < stop
        return items
    }

    static func words(_ s: String) -> [String] {
        AX.norm(s).split(separator: " ").map(String.init).filter { $0.count > 1 }
    }

    // MARK: - add_to_cart

    struct Seen {
        var items: [AX.Item]
        var cardAdd: AX.Item?
        var cardQtyItem: AX.Item?
        var cardQty: Int? { cardQtyItem.flatMap { Int($0.label.trimmingCharacters(in: .whitespaces)) } }
        /// pack rows of an open side panel ("200 ml", "1 L"): their height
        /// on screen is right, their x is not (Chrome reports the panel where
        /// it was before it slid in)
        var panelRows: [AX.Item]
        var panelOpen: Bool { !panelRows.isEmpty }
    }

    static let packPattern = #"^\d+(\.\d+)?\s*(ml|l|ltr|litre|g|gm|kg|units?|pcs|pieces|pack)$"#

    /// Reads the screen: what the product's card shows (Add, or "− n +"),
    /// and whether a pack-size side panel is open on the right.
    static func see(card: CGRect) async -> Seen {
        let items = await MainActorHop.run { AX.items(limit: 400, budget: 0.9) }
        let page = items.filter(\.inPage)
        func small(_ it: AX.Item) -> Int? {
            let t = it.label.trimmingCharacters(in: .whitespaces)
            guard let n = Int(t), n >= 1, n <= 50, it.frame.width < 60 else { return nil }
            return n
        }
        let right = Screen.bounds.minX + Screen.bounds.width * 0.84
        let rows = page.filter { it in
            it.frame.minX > right && it.frame.minY > Screen.bounds.minY + Screen.bounds.height * 0.18
                && it.label.lowercased().range(of: packPattern, options: .regularExpression) != nil
        }.sorted { $0.center.y < $1.center.y }
        let cardAdd = page.filter { card.contains($0.center) && isAdd($0) }.first
        // the quantity is a number inside the pink "− n +" stepper; other
        // numbers on the card (the "+ 🪙2" coins offer) are not
        var cardQty: AX.Item? = nil
        if cardAdd == nil {
            // the stepper sits on the right half of the card's button row
            let nums = page.filter { card.contains($0.center) && small($0) != nil && $0.center.x > card.minX + card.width * 0.45 }
            cardQty = nums.max { $0.center.x < $1.center.x }
        }
        return Seen(items: items, cardAdd: cardAdd, cardQtyItem: cardQty, panelRows: rows)
    }

    static func isPink(_ px: [UInt8], _ i: Int) -> Bool {
        let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
        return r > 150 && g < 120 && b > 60 && r - g > 80
    }

    /// True when pink stepper pixels sit left and right of a point.
    static func pinkAround(_ p: CGPoint, _ shot: (px: [UInt8], w: Int, h: Int)) -> Bool {
        let b = Screen.bounds
        let ix = Int((p.x - b.minX) / b.width * CGFloat(shot.w)), iy = Int((p.y - b.minY) / b.height * CGFloat(shot.h))
        let reach = Int(CGFloat(shot.w) * 0.04)
        var left = 0, right = 0
        for yy in max(0, iy - 24)...min(shot.h - 1, iy + 24) {
            for xx in max(0, ix - reach)...min(shot.w - 1, ix + reach) where isPink(shot.px, (yy * shot.w + xx) * 4) {
                if xx < ix - 3 { left += 1 } else if xx > ix + 3 { right += 1 }
            }
        }
        return left >= 3 && right >= 3
    }

    /// Finds the pink/red "Add" button on one row of the right side of the
    /// screen by its colour, since the accessibility tree misplaces it.
    static func addButtonOnRow(y: CGFloat) async -> CGPoint? {
        guard let (px, w, h) = await Screen.pixels() else { return nil }
        let b = Screen.bounds
        let iy = Int((y - b.minY) / b.height * CGFloat(h))
        var xs: [Int] = []
        for yy in max(0, iy - 12)...min(h - 1, iy + 12) {
            for xx in Int(Double(w) * 0.72)..<w {
                let i = (yy * w + xx) * 4
                let r = Int(px[i]), g = Int(px[i + 1]), bl = Int(px[i + 2])
                if r > 150 && g < 120 && bl > 60 && r - g > 80 { xs.append(xx) }
            }
        }
        guard xs.count >= 8 else { return nil }
        xs.sort()
        let mid = xs[xs.count / 2]
        return CGPoint(x: b.minX + CGFloat(mid) / CGFloat(w) * b.width, y: y)
    }

    /// Closes a side panel: Escape, and if it is still there, a click on
    /// the dimmed left margin (outside every product card).
    static func closePanel(card: CGRect) async {
        _ = Input.press("escape")
        try? await Task.sleep(nanoseconds: 600_000_000)
        if await see(card: card).panelOpen {
            let off = CGPoint(x: Screen.bounds.minX + Screen.bounds.width * 0.05, y: Screen.bounds.minY + Screen.bounds.height * 0.6)
            await MainActorHop.run { Input.click(off) }
            try? await Task.sleep(nanoseconds: 700_000_000)
        }
    }

    static func firstInt(_ s: String) -> Int {
        Int(s.components(separatedBy: CharacterSet.decimalDigits.inverted).first { !$0.isEmpty } ?? "") ?? 0
    }

    static func rowText(_ items: [AX.Item], _ a: AX.Item) -> String {
        items.filter { abs($0.center.y - a.center.y) < 24 && $0.center.x < a.center.x && !isAdd($0) }
            .map(\.label).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    static func packSize(_ items: [AX.Item], _ a: AX.Item) -> Int? {
        let t = rowText(items, a).lowercased()
        // "6 Units", "12 units", "500 ml": the number before units / pcs / ml / g
        if let r = t.range(of: #"(\d+)\s*(units?|pcs|pieces|ml|g|kg|l)\b"#, options: .regularExpression) {
            return Int(t[r].components(separatedBy: CharacterSet.decimalDigits.inverted).first { !$0.isEmpty } ?? "")
        }
        return nil
    }

    static let stores: [String: String] = [
        "flipkart minutes": "https://www.flipkart.com/search?q=%@&marketplace=HYPERLOCAL",
        "minutes": "https://www.flipkart.com/search?q=%@&marketplace=HYPERLOCAL",
        "flipkart": "https://www.flipkart.com/search?q=%@",
        "amazon": "https://www.amazon.in/s?k=%@",
        "amazon fresh": "https://www.amazon.in/s?k=%@&i=nowstore",
        "blinkit": "https://blinkit.com/s/?q=%@",
        "zepto": "https://www.zeptonow.com/search?query=%@",
    ]

    static func siteWord(_ store: String) -> String {
        let s = store.lowercased()
        if s.contains("flipkart") || s.contains("minutes") { return "flipkart" }
        if s.contains("amazon") { return "amazon" }
        if s.contains("blinkit") { return "blinkit" }
        if s.contains("zepto") { return "zepto" }
        return s
    }

    static func isAdd(_ it: AX.Item) -> Bool {
        let l = AX.norm(it.label)
        return l == "add" || l == "add to cart" || l == "add to basket" || l == "add item"
    }

    static func isPlus(_ it: AX.Item) -> Bool {
        let l = it.label.trimmingCharacters(in: .whitespaces).lowercased()
        return l == "+" || l.hasPrefix("increase") || l == "add one more" || l == "increment"
    }

    static func cartCount(_ items: [AX.Item]) -> Int? {
        for it in items where AX.norm(it.label).hasPrefix("cart") {
            if let n = Int(AX.norm(it.label).split(separator: " ").first(where: { Int($0) != nil }) ?? "") { return n }
        }
        return nil
    }

    /// For each item: search, pick the product whose name matches best, press
    /// its Add (the Add closest below it), press + for the quantity, check.
    static func addToCart(store: String, items: [(String, Int)]) async -> String {
        let template = stores[store.lowercased()] ?? stores["flipkart minutes"]!
        var report: [String] = []
        var usedSearch = false, badgeSeen = false
        for (query, asked) in items {
            let qty = min(max(1, asked), 5)   // never more than 5 packs of one thing
            let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            let site = siteWord(store)
            // Open the shop by its address once; after that use its own search box.
            var searched = false
            if onSite(site) && (usedSearch || !store.lowercased().contains("minutes") || AX.frontWindowTitle.lowercased().contains("minutes")) {
                searched = await searchOnPage(query)
            }
            if searched {
                usedSearch = true
                try? await Task.sleep(nanoseconds: 900_000_000)   // the suggestions close, results load
            } else {
                await go(template.replacingOccurrences(of: "%@", with: q))
                usedSearch = true
            }
            let want = words(query)
            // wait for this search's own results, not the previous page's
            let page = await settle(timeout: 6) { it in
                it.inPage && it.role == "AXLink" && !want.filter(Set(words(it.label)).contains).isEmpty
            }
            // products: page links whose name shares words with the request
            // The shop draws every card with "Add" first and switches the ones
            // already in the cart to "− 1 +" a moment later. Acting before
            // that once clicked "−" and removed an item. So wait for the cart
            // badge, then for the page to stop changing.
            if !badgeSeen { _ = await settle(timeout: 3) { cartCount([$0]) != nil }; badgeSeen = true }
            try? await Task.sleep(nanoseconds: 600_000_000)
            let listed: [(AX.Item, Int)] = page.filter { $0.inPage && $0.role == "AXLink" }
                .map { ($0, want.filter(Set(words($0.label)).contains).count) }
                .filter { $0.1 > 0 }
            // Look at the screen: keep only products whose name is really
            // drawn where the page says (a hidden list once put "Green
            // Capsicum" on top of a Green Chilli card).
            let drawn = await ScreenText.lines()
            var products: [(AX.Item, Int)] = []
            for p in listed {
                let mine = Set(words(p.0.label).filter { $0.count >= 3 })
                let area = p.0.frame.insetBy(dx: -30, dy: -20)
                let seen = drawn.contains { line in
                    let lw = Set(words(line.0))
                    return line.1.intersects(area) && !mine.intersection(lw).isEmpty && want.contains(where: lw.contains)
                }
                if seen || drawn.isEmpty { products.append(p) }
            }
            if products.count < listed.count {
                Trace.log("cart_not_drawn", ["query": query, "kept": products.count, "listed": listed.count])
            }
            let adds = page.filter { $0.inPage && isAdd($0) }
            guard !adds.isEmpty else { report.append("\(query): not found (no Add buttons)"); continue }
            // best product: most matching words, then the first on the page
            let best = products.max { a, b in a.1 != b.1 ? a.1 < b.1 : a.0.frame.minY > b.0.frame.minY }?.0
            // its Add: same column, below the name, nearest
            func distance(_ a: AX.Item, to p: AX.Item) -> CGFloat {
                let dx = abs(a.frame.midX - p.frame.midX), dy = a.frame.midY - p.frame.midY
                return dy < -40 ? 9_999 : dx * 1.5 + abs(dy)
            }
            // Nothing matching the request: say so rather than adding a
            // different product (it once put grapes in for blueberries).
            guard let best else { report.append("\(query): not available on \(store) (no matching product)"); continue }
            let add = adds.min { distance($0, to: best) < distance($1, to: best) }!
            let name = best.label
            // See → act → see again. Nothing is reported as added unless the
            // product's own card shows "− n +" on screen afterwards.
            let asked = Int(query.components(separatedBy: CharacterSet.decimalDigits.inverted).first { !$0.isEmpty } ?? "")
            // the product's card: its column (about 15% of the screen wide), from its name down
            let colW = max(best.frame.width + 20, Screen.bounds.width * 0.15)
            var card = CGRect(x: best.frame.minX - 15, y: best.frame.maxY - 10, width: colW, height: 110)
            var nameAt = best.frame
            _ = add
            var steps: [String] = []
            var qtyOnCard: Int? = nil
            var chosen = ""
            var cardPresses = 0, closeTries = 0
            var pressedInPanel = false
            // the size the card shows ("1 L ⌄") is the one to pick in the panel
            let cardSize = page.filter { $0.inPage && abs($0.center.x - best.center.x) < colW
                && $0.frame.maxY <= best.frame.minY + 4 && $0.frame.minY > best.frame.minY - 40
                && $0.label.lowercased().range(of: packPattern, options: .regularExpression) != nil }.first?.label
            Trace.log("cart_card", ["query": query, "product": name, "rect": "\(Int(card.minX)),\(Int(card.minY)) \(Int(card.width))x\(Int(card.height))"])
            for _ in 0..<7 {
                let st = await see(card: card)
                Trace.log("cart_see", ["add": st.cardAdd.map { "\(Int($0.center.x)),\(Int($0.center.y))" } ?? "-",
                                       "qty": st.cardQty ?? 0,
                                       "nums": st.items.filter { $0.inPage && card.contains($0.center) && Int($0.label) != nil }.map { "\($0.label)@\(Int($0.center.x)),\(Int($0.center.y))" }.joined(separator: " "),
                                       "panel": st.panelRows.map(\.label).joined(separator: "/")])
                if st.panelOpen {
                    if pressedInPanel {
                        // already picked a pack for this Add: only close it
                        await closePanel(card: card); if closeTries >= 2 { break }; closeTries += 1; continue
                    }
                    var row = st.panelRows[0]
                    if let n = asked {
                        row = st.panelRows.min { abs(firstInt($0.label) - n) < abs(firstInt($1.label) - n) } ?? row
                    } else if let cs = cardSize, let m = st.panelRows.first(where: { AX.norm($0.label) == AX.norm(cs) }) {
                        row = m
                    }
                    chosen = row.label
                    guard let p = await addButtonOnRow(y: row.center.y) else {
                        steps.append("panel open but its Add for \(row.label) not found on screen")
                        _ = Input.press("escape"); try? await Task.sleep(nanoseconds: 500_000_000); break
                    }
                    steps.append("picked \(row.label) in the side panel")
                    pressedInPanel = true
                    await MainActorHop.run { AX.show(p, "Add"); Input.click(p) }
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    await closePanel(card: card)   // then check the card itself
                    continue
                }
                if let q = st.cardQty { qtyOnCard = q; break }
                guard let a = st.cardAdd, cardPresses < 2 else { break }
                // look once more right before pressing: same Add, same place,
                // and no number beside it (a "− n +" there means: in the cart)
                try? await Task.sleep(nanoseconds: 500_000_000)
                let again = await see(card: card)
                let numberNear = again.items.contains { $0.inPage && Int($0.label.trimmingCharacters(in: .whitespaces)) != nil
                    && abs($0.center.y - a.center.y) < 45 && abs($0.center.x - a.center.x) < 70 && $0.frame.width < 60 }
                // and the product itself has not moved (a banner loading above
                // once pushed the cards down and the press hit the next card)
                let nameNow = again.items.filter { $0.inPage && $0.role == "AXLink" && $0.label == name }
                    .min { hypot($0.frame.minX - nameAt.minX, $0.frame.minY - nameAt.minY) < hypot($1.frame.minX - nameAt.minX, $1.frame.minY - nameAt.minY) }
                if let nn = nameNow, hypot(nn.frame.minX - nameAt.minX, nn.frame.minY - nameAt.minY) > 4 {
                    nameAt = nn.frame
                    card = CGRect(x: nn.frame.minX - 15, y: nn.frame.maxY - 10, width: colW, height: 110)
                    steps.append("waited: the page moved"); continue
                }
                guard nameNow != nil, let a2 = again.cardAdd, hypot(a2.center.x - a.center.x, a2.center.y - a.center.y) < 6, !numberNear, !again.panelOpen else {
                    steps.append("waited: the card changed"); continue
                }
                cardPresses += 1; pressedInPanel = false
                steps.append("pressed Add")
                await MainActorHop.run { AX.show(a.center, "Add"); Input.click(a.center) }
                try? await Task.sleep(nanoseconds: 1_100_000_000)
            }
            // more packets: press + and check the number really went up
            if var q = qtyOnCard, qty > q {
                for _ in q..<qty {
                    let st = await see(card: card)
                    guard let num = st.cardQtyItem else { break }
                    let plus = st.items.filter { card.contains($0.center) && isPlus($0) }.first?.center
                        ?? CGPoint(x: num.frame.maxX + max(14, num.frame.height * 1.2), y: num.center.y)
                    await MainActorHop.run { AX.show(plus, "+"); Input.click(plus) }
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    if await see(card: card).panelOpen { await closePanel(card: card) }
                    // look again a moment later: a shop can show 2, then put it
                    // back to 1 (a limit per customer), and the page may jump
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    var after = await see(card: card)
                    if after.cardQtyItem == nil {
                        await MainActorHop.run { Input.scroll(lines: -60) }
                        try? await Task.sleep(nanoseconds: 800_000_000)
                        after = await see(card: card)
                    }
                    guard let n = after.cardQty, n > q else {
                        steps.append("pressed + but the shop kept it at \(after.cardQty ?? q) (probably a limit per order)"); break
                    }
                    q = n
                }
                qtyOnCard = q
            }
            // let the shop save the change before leaving the page (leaving at
            // once lost a "+" press: the card said 2, the cart kept 1)
            if !steps.isEmpty || qty > 1 { try? await Task.sleep(nanoseconds: 1_000_000_000) }
            let what = "\"\(name.prefix(50))\"" + (chosen.isEmpty ? "" : " [\(chosen.prefix(24))]")
            if let q = qtyOnCard {
                report.append("\(query): ✓ SEEN ON SCREEN: \(what) shows quantity \(q) in the cart" + (q < qty ? " (asked \(qty): \(steps.last ?? "could not add more"))" : ""))
            } else {
                report.append("\(query): ✗ NOT ADDED: \(what) still shows Add after trying (\(steps.joined(separator: ", ")))")
            }
            Trace.log("cart_item", ["query": query, "qty": qtyOnCard ?? 0, "steps": steps.joined(separator: "; ")])
        }
        // Final proof: read the cart page itself.
        if store.lowercased().contains("minutes") {
            var cart = await readPage(url: "https://www.flipkart.com/viewcart?marketplace=HYPERLOCAL", wait: 5)
            // the list runs below the screen: scroll and read the rest too
            await MainActorHop.run { Input.scroll(lines: 12) }
            try? await Task.sleep(nanoseconds: 700_000_000)
            cart += " | " + (await readPage(url: nil))
            await MainActorHop.run { Input.scroll(lines: -40) }
            let lines = cart.components(separatedBy: " | ")
            let start = lines.firstIndex { $0.lowercased().hasPrefix("your cart") } ?? 0
            let end = lines.firstIndex { $0.lowercased().contains("continue shopping") } ?? min(lines.count, start + 60)
            // each item with the quantity shown beside it (the number right after its details)
            let skip = ["xtrasaver", "or pay", "drag_icon", "side_popup", "place order", "view price details", "you will save"]
            var body: [String] = []
            var seenNames = Set<String>()
            for l in lines[start..<max(start, end)] {
                let t = l.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("₹") || skip.contains(where: { t.lowercased().hasPrefix($0) }) { continue }
                if let n = Int(t) { if n < 50, let last = body.last, !last.contains(" ×") { body[body.count - 1] += " ×\(n)" }; continue }
                if t.count > 2 {
                    if seenNames.contains(t) && t.count > 12 { body.append("·dup"); continue }   // read twice across the scroll
                    seenNames.insert(t); body.append(t)
                }
            }
            body.removeAll { $0 == "·dup" }
            report.append("CART PAGE NOW SHOWS: " + body.prefix(50).joined(separator: ", ") + " (nothing ordered)")
        }
        return report.joined(separator: "\n")
    }

    // MARK: - copy_links

    static func copyLinks(url: String, contains: String, count: Int) async -> String {
        await go(url)
        _ = await settle(timeout: 6, min: count) { it in
            it.role == "AXLink" && (contains.isEmpty || ((AX.attr(it.element, "AXURL") as? URL)?.absoluteString.contains(contains) ?? false))
        }
        let ls = await MainActorHop.run { AX.links(containing: contains) }
        let top = Array(ls.prefix(max(1, count))).map(\.1)
        guard !top.isEmpty else { return "no links found on \(url)" }
        await MainActorHop.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(top.joined(separator: "\n"), forType: .string)
        }
        return "copied \(top.count) links:\n" + top.joined(separator: "\n")
    }

    // MARK: - gmail_draft

    static func gmailDraft(to: String, subject: String, body: String) async -> String {
        // {clipboard} is whatever copy_links just copied (the links).
        let clip = await MainActorHop.run { NSPasteboard.general.string(forType: .string) ?? "" }
        let body = body.replacingOccurrences(of: "{clipboard}", with: clip)
            .replacingOccurrences(of: "%0A", with: "\n").replacingOccurrences(of: "%0a", with: "\n")
        func label(_ it: AX.Item) -> String { AX.norm(it.label) }
        // Like a person: open Gmail (unless it is already open), press Compose.
        if !onSite("gmail") {
            if AX.frontIsBrowser { _ = Input.press("cmd+t"); usleep(300_000); typeAddress("https://mail.google.com/mail/u/0/#inbox") }
            else { _ = await Apps.openURL("https://mail.google.com/mail/u/0/#inbox", browser: "Google Chrome") }
            Tools.lastNavigation = Date()
        }
        let inbox = await settle(timeout: 8) { $0.inPage && label($0) == "compose" }
        guard let compose = inbox.first(where: { $0.inPage && label($0) == "compose" }) else {
            return "✗ NOT DONE: Gmail did not show its Compose button (not signed in, or still loading). Nothing was written or sent."
        }
        await MainActorHop.run { AX.show(compose.center, "Compose"); Input.click(compose.center) }
        // The new message window: To has the cursor.
        let form = await settle(timeout: 5) { $0.inPage && label($0) == "subject" }
        guard let subj = form.first(where: { $0.inPage && label($0) == "subject" }) else {
            return "✗ NOT DONE: pressed Compose but the new message window did not open. Nothing was sent."
        }
        let toBox = form.filter { $0.inPage && $0.isField && (label($0).hasPrefix("to") || label($0).contains("recipient")) }
            .min { abs($0.frame.minY - subj.frame.minY) < abs($1.frame.minY - subj.frame.minY) }
        if let t = toBox { await MainActorHop.run { Input.click(t.center) }; usleep(150_000) }
        // A comma turns the address into a chip as typed, without picking a suggestion.
        Input.type(to + ","); usleep(250_000)
        await MainActorHop.run { Input.click(subj.center) }; usleep(150_000)
        Input.type(subject); usleep(100_000)
        // The message box: by its name, or Tab from Subject (Tab never sends).
        let now = await MainActorHop.run { AX.items(limit: 400, budget: 1.0) }
        if let msg = (now + form).first(where: { $0.inPage && ($0.role == "AXTextArea" || label($0).contains("message body") || label($0) == "body") }) {
            await MainActorHop.run { Input.click(CGPoint(x: msg.frame.minX + 20, y: msg.frame.minY + 14)) }
        } else {
            _ = Input.press("tab")
        }
        usleep(200_000)
        for (n, line) in body.components(separatedBy: "\n").enumerated() {
            if n > 0 { _ = Input.press("return"); usleep(50_000) }   // plain Return: a new line, never Send
            if !line.isEmpty { Input.type(line); usleep(50_000) }
        }
        // Gmail's own word that it kept it.
        let saved = await settle(timeout: 7) { let l = label($0); return l == "draft saved" || l == "saved" || l.hasPrefix("draft saved") }
        if saved.contains(where: { let l = label($0); return l == "draft saved" || l == "saved" || l.hasPrefix("draft saved") }) {
            return "✓ SEEN ON SCREEN: Gmail shows \"Draft saved\" for the mail to \(to), subject \"\(subject)\" (not sent; the message window is left open)"
        }
        return "✗ NOT CONFIRMED: the mail to \(to) is written in Gmail but \"Draft saved\" did not show yet (not sent)"
    }

    // MARK: - youtube_comment

    /// Opens a channel's Nth latest video (or Short) and posts a comment,
    /// then checks the comment shows under the video.
    static func youtubeComment(channel: String, index: Int, text: String) async -> String {
        let n = max(1, index)
        var handle = channel.trimmingCharacters(in: .whitespaces)
        if !handle.hasPrefix("@") && !handle.contains("youtube.com") {
            // find the channel: the channels-only search, first result's address
            let q = handle.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? handle
            await go("https://www.youtube.com/results?search_query=\(q)&sp=EgIQAg%3D%3D")
            _ = await settle(timeout: 6) { $0.inPage && $0.role == "AXLink" && ((AX.attr($0.element, "AXURL") as? URL)?.absoluteString.contains("/@") ?? false) }
            let chans = await MainActorHop.run { AX.links(containing: "/@") }
            guard let first = chans.first(where: { !$0.1.contains("/videos") && !$0.1.contains("/shorts") }) ?? chans.first else {
                return "✗ NOT DONE: no YouTube channel found for \"\(channel)\""
            }
            handle = first.1
        }
        let base = handle.contains("youtube.com") ? handle : "https://www.youtube.com/\(handle)"
        let root = base.components(separatedBy: "?").first!.replacingOccurrences(of: "/featured", with: "")
        var videos: [(String, String)] = []
        for tab in ["/videos", "/shorts"] {
            await go(root + tab)
            _ = await settle(timeout: 6) { $0.inPage && $0.role == "AXLink" && ((AX.attr($0.element, "AXURL") as? URL)?.absoluteString.contains(tab == "/videos" ? "watch?v=" : "/shorts/") ?? false) }
            videos = await MainActorHop.run { AX.links(containing: tab == "/videos" ? "watch?v=" : "/shorts/") }
            if videos.count >= n { break }
        }
        guard videos.count >= n else { return "✗ NOT DONE: the channel shows only \(videos.count) videos" }
        let (title, url) = videos[n - 1]
        await go(url)
        let isShort = url.contains("/shorts/")
        Trace.log("yt_video", ["n": n, "title": title, "url": url])
        if isShort {
            let page = await settle(timeout: 6) { let l = AX.norm($0.label); return $0.inPage && (l.contains("comments") || l == "comment") && $0.role == "AXButton" }
            if let b = page.first(where: { let l = AX.norm($0.label); return $0.inPage && (l.contains("comments") || l == "comment") && $0.role == "AXButton" }) {
                await MainActorHop.run { Input.click(b.center) }
            }
        } else {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            _ = Input.press("k")   // pause while commenting
            await MainActorHop.run { Input.scroll(lines: 6) }
        }
        // the comment box
        var box: AX.Item?
        for _ in 0..<3 {
            let items = await settle(timeout: 4) { $0.inPage && AX.norm($0.label).hasPrefix("add a comment") }
            box = items.first { $0.inPage && AX.norm($0.label).hasPrefix("add a comment") }
            if box != nil { break }
            await MainActorHop.run { Input.scroll(lines: 4) }
        }
        guard let box else { return "✗ NOT DONE: opened \"\(title.prefix(60))\" but its comment box did not show (comments may be off). Nothing posted." }
        await MainActorHop.run { AX.show(box.center, "comment"); Input.click(box.center) }
        try? await Task.sleep(nanoseconds: 500_000_000)
        Input.type(text); usleep(200_000)
        let ready = await settle(timeout: 3) { $0.inPage && $0.role == "AXButton" && AX.norm($0.label) == "comment" }
        guard let send = ready.first(where: { $0.inPage && $0.role == "AXButton" && AX.norm($0.label) == "comment" }) else {
            return "✗ NOT DONE: typed the comment on \"\(title.prefix(60))\" but found no Comment button. Not posted."
        }
        await MainActorHop.run { Input.click(send.center) }
        let key = AX.norm(text)
        let after = await settle(timeout: 6) { $0.inPage && AX.norm($0.label) == key && $0.role != "AXTextArea" && !$0.isField }
        if after.contains(where: { $0.inPage && AX.norm($0.label) == key && !$0.isField }) {
            return "✓ SEEN ON SCREEN: the comment \"\(text)\" shows under video \(n), \"\(title.prefix(70))\""
        }
        return "✗ NOT CONFIRMED: pressed Comment on \"\(title.prefix(60))\" but the comment does not show yet"
    }

    // MARK: - read_page

    /// The page's visible words in reading order, for reading prices,
    /// times or results without a screenshot.
    static func readPage(url: String?, wait: Double = 5) async -> String {
        if let u = url, !u.isEmpty {
            await go(u)
            _ = await settle(timeout: wait, min: 25) { $0.inPage }
        }
        // Results often arrive after the page shell ("Fetching results"):
        // wait until the text stops changing (at most ~9 s more).
        var items = await MainActorHop.run { AX.items(limit: 400, budget: 1.2) }
        var last = items.filter(\.inPage).map(\.label).joined(separator: "|")
        let stop = Date().addingTimeInterval(9)
        while Date() < stop {
            try? await Task.sleep(nanoseconds: 900_000_000)
            items = await MainActorHop.run { AX.items(limit: 400, budget: 1.2) }
            let now = items.filter(\.inPage).map(\.label).joined(separator: "|")
            let loading = now.lowercased().contains("fetching") || now.lowercased().contains("loading")
            if now == last && !loading { break }
            last = now
        }
        let lines = items.filter { $0.inPage && !$0.label.isEmpty }.map(\.label)
        var out: [String] = []
        for l in lines where out.last != l { out.append(l) }
        // Flights: only the lines about flights (times, prices, airlines,
        // stops). A shorter result is read faster by the model.
        if (url ?? "").contains("travel/flights") || out.contains(where: { $0.lowercased().contains("departing flights") }) {
            let keep = out.filter { l in
                let x = l.lowercased()
                return x.contains("₹") || x.contains(" am") || x.contains(" pm") || x.contains("stop") || x.contains("hr ")
                    || x.contains("indigo") || x.contains("air india") || x.contains("akasa") || x.contains("spicejet")
                    || x.contains("cheapest") || x.contains("best") || x.contains("departing")
            }
            return keep.prefix(70).joined(separator: " | ")
        }
        return out.prefix(160).joined(separator: " | ")
    }
}
