import AVFoundation
import Speech

/// Local speech recognition used only to notice the configured wake phrase.
/// It is stopped before Aivanta opens its Gemini voice session.
final class WakeWordListener {
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var phrase = "Hey Aivanta"
    private var fired = false
    private var enabled = false
    var onWake: (() -> Void)?
    var onStatus: ((String) -> Void)?

    func start(phrase: String) {
        self.phrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !self.phrase.isEmpty else { onStatus?("Enter a wake phrase."); return }
        guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            onStatus?("On-device speech recognition is unavailable."); return
        }
        stop()
        enabled = true
        fired = false
        let begin: (SFSpeechRecognizerAuthorizationStatus) -> Void = { [weak self] status in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.enabled else { return }
                guard status == .authorized else { self.onStatus?("Allow Speech Recognition in System Settings."); return }
                self.startRecognition()
            }
        }
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: begin(.authorized)
        case .notDetermined: SFSpeechRecognizer.requestAuthorization(begin)
        default: begin(SFSpeechRecognizer.authorizationStatus())
        }
    }

    private func startRecognition() {
        guard engine == nil, let recognizer, recognizer.isAvailable else { return }
        let audio = AVAudioEngine()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .confirmation
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        let input = audio.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak req] buffer, _ in req?.append(buffer) }
        do {
            audio.prepare()
            try audio.start()
            engine = audio; request = req
            onStatus?("Listening for \(phrase)")
            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                guard let self, !self.fired else { return }
                if let text = result?.bestTranscription.formattedString,
                   Self.matches(text, phrase: self.phrase) {
                    self.fired = true
                    DispatchQueue.main.async { self.onWake?() }
                    self.stop()
                } else if error != nil || result?.isFinal == true {
                    self.stop()
                    // Speech tasks have a bounded lifetime; resume wake detection.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                        guard let self, self.enabled, self.engine == nil else { return }
                        self.startRecognition()
                    }
                }
            }
        } catch {
            input.removeTap(onBus: 0)
            onStatus?("Could not start wake listening: \(error.localizedDescription)")
        }
    }

    func stop() {
        enabled = false
        request?.endAudio()
        task?.cancel(); task = nil
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop(); engine.reset()
        }
        engine = nil; request = nil
    }

    private static func matches(_ heard: String, phrase: String) -> Bool {
        let clean: (String) -> String = { $0.lowercased().filter { $0.isLetter || $0.isNumber || $0.isWhitespace }.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let words = clean(heard), target = clean(phrase)
        return words == target || words.hasSuffix(" " + target) || words.contains(target + " ")
    }
}
