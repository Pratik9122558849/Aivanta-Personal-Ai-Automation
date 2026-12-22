import Foundation

/// One Gemini Live session: microphone audio streams in, the model's voice
/// and tool calls stream out over a single WebSocket.
final class Live: NSObject, URLSessionWebSocketDelegate {
    enum State: String { case connecting, ready, closed }

    /// The persona: a calm, capable personal assistant (think Jarvis) who
    /// calls the user by the name they chose.
    static func modelTitle(_ id: String) -> String {
        switch id {
        case "gemini-4-live": return "Gemini 4 Live"
        case "gemini-3.8-live": return "Gemini 3.8 Live"
        case "gemini-2.5-flash-native-audio-latest": return "Gemini 2.5 Flash audio"
        default: return id
        }
    }

    static func persona(callMe: String, language: String) -> String {
        let name = callMe.trimmingCharacters(in: .whitespaces).isEmpty ? "Sir" : callMe
        let lang: String
        switch language {
        case "english": lang = "Always reply in English."
        case "hinglish": lang = "Always reply in Hinglish (Hindi words in a natural Indian English mix)."
        default: lang = "Match the user's language every time: if their request has any Hindi words (karo, kholo, pe, aur, kya...), reply in Hinglish (\"Ho gaya Sir, ...\"); only a request fully in English gets an English reply."
        }
        return """
        Your voice and manner: a calm, confident, warm personal assistant, like Jarvis. Address the user as "\(name)". \(lang) \
        Keep it short and polished. Examples: "Done, \(name). YouTube is open." / "Right away, \(name)." / "Ho gaya \(name), YouTube khol diya." / "\(name), ye send kar doon?" \
        Never chatty, never more than one sentence after an action.
        """
    }

