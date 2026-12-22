import AppKit
import Lottie
import SwiftUI

/// Plays the named behavior ranges from the supplied Bujji Lottie animation.
/// Thinking loops while Aivanta works; success plays yes then jump; errors alert.
struct BujjiAnimationView: NSViewRepresentable {
    var mood: BitView.Mood
    var response: String = ""

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> LottieAnimationView {
        let animation = LottieAnimation.named("Bujji", bundle: .module, subdirectory: "Resources")
        let view = LottieAnimationView(animation: animation)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.layer?.masksToBounds = false
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = false
        context.coordinator.update(mood, response: response, on: view)
        return view
    }

    func updateNSView(_ view: LottieAnimationView, context: Context) {
        context.coordinator.update(mood, response: response, on: view)
    }

    @MainActor
    final class Coordinator {
        private enum Behavior: Equatable {
            case idle, thinking, jump, yes, no, alert
        }

        private var lastBehavior: Behavior?
        private var playbackID = UUID()

        func update(_ mood: BitView.Mood, response: String, on view: LottieAnimationView) {
            let behavior = Self.responseBehavior(response) ?? Self.behavior(for: mood)
            guard behavior != lastBehavior else { return }
            let previousBehavior = lastBehavior
            lastBehavior = behavior
            playbackID = UUID()
            let id = playbackID
            switch behavior {
            case .idle:
                if previousBehavior == .thinking {
                    play(106, 180, on: view, loop: .playOnce) { [weak self, weak view] in
                        guard let self, let view, self.playbackID == id else { return }
                        self.play(0, 29, on: view, loop: .loop)
                    }
                } else {
                    play(0, 29, on: view, loop: .loop)
                }
            case .thinking:
                play(271, 390, on: view, loop: .loop)
            case .jump:
                play(391, 479, on: view, loop: .loop)
            case .yes:
                play(31, 105, on: view, loop: .playOnce) { [weak self, weak view] in
                    guard let self, let view, self.playbackID == id else { return }
                    self.play(391, 479, on: view, loop: .playOnce) { [weak self, weak view] in
                        guard let self, let view, self.playbackID == id else { return }
                        self.play(0, 29, on: view, loop: .loop)
                    }
                }
            case .no:
                play(106, 180, on: view, loop: .playOnce) { [weak self, weak view] in
                    guard let self, let view, self.playbackID == id else { return }
                    self.play(0, 29, on: view, loop: .loop)
                }
            case .alert:
                play(181, 270, on: view, loop: .playOnce) { [weak self, weak view] in
                    guard let self, let view, self.playbackID == id else { return }
                    self.play(0, 29, on: view, loop: .loop)
                }
            }
        }

        private static func behavior(for mood: BitView.Mood) -> Behavior {
            switch mood {
            case .idle, .listening: return .idle
            case .thinking, .working: return .thinking
            case .speaking: return .jump
            case .done: return .yes
            case .error: return .alert
            }
        }

        /// Recognize clear, direct uncertainty or refusal language in the model reply.
        private static func responseBehavior(_ response: String) -> Behavior? {
            let text = response.lowercased()
                .replacingOccurrences(of: "’", with: "'")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }

            let uncertaintyPhrases = [
                "i'm not sure", "i am not sure", "i'm unsure", "i am unsure",
                "i'm uncertain", "i am uncertain", "i don't know", "i do not know",
                "i can't determine", "i cannot determine", "i can't tell", "i cannot tell",
                "i'm not certain", "i am not certain", "i can't confirm", "i cannot confirm",
                "i can't verify", "i cannot verify", "i'm not confident", "i am not confident",
            ]
            if uncertaintyPhrases.contains(where: { text.contains($0) }) { return .alert }

            let firstWord = text.split(whereSeparator: { !$0.isLetter && $0 != "'" }).first.map(String.init) ?? ""
            if firstWord == "no" || firstWord == "nope" ||
                ["i can't", "i cannot", "i won't", "i'm unable", "i am unable"].contains(where: { text.hasPrefix($0) }) ||
                text.contains("i can't help") || text.contains("i cannot help") ||
                text.contains("i can't do that") || text.contains("i cannot do that") {
                return .no
            }
            return nil
        }

        private func play(
            _ start: AnimationFrameTime,
            _ end: AnimationFrameTime,
            on view: LottieAnimationView,
            loop: LottieLoopMode,
            completion: (() -> Void)? = nil
        ) {
            view.play(fromFrame: start, toFrame: end, loopMode: loop) { _ in completion?() }
        }
    }
}
