import AVFoundation

/// Microphone in (16 kHz PCM16 for Gemini Live) and the model's voice out
/// (24 kHz PCM16), on one engine with Apple's echo cancellation so the model
/// never hears itself.
final class Audio {
    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false)!
    private let micFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?
    private var pending = Data()
    private let outputQueue = DispatchQueue(label: "com.aivanta.audio.output", qos: .userInteractive)
    private let outputStateLock = NSLock()
    private var outputPending = Data()
    private var outputPrimed = false
    var onMic: ((Data) -> Void)?
    var onLevel: ((Float) -> Void)?
    private(set) var running = false
    /// Apple's echo cancellation is on. Without it the microphone pauses
    /// while the model talks, so it never hears its own voice.
    private(set) var echoCancelled = false
    private var scheduled = 0
    private var lastPlayedAt = Date.distantPast
    private var lastOutputEndedAt: Date?
    var speaking: Bool {
        outputStateLock.lock(); defer { outputStateLock.unlock() }
        return scheduled > 0 || Date().timeIntervalSince(lastPlayedAt) < 0.3
    }

    /// Echo cancellation failed once on these devices: don't try again
    /// until the app restarts (each failed try costs about 0.35 s).
    private static var voiceProcessingFails: Bool {
        get { UserDefaults.standard.bool(forKey: "voiceProcessingFails") }
        set { UserDefaults.standard.set(newValue, forKey: "voiceProcessingFails") }
    }

    func start() throws {
        guard !running else { return }
        if Audio.voiceProcessingFails { try startEngine(voiceProcessing: false); return }
        do {
            try startEngine(voiceProcessing: true)
        } catch {
            Audio.voiceProcessingFails = true
            // Some microphone/speaker pairs (Bluetooth, aggregate or USB
            // devices) refuse voice processing: error -10875.
            Trace.log("audio_vp_failed", ["error": "\(error)"])
            teardown()
            try startEngine(voiceProcessing: false)
        }
    }

    /// Always a fresh engine: a failed start must not leave a tap or node behind.
    private func startEngine(voiceProcessing: Bool) throws {
        engine = AVAudioEngine()
        player = AVAudioPlayerNode()
        let input = engine.inputNode
        if voiceProcessing { try input.setVoiceProcessingEnabled(true) }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: outFormat)
        let inFormat = input.outputFormat(forBus: 0)
        guard inFormat.sampleRate > 0, inFormat.channelCount > 0 else {
            throw NSError(domain: "Aivanta", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone input found"])
        }
        converter = AVAudioConverter(from: inFormat, to: micFormat)
        input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buf, _ in
            self?.convert(buf)
        }
        engine.prepare()
        do { try engine.start() } catch { input.removeTap(onBus: 0); throw error }
        player.play()
        running = true
        echoCancelled = voiceProcessing
        Trace.log("audio_start", ["in_rate": inFormat.sampleRate, "in_channels": inFormat.channelCount,
                                  "echo_cancel": voiceProcessing])
    }

    private func teardown() {
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        engine.reset()
    }

    func stop() {
        guard running else { return }
        running = false
        outputQueue.sync {
            outputPending.removeAll(keepingCapacity: false)
            outputPrimed = false
            player.stop()
            outputStateLock.lock(); scheduled = 0; lastOutputEndedAt = nil; outputStateLock.unlock()
        }
        teardown()
        pending.removeAll()
        Trace.log("audio_stop")
    }

    private func convert(_ buf: AVAudioPCMBuffer) {
        guard let conv = converter else { return }
        let ratio = micFormat.sampleRate / buf.format.sampleRate
        let cap = AVAudioFrameCount(Double(buf.frameLength) * ratio + 32)
        guard let out = AVAudioPCMBuffer(pcmFormat: micFormat, frameCapacity: cap) else { return }
        var fed = false
        var err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buf
        }
        guard err == nil, out.frameLength > 0, let ch = out.int16ChannelData else { return }
        let n = Int(out.frameLength)
        var peak: Int16 = 0
        for i in 0..<n { peak = max(peak, abs(ch[0][i] == Int16.min ? Int16.max : ch[0][i])) }
        onLevel?(Float(peak) / Float(Int16.max))
        pending.append(Data(bytes: ch[0], count: n * 2))
        // ~40 ms per message: small enough to feel instant.
        while pending.count >= 1280 {
            // No echo cancellation: send silence while the model speaks.
            if !echoCancelled && speaking {
                onMic?(Data(count: 1280))
            } else {
                onMic?(pending.prefix(1280))
            }
            pending.removeFirst(1280)
        }
    }

    /// Plays one chunk of the model's 24 kHz PCM16 voice.
    func play(_ pcm: Data) {
        guard pcm.count >= 2 else { return }
        outputQueue.async { [weak self] in
            guard let self, self.running else { return }
            self.outputPending.append(pcm)
            // Keep roughly 80 ms ready before starting playback to ride over
            // short delivery gaps. The API output remains 24 kHz PCM16 mono.
            let prebufferBytes = 3_840
            let chunkBytes = 1_920 // 40 ms at 24 kHz, mono PCM16
            if !self.outputPrimed && self.outputPending.count < prebufferBytes { return }
            self.outputPrimed = true
            while self.outputPending.count >= chunkBytes {
                let chunk = Data(self.outputPending.prefix(chunkBytes))
                self.outputPending.removeFirst(chunkBytes)
                self.scheduleOutput(chunk)
            }
        }
    }

    /// Flushes a short final tail that is smaller than the regular playback chunk.
    func finishPlayback() {
        outputQueue.async { [weak self] in
            guard let self else { return }
            if !self.outputPending.isEmpty {
                self.scheduleOutput(self.outputPending)
                self.outputPending.removeAll(keepingCapacity: false)
            }
            self.outputPrimed = false
        }
    }

    private func scheduleOutput(_ pcm: Data) {
        guard running, pcm.count >= 2 else { return }
        let frames = pcm.count / 2
        guard let buf = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: AVAudioFrameCount(frames)) else { return }
        buf.frameLength = AVAudioFrameCount(frames)
        pcm.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: Int16.self)
            let dst = buf.floatChannelData![0]
            for i in 0..<frames { dst[i] = Float(Int16(littleEndian: src[i])) / 32768 }
        }
        let now = Date()
        outputStateLock.lock()
        let gap = scheduled == 0 ? lastOutputEndedAt.map { now.timeIntervalSince($0) } : nil
        scheduled += 1
        lastPlayedAt = now
        outputStateLock.unlock()
        if let gap, gap > 0.18 {
            Trace.log("audio_output_gap", ["ms": Int(gap * 1000)])
        }
        player.scheduleBuffer(buf) { [weak self] in
            guard let self else { return }
            self.outputQueue.async {
                self.outputStateLock.lock()
                self.scheduled = max(0, self.scheduled - 1)
                self.lastPlayedAt = Date()
                if self.scheduled == 0 { self.lastOutputEndedAt = Date() }
                self.outputStateLock.unlock()
            }
        }
        if !player.isPlaying { player.play() }
    }

    /// The user started talking over the model: stop its voice at once.
    func interrupt() {
        outputQueue.sync {
            player.stop()
            outputPending.removeAll(keepingCapacity: false)
            outputPrimed = false
            outputStateLock.lock(); scheduled = 0; lastOutputEndedAt = Date(); outputStateLock.unlock()
            if running { player.play() }
        }
    }
}
