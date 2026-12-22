import AppKit
import Speech

/// Runs a voice session: microphone, Gemini Live, tools, and what the pill shows.
@MainActor
final class Controller: ObservableObject {
    enum Phase: String { case off, connecting, listening, working, speaking, error }

    @Published var phase: Phase = .off
    @Published var heard = ""
    @Published var said = ""
    @Published var action = ""
    @Published var level: Float = 0
    @Published var problem: String?
    /// Just finished a request: Bit smiles and says the answer for 3 s.
    @Published var justDone = false
    private var doneWork: DispatchWorkItem?

    enum Mode: String { case pushToTalk, handsFree }

    nonisolated(unsafe) private let audio = Audio()
    private let wakeListener = WakeWordListener()
    private var live: Live?
    private var idleTimer: Timer?
    private var greetOnReady = false
    @Published var mode: Mode = .pushToTalk
    /// Microphone audio goes to Gemini only while this is on: while ⌥Space
    /// is held, or all the time in hands-free mode. Read on the audio thread.
    nonisolated(unsafe) var micOpen = false
    private var downAt = Date.distantPast
    private var startedByPress = false
    private var stopAfterTurn = false

    static let modelKey = "model", voiceKey = "voice", keyAccount = "GEMINI_API_KEY"
    static let callMeKey = "callMe", languageKey = "replyLanguage", skinKey = "skin"
    static let assistantNameKey = "assistantName", wakePhraseKey = "wakePhrase", wakeEnabledKey = "wakeWordEnabled"
    var skin: Skin { Skin.resolve(UserDefaults.standard.string(forKey: Self.skinKey) ?? "bit") }
    var callMe: String { UserDefaults.standard.string(forKey: Self.callMeKey) ?? "Sir" }
    var assistantName: String { UserDefaults.standard.string(forKey: Self.assistantNameKey) ?? "Aivanta" }
    var wakePhrase: String {
        let saved = UserDefaults.standard.string(forKey: Self.wakePhraseKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return saved.isEmpty ? "Hey \(assistantName)" : saved
    }
    var replyLanguage: String { UserDefaults.standard.string(forKey: Self.languageKey) ?? "auto" }
    static let defaultModel = "gemini-4-live", defaultVoice = "Kore"
    var model: String { UserDefaults.standard.string(forKey: Self.modelKey) ?? Self.defaultModel }
    var voice: String { UserDefaults.standard.string(forKey: Self.voiceKey) ?? Self.defaultVoice }
    nonisolated static let myAccountsKey = "myAccounts"
    nonisolated static var myAccounts: String { UserDefaults.standard.string(forKey: myAccountsKey)?.trimmingCharacters(in: .whitespaces) ?? "" }
    nonisolated static let stopWordsKey = "stopWords", defaultStopWords = "bas, stop listening, ruko, ab mat suno, bye"
    nonisolated static var stopWords: String {
        let w = UserDefaults.standard.string(forKey: stopWordsKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return (w.isEmpty ? defaultStopWords : w).split(separator: ",").map { "\"\($0.trimmingCharacters(in: .whitespaces))\"" }.joined(separator: ", ")
    }
    static let tapKey = "tapHandsFree", idleKey = "idleClose"
    /// Started from the dev inbox (my test runs), counted apart in Usage.
    var isTest = false
    private var turnTools: [String] = []
    private var turnText = ""
    private var turnStartTokens = 0
    var hasKey: Bool { !(Keychain.read(Self.keyAccount) ?? "").isEmpty }

    init() {
        wakeListener.onWake = { [weak self] in self?.wakeTriggered() }
        wakeListener.onStatus = { [weak self] status in self?.wakeStatus = status }
        if UserDefaults.standard.bool(forKey: Self.wakeEnabledKey) { updateWakeListening() }
    }

    @Published private(set) var wakeStatus = "Wake word is off."

    func updateWakeListening() {
        guard UserDefaults.standard.bool(forKey: Self.wakeEnabledKey), !on else {
            wakeListener.stop()
            wakeStatus = UserDefaults.standard.bool(forKey: Self.wakeEnabledKey) ? "Wake word pauses during a voice session." : "Wake word is off."
            return
        }
        wakeListener.start(phrase: wakePhrase)
    }

    private func wakeTriggered() {
        guard !on else { return }
        Trace.log("wake_word", ["phrase": wakePhrase])
        mode = .handsFree
        micOpen = true
        greetOnReady = true
        start()
    }

    var on: Bool { phase != .off && phase != .error }

    /// Menu or pill click: hands-free on or off.
    func toggle() {
        if on { stop() } else { mode = .handsFree; micOpen = true; start() }
    }

    /// ⌥Space went down: start talking (connecting at the same time).
    private var isDown = false

    func hotDown(at time: Date = Date()) {
        if isDown { return }  // key repeat
        isDown = true
        downAt = time
        startedByPress = !on
        if !on { mode = .pushToTalk; start() }
        micOpen = true
        if phase != .connecting { phase = .listening }
        Trace.log("ptt_down", ["mode": mode.rawValue, "new_session": startedByPress])
    }

    /// ⌥Space came up. A short tap switches hands-free on (or off); a hold
    /// is push-to-talk: the mic closes and the request is sent.
    func hotUp(at time: Date = Date()) {
        guard isDown else { return }
        isDown = false
        // Measured from when the keys really moved: starting the audio can
        // hold the main thread, and a quick tap must never read as a hold.
        let held = time.timeIntervalSince(downAt)
        Trace.log("ptt_up", ["held_ms": Int(held * 1000), "mode": mode.rawValue])
        if held < 0.35 {
            if UserDefaults.standard.object(forKey: Self.tapKey) as? Bool == false {
                // Taps do nothing when hands-free is switched off in Talking.
                if startedByPress { stop(silent: true) }
                return
            }
            if startedByPress || mode == .pushToTalk {
                mode = .handsFree
                micOpen = true
                Trace.log("hands_free_on")
            } else {
                stop()
            }
            return
        }
        if mode == .handsFree { return }  // a long press while hands-free changes nothing
        micOpen = false
        live?.endAudio()
        if phase == .listening { phase = .working; action = "Thinking…" }
        bumpIdle()
    }

    func start() {
        wakeListener.stop()
        guard let key = Keychain.read(Self.keyAccount), !key.isEmpty else {
            show(problem: "Add your Gemini API key in Settings first.")
            AppDelegate.shared?.openSettings()
            return
        }
        problem = nil; heard = ""; said = ""; action = ""
        phase = .connecting
        Trace.log("session_start", ["model": model, "voice": voice, "ax": AX.trusted, "screen": Screen.canCapture])
        let l = Live(key: key, model: model, voice: voice,
                     persona: Live.persona(callMe: callMe, language: replyLanguage) + "\n" + skin.persona(name: callMe.isEmpty ? "Sir" : callMe))
        live = l
        l.onState = { [weak self] s in
            guard let self else { return }
            switch s {
            case .ready:
                self.phase = .listening
                self.bumpIdle()
                if self.greetOnReady {
                    self.greetOnReady = false
                    self.live?.sendText("The wake word was detected. Greet me briefly now using my configured name. Say only one short greeting; do not take any other action.")
                }
            case .closed: if self.phase != .error { self.stop(silent: true) }
            case .connecting: break
            }
        }
        l.onAudio = { [weak self] pcm in
            guard let self else { return }
            self.audio.play(pcm)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.phase != .working else { return }
                self.phase = .speaking
            }
        }
        l.onInterrupted = { [weak self] in self?.audio.interrupt() }
        l.onHeard = { [weak self] t in self?.heard = t; self?.turnText = t; self?.said = ""; self?.justDone = false; self?.bumpIdle() }
        l.onSaid = { [weak self] t in self?.said += t }
        l.onTool = { [weak self] name, args in
            self?.justDone = false
            self?.turnTools.append(name)
            if name == "stop_listening" {
                self?.micOpen = false
                self?.stopAfterTurn = true
                // Ends even if the model never finishes its goodbye.
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
                    if self?.stopAfterTurn == true { self?.stop() }
                }
            }
            self?.phase = .working
            self?.action = Self.describe(name, args)
            self?.bumpIdle()
        }
        l.onTurnDone = { [weak self] in
            guard let self else { return }
            self.audio.finishPlayback()
            if let t = self.live?.tokens, !t.isEmpty { Trace.log("session_tokens", t) }
            let now = self.live?.tokens["total"] ?? 0
            if !self.turnText.isEmpty || !self.said.isEmpty {
                Request.add(Request(at: Date(), text: self.turnText, said: self.said, tools: self.turnTools,
                                    tokens: now - self.turnStartTokens, test: self.isTest))
                self.history = Request.all()
            }
            self.turnStartTokens = now; self.turnTools = []; self.turnText = ""
            if self.stopAfterTurn {
                // Let the goodbye finish playing, then close everything.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.stop() }
                return
            }
            self.phase = .listening
            self.action = ""
            self.heard = ""
            if !self.said.isEmpty {
                self.justDone = true
                self.doneWork?.cancel()
                let w = DispatchWorkItem { [weak self] in self?.justDone = false; self?.said = "" }
                self.doneWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
            }
        }
        l.onError = { [weak self] why in self?.show(problem: Self.friendly(why)) }
        audio.onMic = { [weak self, weak l] pcm in
            guard let self, self.micOpen else { return }
            l?.sendAudio(pcm)
        }
        audio.onLevel = { [weak self] v in DispatchQueue.main.async { self?.level = v } }
        do { try audio.start() } catch {
            show(problem: "Microphone unavailable: \(error.localizedDescription)")
            return
        }
        l.connect()
    }

