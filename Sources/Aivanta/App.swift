import AppKit
import AVFoundation
import Carbon
import Combine
import SwiftUI

@main
struct Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

/// A panel that floats over everything and never becomes key, so the app
/// you are working in keeps its focus while Aivanta acts.
final class PillPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?
    let controller = Controller()
    var panel: PillPanel!
    var status: NSStatusItem!
    var settings: NSWindow?
    var hotKey: EventHotKeyRef?
    var phaseWatch: AnyCancellable?
    var showWatch: AnyCancellable?
    var defaultsWatch: Any?
    var hotKeyCombo = ""
    var hideWork: DispatchWorkItem?
    var shownMode: CharacterMode?

    /// Where the character lives: always on screen, only while a session runs
    /// (the default, so the top of the screen stays free), or never.
    enum CharacterMode: String, CaseIterable { case always, talking, hidden
        var title: String {
            switch self {
            case .always: return "Always on screen"
            case .talking: return "Only while talking"
            case .hidden: return "Hidden (voice only)"
            }
        }
    }
    static let characterModeKey = "characterMode", originKey = "pillOrigin", hotKeyKey = "hotKey"
    var characterMode: CharacterMode {
        get { CharacterMode(rawValue: UserDefaults.standard.string(forKey: Self.characterModeKey) ?? "") ?? .talking }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Self.characterModeKey); updatePill(); makeMenu() }
    }

    /// Hotkeys the user can pick in Talking: (label, key code, Carbon modifiers).
    static let hotKeys: [(id: String, label: String, code: Int, mods: Int)] = [
        ("optSpace", "⌥ Space", kVK_Space, optionKey),
        ("ctrlOptSpace", "⌃ ⌥ Space", kVK_Space, controlKey | optionKey),
        ("shiftOptSpace", "⇧ ⌥ Space", kVK_Space, shiftKey | optionKey),
        ("cmdShiftSpace", "⌘ ⇧ Space", kVK_Space, cmdKey | shiftKey),
        ("optD", "⌥ D", kVK_ANSI_D, optionKey),
    ]
    static var hotKeyLabel: String {
        let id = UserDefaults.standard.string(forKey: hotKeyKey) ?? "optSpace"
        return hotKeys.first { $0.id == id }?.label ?? "⌥ Space"
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        migratePreferencesFromPreviousBundle()
        AppDelegate.shared = self
        Trace.log("app_start", ["version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
                                "ax": AX.trusted, "screen": Screen.canCapture])
        makeMainMenu()
        makePanel()
        CursorOverlay.shared.install()
        makeMenu()
        registerHotKey()
        askPermissions()
        startDevInbox()
        if !controller.hasKey { openSettings() }
        showWatch = controller.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.updatePill() }
        }
        defaultsWatch = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let id = UserDefaults.standard.string(forKey: Self.hotKeyKey) ?? "optSpace"
                if id != self.hotKeyCombo { self.registerHotKey() }
                if self.characterMode != self.shownMode { self.shownMode = self.characterMode; self.makeMenu() }
                self.updatePill()
            }
        }
        updatePill()
    }

    /// Keep the user's dashboard, voice, and hotkey settings when the new
    /// Aivanta bundle ID replaces the previous app identity.
    private func migratePreferencesFromPreviousBundle() {
        let oldID = "ai.wakeupmonster.dive"
        guard let newID = Bundle.main.bundleIdentifier, newID != oldID,
              UserDefaults.standard.persistentDomain(forName: newID) == nil,
              let previous = UserDefaults.standard.persistentDomain(forName: oldID) else { return }
        UserDefaults.standard.setPersistentDomain(previous, forName: newID)
    }

    func makePanel() {
        let host = NSHostingView(rootView: PillView(c: controller))
        let size = NSSize(width: 600, height: 90)
        panel = PillPanel(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Above the menu bar, so the notch can sit flush on the top edge.
        // Transparent parts of the panel let clicks through to the menu bar.
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        placePanel()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.placePanel() }
        }
    }

    /// Shows or hides the character for the chosen mode. While talking it
    /// stays 4 s after the last answer, then gets out of the way.
    func updatePill() {
        let busy = controller.on || controller.justDone || controller.phase == .error
        let show: Bool
        switch characterMode {
        case .always: show = true
        case .hidden: show = false
        case .talking: show = busy
        }
        if show {
            hideWork?.cancel(); hideWork = nil
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if panel.isVisible, hideWork == nil {
            let w = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hideWork = nil
                let still = self.controller.on || self.controller.justDone
                if self.characterMode == .hidden || !still { self.panel.orderOut(nil) }
            }
            hideWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + (characterMode == .hidden ? 0 : 4), execute: w)
        }
    }

    /// Dragging the character moves it anywhere; the spot is remembered.
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    func dragPanel(done: Bool) {
        let m = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (m, panel.frame.origin) }
        guard let s = dragStart else { return }
        let o = NSPoint(x: s.origin.x + m.x - s.mouse.x, y: s.origin.y + m.y - s.mouse.y)
        panel.setFrameOrigin(o)
        if done {
            dragStart = nil
            UserDefaults.standard.set([o.x, o.y], forKey: Self.originKey)
            homeCursor()
            Trace.log("pill_moved", ["x": Int(o.x), "y": Int(o.y)])
        }
    }

    @objc func resetPosition() {
        UserDefaults.standard.removeObject(forKey: Self.originKey)
        placePanel()
    }

    func homeCursor() {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        CursorOverlay.shared.home = CGPoint(x: panel.frame.minX + 300 + 2, y: top - (panel.frame.maxY - 26))
    }

    /// Top centre of the main display, floating just below the menu bar.
    func placePanel() {
        guard let screen = NSScreen.screens.first else { return }
        let f = screen.visibleFrame
        var o = NSPoint(x: f.midX - panel.frame.width / 2, y: f.maxY - panel.frame.height - 4)
        if let s = UserDefaults.standard.array(forKey: Self.originKey) as? [Double], s.count == 2 {
            let saved = NSPoint(x: s[0], y: s[1])
            // Only if the character would still be on a screen.
            let char = NSRect(x: saved.x + 270, y: saved.y, width: 80, height: 90)
            if NSScreen.screens.contains(where: { $0.frame.intersects(char) }) { o = saved }
        }
        panel.setFrameOrigin(o)
        // The character's screen, in global top-left points: the pixel cursor starts here.
        homeCursor()
    }

    /// Menu bar apps get no Edit menu, so ⌘V, ⌘C, ⌘X and ⌘A did nothing in
    /// the key field. This menu is never shown but routes those shortcuts.
    func makeMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Aivanta", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    func makeMenu() {
        if status == nil {
            status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            status.button?.image = AivantaMenuIcon.image
            status.button?.toolTip = "Aivanta"
            phaseWatch = controller.$phase.sink { [weak self] p in
                self?.status.button?.image = AivantaMenuIcon.image
            }
        }
        let m = NSMenu()
        m.addItem(withTitle: "Talk / Stop  (\(Self.hotKeyLabel))", action: #selector(toggle), keyEquivalent: "")
        m.addItem(.separator())
        let head = NSMenuItem(title: "Character", action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        for (i, mode) in CharacterMode.allCases.enumerated() {
            let it = NSMenuItem(title: "   " + mode.title, action: #selector(pickMode(_:)), keyEquivalent: "")
            it.tag = i
            it.state = mode == characterMode ? .on : .off
            m.addItem(it)
        }
        m.addItem(withTitle: "   Put it back at the top", action: #selector(resetPosition), keyEquivalent: "")
        m.addItem(.separator())
        m.addItem(withTitle: "Open Aivanta…", action: #selector(openSettings), keyEquivalent: ",")
        m.addItem(withTitle: "Show trace log", action: #selector(showLog), keyEquivalent: "")
        m.addItem(.separator())
        m.addItem(withTitle: "Quit Aivanta", action: #selector(quit), keyEquivalent: "q")
        for i in m.items { i.target = self }
        status.menu = m
    }

    @objc func toggle() { controller.toggle() }
    @objc func pickMode(_ sender: NSMenuItem) { characterMode = CharacterMode.allCases[sender.tag] }
    @objc func showLog() { NSWorkspace.shared.activateFileViewerSelecting([Trace.file]) }
    @objc func quit() { controller.stop(); NSApp.terminate(nil) }

    @objc func openSettings() {
        if settings == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Aivanta"
            w.titleVisibility = .hidden
            w.appearance = NSAppearance(named: .darkAqua)
            w.titlebarAppearsTransparent = true
            w.backgroundColor = NSColor(srgbRed: 0.035, green: 0.055, blue: 0.09, alpha: 1)
            w.contentView = NSHostingView(rootView: DashboardView(c: controller))
            w.isReleasedWhenClosed = false
            w.center()
            settings = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    func askPermissions() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { ok in Trace.log("mic_permission", ["granted": ok]) }
        }
        if !AX.trusted {
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        if !Screen.canCapture { CGRequestScreenCaptureAccess() }
    }

    /// ⌥Space starts or stops a voice session from any app.
    private var handlerInstalled = false
    func registerHotKey() {
        if !handlerInstalled { handlerInstalled = true; installHotKeyHandler() }
        registerCombo()
    }

    private func installHotKeyHandler() {
        var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let when = Date()
            DispatchQueue.main.async {
                guard let c = AppDelegate.shared?.controller else { return }
                down ? c.hotDown(at: when) : c.hotUp(at: when)
            }
            return noErr
        }, 2, &specs, nil, nil)
    }

    private func registerCombo() {
        let id = EventHotKeyID(signature: OSType(0x4D444956), id: 1) // "MDIV"
        if let old = hotKey { UnregisterEventHotKey(old); hotKey = nil }
        let pick = UserDefaults.standard.string(forKey: Self.hotKeyKey) ?? "optSpace"
        let k = Self.hotKeys.first { $0.id == pick } ?? Self.hotKeys[0]
        hotKeyCombo = k.id
        let status = RegisterEventHotKey(UInt32(k.code), UInt32(k.mods), id, GetApplicationEventTarget(), 0, &hotKey)
        Trace.log("hotkey", ["registered": status == noErr, "keys": k.label])
        if self.status != nil { makeMenu() }
    }

    /// Development only, off unless turned on with
    /// `defaults write com.aivanta.desktop devInbox -bool true`:
    /// a line written to ~/Library/Application Support/Aivanta/inbox.txt
    /// is sent as a typed request, so tasks can be tested without speaking.
    func startDevInbox() {
        guard UserDefaults.standard.bool(forKey: "devInbox") else { return }
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Aivanta")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        let inbox = dir.appendingPathComponent("inbox.txt")
        Trace.log("dev_inbox_on")
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let text = try? String(contentsOf: inbox, encoding: .utf8),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            try? FileManager.default.removeItem(at: inbox)
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            Task { @MainActor in
                guard let c = self?.controller else { return }
                switch line {
                case "!down": c.hotDown()
                case "!up": c.hotUp()
                case "!toggle": c.toggle()
                case "!tap":
                    let t = Date()
                    c.hotDown(at: t)
                    c.hotUp(at: t.addingTimeInterval(0.12))
                case "!stop": c.stop()
                case "!shots": DevShots.pill()
                case "!snap": Task { await DevShots.snap() }
                case _ where line.hasPrefix("!tool "):
                    // dev: !tool NAME {json args}
                    let rest = line.dropFirst(6)
                    let name = String(rest.prefix { $0 != " " })
                    let json = rest.dropFirst(name.count).trimmingCharacters(in: .whitespaces)
                    let args = (try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]) ?? [:]
                    Task {
                        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
                        let r = await Tools.run(name, args)
                        Trace.log("dev_tool", ["name": name, "front": front, "result": String(r.text.prefix(6000))])
                    }
                case _ where line.hasPrefix("!type "):
                    // dev: type text into the front app, no model involved
                    let text = String(line.dropFirst(6))
                    Task { let r = await Tools.run("type_text", ["text": text]); Trace.log("dev_type", ["text": text, "result": r.text]) }
                case _ where line.hasPrefix("!open "):
                    let name = String(line.dropFirst(6))
                    Task { let r = await Tools.run("open_app", ["name": name]); Trace.log("dev_open", ["result": r.text]) }
                case _ where line.hasPrefix("!voice "):
                    // dev: play a voice sample the way the dashboard does
                    VoicePreview.shared.play(voice: String(line.dropFirst(7)), skin: c.skin, name: c.callMe)
                case "!dash": self?.openSettings()
                case _ where line.hasPrefix("!fly "):
                    let n = line.split(separator: " ").compactMap { Double($0) }
                    if n.count == 2 { CursorOverlay.shared.fly(to: CGPoint(x: n[0], y: n[1]), label: "Subscribe") }
                default: c.isTest = true; c.typed(line)
                }
            }
        }
    }
}
