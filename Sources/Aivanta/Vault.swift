import AppKit
import AVFoundation
import Foundation

/// Credential use stays on-device. The model can name a saved entry, but it
/// never receives the username or password; those go straight from Keychain
/// to the frontmost login form through the local input layer.
enum Vault {
    private static let credentialPromptSpeaker = AVSpeechSynthesizer()

    static func entry(named query: String) -> Keychain.VaultEntry? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        return Keychain.vaultEntries().first { e in
            e.name.lowercased() == q || host(e.url) == q || host(e.url).hasSuffix("." + q)
        }
    }

    /// Use an existing saved login, or ask for credentials in a native secure
    /// dialog and save them to Keychain before filling the sign-in form.
    static func loginOrPrompt(site: String, browser: String = "") async -> String {
        if let saved = entry(named: site) { return await login(saved, browser: browser) }
        var raw = site.trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.contains("://") { raw = "https://" + raw }
        guard let url = URL(string: raw), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              let domain = url.host?.lowercased() else {
            return "error: I need a valid website or saved vault name to open its sign-in page."
        }
        let opened = await Apps.openURL(url.absoluteString, browser: browser)
        guard !opened.lowercased().hasPrefix("error") else { return opened }
        try? await Task.sleep(nanoseconds: 1_400_000_000)
        let fields = await MainActorHop.run { AX.items(limit: 400, budget: 1.2).filter { $0.inPage && $0.isField } }
        guard AX.frontIsBrowser else { return "error: the sign-in page did not open in a supported browser." }
        let hasPassword = fields.contains { let label = AX.norm($0.label); return label.contains("password") || label.contains("passcode") }
        let hasUsername = fields.contains { field in
            let label = AX.norm(field.label)
            return label.contains("email") || label.contains("username") || label.contains("user name") || label.contains("phone") || label.contains("mobile")
        }
        guard hasPassword && hasUsername else {
            return "Opened \(domain), but I could not identify clearly labeled username and password fields. No credentials were collected or entered."
        }
        guard let credentials = await MainActorHop.run({ Self.askForCredentials(domain: domain) }) else {
            return "Opened \(domain). The login was not saved because you cancelled the secure credential prompt."
        }
        let saved = Keychain.VaultEntry(id: UUID().uuidString, name: domain, url: url.absoluteString,
                                        username: credentials.username, password: credentials.password,
                                        notes: "", updatedAt: Date())
        if credentials.save {
            guard Keychain.saveVaultEntry(saved) else { return "The login could not be saved to macOS Keychain. No credentials were typed into the website." }
            return "Saved the login for \(domain) in this Mac’s Keychain. " + (await login(saved, browser: browser))
        }
        return await login(saved, browser: browser)
    }

    private static func askForCredentials(domain: String) -> (username: String, password: String, save: Bool)? {
        let user = NSTextField(string: "")
        user.placeholderString = "Enter username or email"
        let secret = NSSecureTextField(string: "")
        secret.placeholderString = "Enter password"
        let save = NSButton(checkboxWithTitle: "Save credentials in this Mac’s Keychain for future use", target: nil, action: nil)
        save.state = .on

        let usernameLabel = NSTextField(labelWithString: "Username / Email")
        let passwordLabel = NSTextField(labelWithString: "Password")
        usernameLabel.setContentHuggingPriority(.required, for: .horizontal)
        passwordLabel.setContentHuggingPriority(.required, for: .horizontal)
        let usernameRow = NSStackView(views: [usernameLabel, user])
        let passwordRow = NSStackView(views: [passwordLabel, secret])
        for row in [usernameRow, passwordRow] {
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 12
            row.distribution = .fill
        }
        user.widthAnchor.constraint(equalToConstant: 275).isActive = true
        secret.widthAnchor.constraint(equalToConstant: 275).isActive = true
        user.heightAnchor.constraint(equalToConstant: 28).isActive = true
        secret.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let stack = NSStackView(views: [usernameRow, passwordRow, save])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .leading
        stack.distribution = .fill
        stack.frame = NSRect(x: 0, y: 0, width: 430, height: 132)

        let alert = NSAlert()
        alert.messageText = "Sign in to \(domain)"
        alert.informativeText = "Please enter your username and password securely. You can choose to save them for future use."
        alert.accessoryView = stack
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        let spoken = AVSpeechUtterance(string: "Please enter your username and password securely. You can save them for future use.")
        spoken.voice = AVSpeechSynthesisVoice(language: "en-US")
        credentialPromptSpeaker.speak(spoken)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let username = user.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty, !secret.stringValue.isEmpty else { return nil }
        return (username, secret.stringValue, save.state == .on)
    }

    static func host(_ raw: String) -> String {
        let value = raw.contains("://") ? raw : "https://" + raw
        return URL(string: value)?.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) ?? ""
    }

    static func open(_ entry: Keychain.VaultEntry, browser: String = "") async -> String {
        guard let url = URL(string: entry.url), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else {
            return "error: this vault entry has an invalid web address"
        }
        return await Apps.openURL(url.absoluteString, browser: browser)
    }

    static func login(_ entry: Keychain.VaultEntry, browser: String = "") async -> String {
        let opened = await open(entry, browser: browser)
        guard !opened.lowercased().hasPrefix("error") else { return opened }
        try? await Task.sleep(nanoseconds: 1_400_000_000)

        let items = await MainActorHop.run { AX.items(limit: 400, budget: 1.2) }
        guard AX.frontIsBrowser else { return "error: the saved login page did not open in a supported browser" }
        let fields = items.filter { $0.inPage && $0.isField }
        let password = fields.first { let x = AX.norm($0.label); return x.contains("password") || x.contains("passcode") }
        let username = fields.first { field in
            let x = AX.norm(field.label)
            return x.contains("email") || x.contains("username") || x.contains("user name") || x.contains("phone") || x.contains("mobile")
        }
        guard let userField = username, let passField = password else {
            return "Opened the saved sign-in page, but could not safely identify both labeled username and password fields. No credentials were typed."
        }
        await MainActorHop.run {
            Self.replaceField(userField, with: entry.username)
            Self.replaceField(passField, with: entry.password)
            _ = Input.press("return")
        }
        try? await Task.sleep(nanoseconds: 700_000_000)
        return "Filled and submitted the sign-in for \(entry.name). Check the page to confirm sign-in succeeded. Credentials were not sent to Gemini or written to logs."
    }

    /// Select and clear any browser autofill or stale value before entering
    /// the saved credential, so text never gets appended to an old value.
    private static func replaceField(_ field: AX.Item, with value: String) {
        _ = AX.activate(field)
        _ = Input.press("cmd+a")
        _ = Input.press("delete")
        usleep(80_000)
        Input.type(value)
        usleep(80_000)
    }
}
