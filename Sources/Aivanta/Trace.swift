import Foundation

/// One JSON line per event in ~/Library/Logs/Aivanta/trace.jsonl.
/// Everything Aivanta hears, decides and does, with timings, so any
/// failed request can be read step by step. Keys and pictures never go in.
enum Trace {
    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Aivanta", isDirectory: true)
    static let file = dir.appendingPathComponent("trace.jsonl")
    private static let queue = DispatchQueue(label: "trace")
    private static let start = Date()
    private static var handle: FileHandle? = {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) {
            FileManager.default.createFile(atPath: file.path, contents: nil)
        }
        let h = try? FileHandle(forWritingTo: file)
        h?.seekToEndOfFile()
        return h
    }()

    /// Milliseconds since the app started.
    static var now: Double { Date().timeIntervalSince(start) * 1000 }

    static func log(_ type: String, _ data: [String: Any] = [:]) {
        var row = data
        row["type"] = type
        row["t"] = ISO8601DateFormatter.trace.string(from: Date())
        row["ms"] = Int(now)
        queue.async {
            guard JSONSerialization.isValidJSONObject(row),
                  var bytes = try? JSONSerialization.data(withJSONObject: clip(row), options: [.sortedKeys])
            else { return }
            bytes.append(0x0A)
            handle?.write(bytes)
        }
        #if DEBUG
        print("[\(type)]", data)
        #endif
    }

    private static func clip(_ row: [String: Any]) -> [String: Any] {
        row.mapValues { v in
            if let s = v as? String, s.count > 8000 { return String(s.prefix(8000)) + "…" }
            return v
        }
    }
}

extension ISO8601DateFormatter {
    static let trace: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}
