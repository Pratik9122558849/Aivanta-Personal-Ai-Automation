import AVFoundation
import Foundation

/// Plays a voice sample inside the dashboard, without starting a session:
/// no character, no tools, no screen. The sample comes from Gemini's speech
/// model once (about 200 tokens) and is kept on disk, so later plays are free.
@MainActor
final class VoicePreview: ObservableObject {
    static let shared = VoicePreview()
    @Published var playing: String?
    @Published var loading: String?
    @Published var problem: String?
    private var player: AVAudioPlayer?
    private var finish: DispatchWorkItem?

    static let model = "gemini-3.8-flash-tts"
    static let dir: URL = {
        let d = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/Aivanta/voices")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    /// The line a character says, in its own manner.
    static func line(skin: Skin, name: String) -> (text: String, style: String) {
        switch skin {
        case .bit: return ("Hello \(name), I'm Aivanta. Hold Option Space and tell me what to do.", "Say in a calm, warm voice")
        case .nova: return ("At your side, \(name). Tell me what you need, and I'll take care of it.", "Say in a warm, steady, futuristic assistant voice")
        case .bujji: return ("I'm here, \(name). Tell me what you need, and I'll get started.", "Say in a bright, friendly assistant voice")
        case .lucy: return ("Hello \(name), I'm Lucy. I'm listening and ready to help.", "Say in a warm, gentle Indian English female voice")
        }
    }

    func play(voice: String, skin: Skin, name: String) {
        if playing == voice || loading == voice { stop(); return }
        stop()
        problem = nil
        let (text, _) = Self.line(skin: skin, name: name)
        let file = Self.dir.appendingPathComponent("\(voice)-\(UsageStore.stableHash(text)).wav")
        if let data = try? Data(contentsOf: file) { start(data, voice); return }
        guard let key = Keychain.read(Controller.keyAccount), !key.isEmpty else { problem = "Add your Gemini key first."; return }
        loading = voice
        Task {
            do {
                let data = try await Self.fetch(text: text, voice: voice, key: key)
                try? data.write(to: file)
                guard self.loading == voice else { return }
                self.loading = nil
                self.start(data, voice)
            } catch {
                if self.loading == voice { self.loading = nil }
                self.problem = "Couldn't get the sample: \(error.localizedDescription)"
                Trace.log("voice_preview_failed", ["voice": voice, "error": "\(error)"])
            }
        }
    }

    func stop() {
        player?.stop(); player = nil
        finish?.cancel()
        playing = nil; loading = nil
    }

    private func start(_ data: Data, _ voice: String) {
        let wav = data.prefix(4) == Data("RIFF".utf8) ? data : Self.wav(pcm: data)
        guard let p = try? AVAudioPlayer(data: wav) else { problem = "Couldn't play the sample."; return }
        player = p
        p.play()
        playing = voice
        let w = DispatchWorkItem { [weak self] in if self?.playing == voice { self?.playing = nil } }
        finish = w
        DispatchQueue.main.asyncAfter(deadline: .now() + p.duration + 0.1, execute: w)
        Trace.log("voice_preview", ["voice": voice, "seconds": Int(p.duration)])
    }

    static func fetch(text: String, voice: String, key: String) async throws -> Data {
        var r = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var speechConfig: [String: Any] = [
            "voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voice]],
        ]
        if let languageCode = VoiceCatalog.languageCode(for: voice) {
            speechConfig["languageCode"] = languageCode
        }
        let body: [String: Any] = [
            "contents": [["parts": [["text": text]]]],
            "generationConfig": ["responseModalities": ["AUDIO"],
                                 "speechConfig": speechConfig],
        ]
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        r.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: r)
        let o = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        if let code = (resp as? HTTPURLResponse)?.statusCode, code != 200 {
            let msg = ((o?["error"] as? [String: Any])?["message"] as? String) ?? "HTTP \(code)"
            throw NSError(domain: "tts", code: code, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        guard let parts = (((o?["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]]),
              let inline = parts.first(where: { $0["inlineData"] != nil })?["inlineData"] as? [String: Any],
              let b64 = inline["data"] as? String, let audio = Data(base64Encoded: b64)
        else { throw NSError(domain: "tts", code: 0, userInfo: [NSLocalizedDescriptionKey: "no audio in the reply"]) }
        if let u = o?["usageMetadata"] as? [String: Any], let t = u["totalTokenCount"] as? Int { UsageStore.add(["total": t, "out_audio": t]) }
        return audio
    }

    /// 24 kHz mono 16-bit PCM in a WAV header.
    static func wav(pcm: Data, rate: Int = 24_000) -> Data {
        var d = Data()
        func u32(_ v: Int) { var x = UInt32(v).littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: Int) { var x = UInt16(v).littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append(Data("RIFF".utf8)); u32(36 + pcm.count); d.append(Data("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(pcm.count); d.append(pcm)
        return d
    }
}
