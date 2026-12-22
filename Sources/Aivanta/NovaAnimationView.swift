import SwiftUI
import WebKit

/// Plays the supplied layered SVG locally. No network requests or scripts are
/// needed; mood changes alter its glow and scale through a small inline style.
struct NovaAnimationView: NSViewRepresentable {
    var mood: BitView.Mood
    var level: Float

    func makeCoordinator() -> Coordinator { Coordinator(mood: mood, level: level) }

    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView(frame: .zero)
        view.navigationDelegate = context.coordinator
        view.underPageBackgroundColor = .clear
        view.setValue(false, forKey: "drawsBackground")
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.enclosingScrollView?.drawsBackground = false
        view.enclosingScrollView?.hasVerticalScroller = false
        view.enclosingScrollView?.hasHorizontalScroller = false
        if let file = Bundle.main.url(forResource: "NovaAnimation", withExtension: "svg") {
            view.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.mood = mood
        context.coordinator.level = level
        context.coordinator.apply(to: view)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var mood: BitView.Mood
        var level: Float
        private var loaded = false

        init(mood: BitView.Mood, level: Float) {
            self.mood = mood
            self.level = level
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            apply(to: webView)
        }

        func apply(to view: WKWebView) {
            guard loaded else { return }
            let amplitude = min(1, max(0, Double(level)))
            let brightness: Double
            let saturation: Double
            let scale: Double
            switch mood {
            case .idle: brightness = 1.0; saturation = 1.0; scale = 1.0
            case .listening: brightness = 1.04 + amplitude * 0.22; saturation = 1.08 + amplitude * 0.25; scale = 1.0 + amplitude * 0.025
            case .thinking: brightness = 1.15; saturation = 1.28; scale = 1.025
            case .working: brightness = 1.22; saturation = 1.35; scale = 1.035
            case .speaking: brightness = 1.30; saturation = 1.45; scale = 1.16
            case .done: brightness = 1.48; saturation = 1.55; scale = 1.06
            case .error: brightness = 0.9; saturation = 1.65; scale = 0.98
            }
            let speaking = mood == .speaking ? "true" : "false"
            let css = "document.documentElement.style.background='transparent';document.documentElement.style.transition='filter 300ms ease, transform 300ms ease';document.documentElement.style.transformOrigin='50% 50%';document.documentElement.style.filter='brightness(\(brightness)) saturate(\(saturation))';document.documentElement.style.transform='scale(\(scale))';if(document.body)document.body.style.background='transparent';const container=document.getElementById('i16');const pulse=container&&container.querySelector('animateTransform[type=scale]');if(pulse){if(!pulse.hasAttribute('data-aivanta-scale'))pulse.setAttribute('data-aivanta-scale',pulse.getAttribute('values')||'');const saved=pulse.getAttribute('data-aivanta-scale');if(\(speaking)){const fixed=Array(saved.split(';').length).fill('1 1').join('; ');if(pulse.getAttribute('values')!==fixed){pulse.setAttribute('values',fixed);pulse.beginElement();}}else if(pulse.getAttribute('values')!==saved){pulse.setAttribute('values',saved);pulse.beginElement();}}"
            view.evaluateJavaScript(css)
        }
    }
}
