import AppKit
import PDFKit

/// Read-only local file tools. Full Disk Access is granted by the user in
/// System Settings; these operations never modify or delete local files.
enum LocalFiles {
    private static let maxTextBytes = 1_000_000
    private static let maxOutputCharacters = 30_000

    static func url(_ path: String) -> URL {
        let expanded = (path.isEmpty ? NSHomeDirectory() : (path as NSString).expandingTildeInPath)
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }

    static func list(_ path: String) -> String {
        let directory = url(path)
        do {
            let items = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey],
                options: []
            )
            let lines = try items.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                .prefix(100).map { item -> String in
                    let values = try item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey])
                    let kind = values.isDirectory == true ? "folder" : "file"
                    let size = values.fileSize.map { " · \($0) bytes" } ?? ""
                    return "\(kind) · \(item.path)\(size)"
                }
            return lines.isEmpty ? "Folder is empty: \(directory.path)" : lines.joined(separator: "\n")
        } catch {
            return accessError(path: directory.path, error: error)
        }
    }

    static func find(_ query: String, root: String, limit: Int) -> String {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !term.isEmpty else { return "error: enter a file or folder name to search for" }
        let directory = url(root)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return "error: search root is not a folder: \(directory.path)"
        }
        do { _ = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: []) }
        catch { return accessError(path: directory.path, error: error) }

        var matches: [String] = []
        var denied = false
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, error in
                if permissionDenied(error) { denied = true }
                return true
            }
        ) else { return accessError(path: directory.path, error: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))) }

        let maximum = min(max(limit, 1), 100)
        while let item = enumerator.nextObject() as? URL {
            if let values = try? item.resourceValues(forKeys: Set(keys)), values.isSymbolicLink == true { enumerator.skipDescendants() }
            if item.lastPathComponent.localizedStandardContains(term) {
                matches.append(item.path)
                if matches.count >= maximum { break }
            }
        }
        if matches.isEmpty {
            return denied ? "No matching names found. Some folders were skipped because macOS denied access. Enable Full Disk Access for Aivanta in System Settings > Privacy & Security." : "No file or folder names matching \"\(query)\" under \(directory.path)."
        }
        let note = denied ? "\nSome protected folders were skipped. Enable Full Disk Access for Aivanta in System Settings > Privacy & Security to search them." : ""
        return matches.joined(separator: "\n") + note
    }

    static func read(_ path: String) -> String {
        let file = url(path)
        do {
            let values = try file.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            guard values.isDirectory != true else { return "error: \(file.path) is a folder; use list_folder instead" }
            let isPDF = file.pathExtension.lowercased() == "pdf"
            let maximumBytes = isPDF ? 20_000_000 : maxTextBytes
            if let size = values.fileSize, size > maximumBytes {
                return isPDF ? "error: PDF is larger than the 20 MB read limit; open it instead" : "error: file is larger than the 1 MB text-read limit; open it instead"
            }
            let data = try Data(contentsOf: file, options: [.mappedIfSafe])
            guard data.count <= maximumBytes else { return isPDF ? "error: PDF is larger than the 20 MB read limit; open it instead" : "error: file is larger than the 1 MB text-read limit; open it instead" }
            if isPDF {
                guard let pdf = PDFDocument(data: data), let text = pdf.string else { return "error: couldn't extract text from PDF \(file.path)" }
                return String(text.prefix(maxOutputCharacters))
            }
            guard let text = String(data: data, encoding: .utf8) else { return "error: file is not UTF-8 text or PDF; open it instead" }
            return String(text.prefix(maxOutputCharacters))
        } catch {
            return accessError(path: file.path, error: error)
        }
    }

    @MainActor
    static func open(_ path: String) -> String {
        let file = url(path)
        guard FileManager.default.fileExists(atPath: file.path) else { return "error: file or folder not found: \(file.path)" }
        guard NSWorkspace.shared.open(file) else { return "error: macOS couldn't open \(file.path)" }
        return "Opened \(file.path)"
    }

    static func openFullDiskAccessSettings() {
        guard let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(settings)
    }

    private static func accessError(path: String, error: Error) -> String {
        if permissionDenied(error) {
            return "error: macOS blocked access to \(path). In Aivanta Settings, open Full Disk Access and enable Aivanta, then quit and reopen the app."
        }
        return "error: couldn't access \(path): \(error.localizedDescription)"
    }

    private static func permissionDenied(_ error: Error) -> Bool {
        let nsError = error as NSError
        let message = nsError.localizedDescription.lowercased()
        return nsError.code == Int(EACCES) || nsError.code == Int(EPERM) ||
            nsError.code == NSFileReadNoPermissionError || message.contains("not permitted") ||
            message.contains("permission denied") || message.contains("operation not permitted")
    }
}
