import AppKit
import SwiftUI

/// Development only (dev inbox): pictures for checking the design.
@MainActor
enum DevShots {
    static let dir = Trace.dir.appendingPathComponent("shots", isDirectory: true)

    /// Renders the pill in every state to PNGs.
    static func pill() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cases: [(String, (Controller) -> Void)] = [
            ("off", { _ in }),
            ("listening", { $0.phase = .listening; $0.micOpen = true; $0.level = 0.45 }),
            ("heard", { $0.phase = .listening; $0.micOpen = true; $0.level = 0.3; $0.heard = "YouTube pe rajat dot ships search karo" }),
            ("working", { $0.phase = .working; $0.action = "Searching YouTube for rajat.ships"; $0.heard = "YouTube pe rajat dot ships search karo" }),
            ("speaking", { $0.phase = .speaking; $0.said = "Ho gaya, search kar diya."; $0.heard = "YouTube pe rajat dot ships search karo" }),
            ("handsfree", { $0.phase = .listening; $0.mode = .handsFree; $0.micOpen = true; $0.level = 0.1 }),
            ("error", { $0.phase = .error; $0.problem = "Gemini refused the key. Check it in Settings." }),
            ("done", { $0.phase = .listening; $0.justDone = true; $0.said = "Ho gaya Sir, YouTube pe search kar diya." }),
            ("thinking", { $0.phase = .working; $0.action = "Thinking…"; $0.heard = "pehla video kholo" }),
        ]
        for (name, set) in cases {
            let c = Controller()
            set(c)
            let host = NSHostingView(rootView: PillView(c: c).background(Color(red: 0.93, green: 0.92, blue: 0.9)))
            host.frame = NSRect(x: 0, y: 0, width: 600, height: 90)
            let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.contentView = host
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("pill-\(name).png"))
            }
        }
        // the skins in each mood, side by side
        let moods: [BitView.Mood] = [.idle, .listening, .thinking, .speaking, .done, .error]
        let row = HStack(spacing: 18) {
            ForEach(Skin.allCases) { k in
                VStack(spacing: 10) {
                    ForEach(Array(moods.enumerated()), id: \.offset) { _, m in
                        if k == .bit { BitView(mood: m, level: 0.5, scale: 1.2) }
                        else if let art = ImageSkin.load(k) { ImageSkinView(art: art, skin: k, mood: m, level: 0.5, height: 110) }
                        else { SkinView(skin: k, mood: m, level: 0.5, cell: 3.2) }
                    }
                }
            }
        }.padding(16).background(Color(red: 0.93, green: 0.92, blue: 0.9))
        let sh = NSHostingView(rootView: row)
        sh.frame = NSRect(origin: .zero, size: sh.fittingSize)
        let sw = NSWindow(contentRect: sh.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        sw.contentView = sh
        sh.layoutSubtreeIfNeeded()
        if let rep = sh.bitmapImageRepForCachingDisplay(in: sh.bounds) {
            sh.cacheDisplay(in: sh.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("skins.png"))
        }
        let ctl = AppDelegate.shared?.controller ?? Controller()
        for page in DashboardView.Page.allCases {
            let host = NSHostingView(rootView: DashboardView(c: ctl, page: page))
            host.frame = NSRect(x: 0, y: 0, width: 940, height: 640)
            host.appearance = NSAppearance(named: .darkAqua)
            let w = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.contentView = host
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("page-\(page.rawValue.lowercased()).png"))
            }
        }
        Trace.log("dev_shots", ["dir": dir.path])
    }

    /// A real screenshot that includes Aivanta's own pill and cursor.
    static func snap() async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let jpg = await Screen.jpeg(maxWidth: 1600, quality: 0.8, includeSelf: true) {
            try? jpg.write(to: dir.appendingPathComponent("snap.jpg"))
            Trace.log("dev_snap")
        }
    }
}
