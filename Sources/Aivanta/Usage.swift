import Foundation

/// Tokens per day, by kind, and what they cost. Prices are Google's paid
/// Live API rates in US dollars per million tokens (Dec 2026, from the
/// Gemini 3.8 Live table; Gemini 4 Live's audio-out price is not published,
/// so the native-audio rate is used). Change them here if Google changes them.
enum UsageStore {
    static let usdPerM: [String: Double] = ["in_text": 0.75, "in_image": 1.0, "in_audio": 3.0, "out_text": 4.5, "out_audio": 12.0]
    static let inrPerUsd = 85.0
    static let names: [(String, String)] = [("in_text", "Text in (instructions, page text, history)"), ("in_image", "Screenshots"),
                                            ("in_audio", "Your voice"), ("out_text", "Thinking and text out"), ("out_audio", "Spoken replies")]

    static func key(_ day: String) -> String { "usage-" + day }

    static func day(_ day: String = Controller.dayKey) -> [String: Int] {
        (UserDefaults.standard.dictionary(forKey: key(day)) as? [String: Int]) ?? [:]
    }

    /// Adds one session's tokens (Live.tokens) to today.
    static func add(_ t: [String: Int], test: Bool = false) {
        var d = day()
        let prompt = t["prompt"] ?? ((t["in_text"] ?? 0) + (t["in_image"] ?? 0) + (t["in_audio"] ?? 0))
        let inImage = t["in_image"] ?? 0, inAudio = t["in_audio"] ?? 0, outAudio = t["out_audio"] ?? 0
        let response = t["response"] ?? outAudio
        d["in_image", default: 0] += inImage
        d["in_audio", default: 0] += inAudio
        d["in_text", default: 0] += max(0, prompt - inImage - inAudio)
        d["out_audio", default: 0] += outAudio
        d["out_text", default: 0] += max(0, response - outAudio)
        d["total", default: 0] += t["total"] ?? (prompt + response)
        if test { d["test_total", default: 0] += t["total"] ?? 0 }
        UserDefaults.standard.set(d, forKey: key(Controller.dayKey))
    }

    static func inr(_ d: [String: Int], kind: String) -> Double {
        Double(d[kind] ?? 0) / 1_000_000 * (usdPerM[kind] ?? 0) * inrPerUsd
    }
    static func inr(_ d: [String: Int]) -> Double { usdPerM.keys.reduce(0) { $0 + inr(d, kind: $1) } }

    /// Last 7 days, oldest first: (label, rupees, tokens).
    static func week() -> [(String, Double, Int)] {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let l = DateFormatter(); l.dateFormat = "EEE"
        return (0..<7).reversed().map { back in
            let date = Calendar.current.date(byAdding: .day, value: -back, to: Date())!
            let d = day(f.string(from: date))
            return (back == 0 ? "Today" : l.string(from: date), inr(d), d["total"] ?? 0)
        }
    }

    static func stableHash(_ s: String) -> String {
        var h: UInt64 = 5381
        for b in s.utf8 { h = (h &* 33) ^ UInt64(b) }
        return String(h, radix: 36)
    }
}

/// One request, for the Activity page. Kept on this Mac only (last 100).
struct Request: Codable, Identifiable {
    var id = UUID()
    var at: Date
    var text: String
    var said: String
    var tools: [String]
    var tokens: Int
    var test: Bool

    static let key = "history"
    static func all() -> [Request] {
        guard let d = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Request].self, from: d)) ?? []
    }
    static func add(_ r: Request) {
        var a = all(); a.insert(r, at: 0); if a.count > 100 { a = Array(a.prefix(100)) }
        UserDefaults.standard.set(try? JSONEncoder().encode(a), forKey: key)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