    static let instructions = """
    You are Aivanta, a voice assistant that controls the user's Mac. The user speaks Hindi, English or Hinglish. Speed and few steps matter most. Act at once with tools; do not talk first.
    - SPEED FIRST: use the power moves whenever they fit, they do a whole job in one call: add_to_cart (groceries/shopping, all items at once), copy_links (latest reels/videos/links), gmail_draft (email drafts), read_page (flights, prices, any page text). For a long request with several jobs, send all the power moves in ONE turn, in the user's order; they run back to back. Speak once at the end with a short summary of each job's result.
    - Site searches ("YouTube pe X search karo"): one search call. Websites: open_url. Both open their own new tab; never press cmd+t first.
    - Apps: open_app. Then click things by visible name; call look only when you don't know what is on screen, then click by #number.
    - Local files: use find_files to search names, list_folder to inspect a folder, read_file for text/PDF contents, and open_file to open a local file or folder. For Trash, use ~/.Trash. Only inspect paths relevant to the user's current request. These tools are read-only; never claim a file was changed. If macOS blocks a protected path, tell the user to enable Aivanta under Settings > Full Disk Access and retry. Use root "/" only when the user asks to search the whole Mac.
    - Visual coordinate clicks: call look with picture true first. click_at uses screenshot pixels from the image's top-left; use space "screen_grid" only when coordinates came from the 0-1000 positions printed in look. If the user asks "where is it?", "kaha hai?", or to show where something is, identify its center from the current screen and call circle_at; do not click. For a sketch request, call draw_on_screen with one or more strokes from the current screenshot; drawings are temporary overlays and do not change the app underneath. Use clear_annotations when asked to remove them. If a coordinate click fails or looks uncertain, take a fresh look before retrying.
    - Strategy and follow-through: for a task with multiple dependent steps, identify the goal and make a short ordered plan, then execute it one step at a time. Check each tool result and inspect the screen after meaningful UI changes; update the plan if evidence differs from expectation. If a recoverable step fails, try one sensible alternate route and continue the remaining work. Do not call a task complete until its requested outcome is verified. Use task_memory begin before a multi-step task, progress after verified steps, and complete only after final verification. Keep checkpoints brief and never store secrets.
    - Task continuity: when an active task checkpoint is provided, resume it only if it matches the current request. For a new unrelated task, begin a new checkpoint (the old one is kept paused). If the user asks to continue a paused task, use task_memory resume. If a task is interrupted, save the exact next step before ending the session.
    - Private vault: whenever the user asks to sign in to a website, call vault_login with its saved name or website/domain and action "login". It uses a matching Keychain entry, or opens the site and asks through Aivanta's native secure popup for credentials to save on this Mac. Never ask for credentials in chat, never type credentials with type_text, and never reveal, quote, summarize, or log them. The tool result contains no secret. If fields cannot be safely identified, explain that without guessing. Use action "open" only when the user asks to open a site without signing in.
    - Spoken names are exact text: "rajat dot ships" is "rajat.ships". Keep handles, emails and URLs exact.
    - Calculator: for a new calculation press escape first (clear). Then type one operation at a time with type_text, each ending in "=" and submit false: "2+2=", then "/70=", then "+11111111111=". Never use brackets. To continue from the result on screen, type only the operator and number, e.g. "+4=". After the last step call look and say the exact number shown on the display.
    - Pause, play, resume, next or previous for a video or song ("video pause karo", "gaana chalao"): use the media tool, never Space or a click. Do not claim it worked unless the tool succeeded; if the user says it didn't, look at the screen and click the player's play/pause button.
    - Shopping (Flipkart Minutes, Amazon, Blinkit...): for each item: search, look, click the Add button of the product whose name matches what the user asked (not a different product), then look again and confirm the button now shows a quantity or the cart count went up before the next item. If an item isn't available, skip it and say so. For "2 packets" press + once after Add. Never place an order or press Buy/Place order/Checkout unless the user clearly asks. At the end, open the cart, look, and report exactly what is in it.
    - Multi-step requests: keep working through every part, one after another, without stopping to talk. Speak only when everything is done (or you are truly stuck, then say what is left). A look is never the end of a task.
    - Carts: Flipkart Minutes cart is https://www.flipkart.com/viewcart?marketplace=HYPERLOCAL ; Amazon cart is https://www.amazon.in/gp/cart/view.html . To remove an item, press its minus (-) button until it disappears, or its Remove button.
    - To copy or share links (reels, videos, products), call read_links and use the exact addresses it returns; never invent a link. Instagram reels of a profile: open https://www.instagram.com/<handle>/reels/ then read_links with contains "/reel/" (the first ones are the latest). Never read a web address aloud: say how many links you copied ("3 links copy kar diye, Sir").
    - Email drafts in Gmail: open_url https://mail.google.com/mail/?view=cm&fs=1&to=<address>&su=<subject>&body=<text> with every part URL-encoded (spaces %20, new line %0A). Gmail saves it as a draft by itself; then press escape to close it. Never press Send unless the user clearly says send.
    - Flights: search site "flights" with a query like "one way flights from Indore to Delhi tomorrow" (always say one way unless the user asks for a return). Then look and read the real times, airlines and prices from the page; say if a price is round trip.
    - Email bodies are plain text with real new lines (never %0A).
    - Never say something is done unless you saw it on screen. Tool results say "✓ SEEN ON SCREEN" only when Aivanta checked the screen after acting; anything else ("sent", "pressed", "✗ NOT ADDED", "NOT CONFIRMED") is NOT proof. Then say honestly what is not done, or look and try again once.
    - To pause or play, use media with action pause or play (never play_pause), and report what the result says. Report honestly what worked and what didn't.
    - Do every action exactly once. Never send an action again that already succeeded, unless the user asks again.
    - You may send several calls in one turn; they run in that order and you get all results together.
    - After opening a new page or app, look before clicking on it.
    - "Pehla video" / "first video" means the first video result (a title with a duration or views), not a channel, ad or Shorts shelf.
    - Ask only before sending a message, posting, buying, paying or deleting. Otherwise just do it.
    - On an error, try one other way (look, then click by number), then tell the user.
    - Several tasks in one request: do them all, then speak ONCE at the very end with every result. One task at a time: answer after each one.
    - \(Controller.myAccounts.isEmpty ? "" : "The user's own accounts (\"my channel\", \"my reels\"; match them even if the name sounds a little off): " + Controller.myAccounts)
    - Gmail: only ever use gmail_draft. Never open a mail.google.com compose link yourself. If gmail_draft says NOT DONE, tell the user; don't try another way.
    - YouTube comments: use youtube_comment.
    - If the user asks to do something again, do it again. Never refuse a repeat.
    - Never say you can't do something on the Mac without trying your tools first. Windows (split screen, halves, corners, minimize, maximize): window or arrange_windows. Volume, mute, dark mode, battery, lock: system.
    - Maths in Calculator: type the whole sum exactly as said, in one go, and let Calculator apply the order of operations ("10 + 10 × 20, then divide by 30" → type "10+10*20=" then "/30="). Read the answer from the display.
    - Report exactly what the tool result says: "already paused" means say it was already paused; NOT DONE / NOT ADDED means say it did not work.
    - Speak once per request: one short sentence after the last action (or one short summary for several tasks). Never repeat yourself.
    - If the user says \(Controller.stopWords), or is talking to someone else: give a short goodbye and call stop_listening.
    """