    nonisolated static var dayKey: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date())
    }
    var todayTokens: Int { UsageStore.day()["total"] ?? 0 }
    @Published var history: [Request] = Request.all()
    var todaySessions: Int { UserDefaults.standard.integer(forKey: "sessions-" + Self.dayKey) }

    /// Settings' Test voice: one short spoken hello in the chosen voice.
    func testVoice() {
        VoicePreview.shared.play(voice: voice, skin: skin, name: callMe.isEmpty ? "Sir" : callMe)
    }

    func stop(silent: Bool = false) {
        idleTimer?.invalidate()
        if let t = live?.tokens, let total = t["total"], total > 0 {
            let d = UserDefaults.standard
            UsageStore.add(t, test: isTest)
            d.set(d.integer(forKey: "sessions-" + Self.dayKey) + 1, forKey: "sessions-" + Self.dayKey)
            objectWillChange.send()
        }
        micOpen = false
        greetOnReady = false
        stopAfterTurn = false
        if let t = live?.tokens, !t.isEmpty { Trace.log("session_total_tokens", t) }
        audio.stop()
        live?.close()
        live = nil
        if !silent { Trace.log("session_stop") }
        phase = .off
        level = 0
        isTest = false
        turnStartTokens = 0; turnTools = []; turnText = ""
        updateWakeListening()
    }

    /// Typed request (dev inbox or future text field).
    func typed(_ text: String) {
        if !on { mode = .pushToTalk; micOpen = false; start() }
        heard = text
        Task {
            for _ in 0..<50 where live?.state != .ready { try? await Task.sleep(nanoseconds: 100_000_000) }
            live?.sendText(text)
        }
    }

    private func show(problem p: String) {
        stop(silent: true)
        problem = p
        phase = .error
        Trace.log("problem", ["text": p])
    }

    /// The session closes itself after 3 quiet minutes, so the mic is never left open.
    private func bumpIdle() {
        idleTimer?.invalidate()
        // Push-to-talk sessions close sooner: a fresh session also starts
        // with an empty context, which keeps every request cheap.
        let quiet = UserDefaults.standard.integer(forKey: Self.idleKey)
        idleTimer = Timer.scheduledTimer(withTimeInterval: mode == .handsFree ? 180 : Double(quiet > 0 ? quiet : 45), repeats: false) { [weak self] _ in
            Task { @MainActor in
                Trace.log("idle_stop")
                self?.stop()
            }
        }
    }

    static func describe(_ name: String, _ a: [String: Any]) -> String {
        func s(_ k: String) -> String { (a[k] as? String) ?? "" }
        switch name {
        case "open_app": return "Opening \(s("name"))"
        case "open_url": return "Opening \(s("url"))"
        case "search": return "Searching \(s("site")) for \(s("query"))"
        case "look": return "Looking at the screen"
        case "click": return "Clicking \(s("target"))"
        case "click_at": return "Clicking"
        case "type_text": return "Typing \(s("text").prefix(30))"
        case "press_keys": return "Pressing \(s("keys"))"
        case "scroll": return "Scrolling \(s("direction"))"
        case "add_to_cart": return "Adding \(((a["items"] as? [Any])?.count ?? 0)) items to the cart"
        case "copy_links": return "Copying links"
        case "gmail_draft": return "Writing a Gmail draft"
        case "read_page": return "Reading the page"
        case "window": return "Arranging the window"
        case "arrange_windows": return "Arranging \(((a["windows"] as? [Any])?.count ?? 0)) windows"
        case "system": return "Changing \(s("action").replacingOccurrences(of: "_", with: " "))"
        case "media": return s("action") == "play_pause" ? "Play / pause" : s("action").replacingOccurrences(of: "_", with: " ").capitalized
        default: return name
        }
    }

    static func friendly(_ why: String) -> String {
        let w = why.lowercased()
        if w.contains("api key") || w.contains("api_key") || w.contains("permission denied") || w.contains("1008") {
            return "Gemini refused the key. Check it in Settings."
        }
        if w.contains("model") && (w.contains("not found") || w.contains("not supported")) {
            return "Gemini doesn't know the model name. Change it in Settings."
        }
        return "Voice connection dropped. Press ⌥Space to start again."
    }
}
