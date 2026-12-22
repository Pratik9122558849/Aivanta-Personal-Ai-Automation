import Foundation

/// Extra Gemini voices configured for Indian English pronunciation.
enum VoiceCatalog {
    static let indianFemale: [(String, String)] = [
        ("Autonoe", "Bright · Indian English female"),
        ("Callirrhoe", "Easy-going · Indian English female"),
        ("Despina", "Smooth · Indian English female"),
        ("Erinome", "Clear · Indian English female"),
        ("Gacrux", "Mature · Indian English female"),
        ("Laomedeia", "Upbeat · Indian English female"),
        ("Pulcherrima", "Forward · Indian English female"),
        ("Sulafat", "Warm · Indian English female"),
        ("Vindemiatrix", "Gentle · Indian English female"),
    ]

    static func languageCode(for voice: String) -> String? {
        indianFemale.contains(where: { $0.0 == voice }) ? "en-IN" : nil
    }
}