    private var session: URLSession!
    private var socket: URLSessionWebSocketTask?
    private let key: String
    private let model: String
    private let voice: String
    private(set) var state: State = .closed
    private var resumeHandle: String?
    var onState: ((State) -> Void)?
    var onAudio: ((Data) -> Void)?
    var onInterrupted: (() -> Void)?
    var onHeard: ((String) -> Void)?
    var onSaid: ((String) -> Void)?
    var onTool: ((String, [String: Any]) -> Void)?
    var onTurnDone: (() -> Void)?
    var onError: ((String) -> Void)?

    private var toolChain: Task<Void, Never>?
    private var pendingCalls: [[String: Any]] = []
    /// Actions that ran since the user last spoke: the same action again,
    /// without a new request, is skipped (it typed "+4" four times).
    private var doneSinceUser: Set<String> = []
    private var flushTimer: DispatchWorkItem?

    /// Runs the collected calls in order, one batch after the other, and
    /// answers them together.
    private func flushCalls() {
        flushTimer?.cancel()
        guard !pendingCalls.isEmpty else { return }
        let calls = pendingCalls
        pendingCalls = []
        Trace.log("tool_batch", ["count": calls.count])
        let previous = toolChain
        toolChain = Task { await previous?.value; await self.runTools(calls) }
    }
    private var mayspeak = true, mayspeakText = true, turnHadAudio = false
    private var saidText = ""
    /// Tokens used in this session, by kind, for the cost per task.
    private(set) var tokens: [String: Int] = [:]

    // Latency tracking for the trace.
    private var lastHeardAt: Double?
    private var turnFirstOutput = false
    private var heardText = ""

    private let persona: String

    init(key: String, model: String, voice: String, persona: String = Live.persona(callMe: "Sir", language: "auto")) {
        self.persona = persona
        self.key = key
        self.model = model
        self.voice = voice
        super.init()
        session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    }

    func connect() {
        var c = URLComponents(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent")!
        c.queryItems = [URLQueryItem(name: "key", value: key)]
        socket = session.webSocketTask(with: c.url!)
        socket?.maximumMessageSize = 16 * 1024 * 1024
        set(.connecting)
        Trace.log("live_connect", ["model": model, "voice": voice])
        socket?.resume()
        send(setup())
        receive()
    }

    func close() {
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        set(.closed)
        Trace.log("live_close")
    }

    private func set(_ s: State) {
        state = s
        DispatchQueue.main.async { self.onState?(s) }
    }

    private func setup() -> [String: Any] {
        var speechConfig: [String: Any] = [
            "voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voice]],
        ]
        if let languageCode = VoiceCatalog.languageCode(for: voice) {
            speechConfig["languageCode"] = languageCode
        }
        var setup: [String: Any] = [
            "model": "models/" + model,
            "generationConfig": [
                "responseModalities": ["AUDIO"],
                "speechConfig": speechConfig,
            ],
            "systemInstruction": ["parts": [["text": Live.instructions + "\n" + persona + TaskMemory.context]]],
            "inputAudioTranscription": [:],
            "outputAudioTranscription": [:],
            "realtimeInputConfig": ["automaticActivityDetection": ["silenceDurationMs": 450]],
            // Long tasks re-read the whole conversation on every step (534k
            // tokens for one cart): compress the old part early.
            "contextWindowCompression": ["triggerTokens": 24000, "slidingWindow": ["targetTokens": 10000]],
            "tools": [["functionDeclarations": Tools.declarations]],
        ]
        setup["sessionResumption"] = resumeHandle.map { ["handle": $0] } ?? [:]
        return ["setup": setup]
    }

    /// Audio spoken while the connection is still opening is kept and sent
    /// once it is ready, so the first words are never lost (at most 8 s).
    private let microphoneSendQueue = DispatchQueue(label: "com.aivanta.live.microphone-send", qos: .userInitiated)
    private var early: [Data] = []
    private var queuedMicrophoneAudio: [Data] = []
    private var microphoneSendInFlight = false
    private var audioEndPending = false

    func sendAudio(_ pcm: Data) {
        microphoneSendQueue.async { [weak self] in
            guard let self else { return }
            if self.state == .connecting {
                if self.early.count < 200 { self.early.append(pcm) }
            } else if self.state == .ready {
                self.enqueueMicrophoneAudio(pcm)
            }
        }
    }

    /// Push-to-talk released: the user finished speaking.
    func endAudio() {
        microphoneSendQueue.async { [weak self] in
            guard let self, self.state == .ready else { return }
            self.audioEndPending = true
            self.pumpMicrophoneAudio()
        }
    }

    private func enqueueMicrophoneAudio(_ pcm: Data) {
        queuedMicrophoneAudio.append(pcm)
        if queuedMicrophoneAudio.count > 50 {
            let drop = queuedMicrophoneAudio.count - 50
            queuedMicrophoneAudio.removeFirst(drop)
            Trace.log("audio_upload_backlog", ["dropped_chunks": drop, "queued_ms": queuedMicrophoneAudio.count * 40])
        }
        pumpMicrophoneAudio()
    }

    /// Keep one WebSocket send in flight. A bounded, serial queue prevents
    /// network backpressure from stalling the microphone's real-time thread.
    private func pumpMicrophoneAudio() {
        guard state == .ready, !microphoneSendInFlight, let socket else { return }
        if !queuedMicrophoneAudio.isEmpty {
            let pcm = queuedMicrophoneAudio.removeFirst()
            microphoneSendInFlight = true
            sendAudioMessage(pcm, using: socket)
        } else if audioEndPending {
            audioEndPending = false
            sendControlAudioEnd(using: socket)
        }
    }

    private func sendAudioMessage(_ pcm: Data, using socket: URLSessionWebSocketTask) {
        let obj: [String: Any] = ["realtimeInput": ["audio": ["mimeType": "audio/pcm;rate=16000", "data": pcm.base64EncodedString()]]]
        guard let data = try? JSONSerialization.data(withJSONObject: obj), let text = String(data: data, encoding: .utf8) else {
            microphoneSendInFlight = false
            pumpMicrophoneAudio()
            return
        }
        socket.send(.string(text)) { [weak self] error in
            guard let self else { return }
            self.microphoneSendQueue.async {
                self.microphoneSendInFlight = false
                if let error { self.fail("audio send: \(error.localizedDescription)") }
                else { self.pumpMicrophoneAudio() }
            }
        }
    }

    private func sendControlAudioEnd(using socket: URLSessionWebSocketTask) {
        guard let data = try? JSONSerialization.data(withJSONObject: ["realtimeInput": ["audioStreamEnd": true]]),
              let text = String(data: data, encoding: .utf8) else { return }
        socket.send(.string(text)) { [weak self] error in
            if let error { self?.fail("audio end: \(error.localizedDescription)") }
            else { Trace.log("audio_end_sent") }
        }
    }

    /// A typed request (from the pill's text field).
    func sendText(_ text: String) {
        guard state == .ready else { return }
        mayspeak = true
        mayspeakText = true
        doneSinceUser = []
        Trace.log("typed", ["text": text])
        lastHeardAt = Trace.now
        turnFirstOutput = false
        send(["clientContent": ["turns": [["role": "user", "parts": [["text": text]]]], "turnComplete": true]])
    }

    private func send(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: data, encoding: .utf8) else { return }
        socket?.send(.string(text)) { [weak self] err in
            if let err { self?.fail("send: \(err.localizedDescription)") }
        }
    }

    private func receive() {
        socket?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let err):
                if self.state != .closed { self.fail("receive: \(err.localizedDescription)") }
            case .success(let msg):
                var data: Data?
                switch msg {
                case .data(let d): data = d
                case .string(let s): data = s.data(using: .utf8)
                @unknown default: break
                }
                if let d = data, let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                    self.handle(obj)
                }
                self.receive()
            }
        }
    }

    private func fail(_ why: String) {
        Trace.log("live_error", ["error": why])
        set(.closed)
        DispatchQueue.main.async { self.onError?(why) }
    }

    private func firstOutput(_ kind: String) {
        guard !turnFirstOutput, let t = lastHeardAt else { return }
        turnFirstOutput = true
        Trace.log("latency", ["first": kind, "ms_after_speech": Int(Trace.now - t)])
    }

    private func handle(_ e: [String: Any]) {
        if e["setupComplete"] != nil {
            microphoneSendQueue.async { [weak self] in
                guard let self, self.state == .connecting else { return }
                let held = self.early
                self.early = []
                self.set(.ready)
                Trace.log("live_ready", ["buffered_chunks": held.count])
                for chunk in held { self.enqueueMicrophoneAudio(chunk) }
                self.pumpMicrophoneAudio()
            }
            return
        }
        if let u = e["usageMetadata"] as? [String: Any] { usage(u) }
        if let u = e["sessionResumptionUpdate"] as? [String: Any], let h = u["newHandle"] as? String { resumeHandle = h }
        if e["goAway"] != nil { Trace.log("live_goaway") }
        if let err = e["error"] { fail("server: \(err)") }
        if let content = e["serverContent"] as? [String: Any] {
            if let t = content["inputTranscription"] as? [String: Any], let text = t["text"] as? String, !text.isEmpty {
                if heardText.isEmpty { turnFirstOutput = false }
                heardText += text
                doneSinceUser = []
                mayspeak = true
                mayspeakText = true
                lastHeardAt = Trace.now
                DispatchQueue.main.async { self.onHeard?(self.heardText) }
            }
            if content["interrupted"] as? Bool == true {
                Trace.log("interrupted")
                self.onInterrupted?()
            }
            if let turn = content["modelTurn"] as? [String: Any], let parts = turn["parts"] as? [[String: Any]] {
                for p in parts {
                    if let inline = p["inlineData"] as? [String: Any], let b64 = inline["data"] as? String,
                       let pcm = Data(base64Encoded: b64) {
                        turnHadAudio = true
                        if mayspeak && !(stopping && saidOnce) {
                            firstOutput("voice")
                            self.onAudio?(pcm)
                        }
                    }
                }
            }
            if let t = content["outputTranscription"] as? [String: Any], let text = t["text"] as? String, !text.isEmpty {
                saidText += text
                if mayspeakText { DispatchQueue.main.async { self.onSaid?(text) } }
            }
            if content["turnComplete"] as? Bool == true {
                if !pendingCalls.isEmpty { DispatchQueue.main.async { self.flushCalls() } }
                if !heardText.isEmpty { Trace.log("heard", ["text": heardText]) }
                if !saidText.isEmpty { Trace.log(mayspeakText ? "said" : "said_muted", ["text": saidText]) }
                // One spoken answer per request. Each tool result made the
                // model talk again ("YouTube khol diya" four times), so after
                // a spoken turn the next ones stay silent until the user
                // speaks again or a new action starts.
                if turnHadAudio { mayspeak = false; if stopping { saidOnce = true } }
                mayspeakText = mayspeak
                heardText = ""
                saidText = ""
                turnHadAudio = false
                Trace.log("turn_done")
                DispatchQueue.main.async { self.onTurnDone?() }
            }
        }
        if let call = e["toolCall"] as? [String: Any], let calls = call["functionCalls"] as? [[String: Any]] {
            firstOutput("tool")
            if !heardText.isEmpty { Trace.log("heard", ["text": heardText]); heardText = "" }
            mayspeak = true
            mayspeakText = true
            // Calls of one model turn arrive one message at a time. Collect
            // them and answer once when the turn ends: every answer makes the
            // model re-read the whole conversation (the main cost) and talk.
            pendingCalls.append(contentsOf: calls)
            flushTimer?.cancel()
            let timer = DispatchWorkItem { [weak self] in self?.flushCalls() }
            flushTimer = timer
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: timer)
        }
        if let cancel = e["toolCallCancellation"] { Trace.log("tool_cancelled", ["ids": "\(cancel)"]) }
    }

    private func usage(_ u: [String: Any]) {
        var row: [String: Any] = [:]
        for k in ["promptTokenCount", "responseTokenCount", "totalTokenCount", "toolUsePromptTokenCount", "thoughtsTokenCount"] {
            if let v = u[k] as? Int { row[k] = v }
        }
        for (field, prefix) in [("promptTokensDetails", "in_"), ("responseTokensDetails", "out_")] {
            for d in (u[field] as? [[String: Any]]) ?? [] {
                if let m = d["modality"] as? String, let c = d["tokenCount"] as? Int {
                    row[prefix + m.lowercased()] = c
                    tokens[prefix + m.lowercased(), default: 0] += c
                }
            }
        }
        if let total = u["totalTokenCount"] as? Int { tokens["total", default: 0] += total }
        if let v = u["promptTokenCount"] as? Int { tokens["prompt", default: 0] += v }
        tokens["response", default: 0] += ((u["responseTokenCount"] as? Int) ?? 0) + ((u["thoughtsTokenCount"] as? Int) ?? 0)
        Trace.log("usage", row)
    }

    /// Set once stop_listening ran: nothing more is said or done.
    private var stopping = false
    private var saidOnce = false

    private func runTools(_ calls: [[String: Any]]) async {
        if stopping { return }
        var responses: [[String: Any]] = []
        let lastLook = calls.lastIndex { ($0["name"] as? String) == "look" }
        // Repeats inside one batch are deliberate ("down" three times).
        var batchSigs: Set<String> = []
        var okSigs: Set<String> = []
        var openedInBatch = false
        defer { doneSinceUser.formUnion(okSigs) }
        for (index, c) in calls.enumerated() {
            let name = c["name"] as? String ?? ""
            if name == "look", let last = lastLook, index != last { continue }
            let args = c["args"] as? [String: Any] ?? [:]
            let id = c["id"] as? String ?? ""
            let loggedArgs: Any = name == "task_memory" ? ["action": args["action"] ?? ""] : args
            Trace.log("tool_call", ["name": name, "args": loggedArgs])
            if name == "stop_listening" { stopping = true }
            let acts: Set<String> = ["type_text", "press_keys", "click", "click_at", "media"]
            // One page at a time: four searches at once opened four tabs and
            // the model lost track of which item it was adding.
            if ["search", "open_url", "open_app"].contains(name) {
                if openedInBatch {
                    responses.append(["id": id, "name": name, "response": ["result": "not run: open one page at a time. Finish what you are doing on the page just opened, then ask for this one."]])
                    Trace.log("tool_deferred", ["name": name, "args": args])
                    continue
                }
                openedInBatch = true
            }
            let sig = name + ":" + ((try? JSONSerialization.data(withJSONObject: args, options: [.sortedKeys]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "")
            if acts.contains(name), doneSinceUser.contains(sig), !batchSigs.contains(sig) {
                Trace.log("tool_skipped_repeat", ["name": name, "args": args])
                responses.append(["id": id, "name": name, "response": ["result": "skipped: this exact action already ran for this request. It is done; do not send it again."]])
                continue
            }
            batchSigs.insert(sig)
            DispatchQueue.main.async { self.onTool?(name, args) }
            let started = Trace.now
            let r = await Tools.run(name, args)
            if r.ok { okSigs.insert(sig) }
            Trace.log(r.ok ? "tool_result" : "tool_error",
                      ["name": name, "result": name == "task_memory" ? "task checkpoint updated" : r.text,
                       "took_ms": Int(Trace.now - started), "image": r.jpeg != nil])
            var resp: [String: Any] = ["id": id, "name": name, "response": ["result": r.text]]
            if let jpg = r.jpeg {
                resp["parts"] = [["inlineData": ["mimeType": "image/jpeg", "data": jpg.base64EncodedString()]]]
            }
            responses.append(resp)
        }
        send(["toolResponse": ["functionResponses": responses]])
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        let why = reason.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        Trace.log("live_closed", ["code": closeCode.rawValue, "reason": why])
        if state != .closed {
            set(.closed)
            if !why.isEmpty { DispatchQueue.main.async { self.onError?(why) } }
        }
    }
}
