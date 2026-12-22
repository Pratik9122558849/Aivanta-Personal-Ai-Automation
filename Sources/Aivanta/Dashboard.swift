import AppKit
import AVFoundation
import Combine
import SwiftUI

/// The Aivanta window: a sidebar of pages, a status bar on top, and the page.
struct DashboardView: View {
    @ObservedObject var c: Controller
    @State private var page: Page
    init(c: Controller, page: Page = .home) { self.c = c; _page = State(initialValue: page) }

    enum Page: String, CaseIterable, Identifiable {
        case home = "Home", character = "Character", voice = "Voice", talking = "Talking"
        case activity = "Activity", vault = "Vault", connection = "Connection", settings = "Settings"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .home: return "house"
            case .character: return "theatermasks"
            case .voice: return "waveform"
            case .talking: return "mic"
            case .activity: return "clock.arrow.circlepath"
            case .vault: return "lock.shield"
            case .connection: return "link"
            case .settings: return "slider.horizontal.3"
            }
        }
    }

    static let bg = Color(red: 0.035, green: 0.055, blue: 0.09)
    static let side = Color(red: 0.025, green: 0.04, blue: 0.07)
    static let card = Color(red: 0.07, green: 0.105, blue: 0.16)
    static let line = Color.white.opacity(0.085)
    static let dim = Color(red: 0.63, green: 0.72, blue: 0.84)

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(page: $page)
                .frame(width: 214)
                .background(Self.side)
            Rectangle().fill(Self.line).frame(width: 1)
            VStack(spacing: 0) {
                TopBar(c: c)
                Rectangle().fill(Self.line).frame(height: 1)
                ScrollView {
                    Group {
                        switch page {
                        case .home: HomePage(c: c, go: { page = $0 })
                        case .character: CharacterPage(c: c)
                        case .voice: VoicePage(c: c)
                        case .talking: TalkingPage(c: c)
                        case .activity: ActivityPage(c: c)
                        case .vault: VaultPage()
                        case .connection: ConnectionPage(c: c)
                        case .settings: SettingsPage()
                        }
                    }
                    .padding(.horizontal, 32).padding(.vertical, 26)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(Self.bg)
        }
        .frame(minWidth: 900, minHeight: 600)
        .preferredColorScheme(.dark)
        .tint(Brand.blue)
    }
}

// MARK: - Frame

private struct Sidebar: View {
    @Binding var page: DashboardView.Page
    @AppStorage(AppDelegate.characterModeKey) private var mode = "talking"

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                AivantaLogo(size: 36).shadow(color: Brand.blue.opacity(0.3), radius: 8)
                Text("Aivanta").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
            .padding(.leading, 10).padding(.top, 34).padding(.bottom, 22)
            ForEach(DashboardView.Page.allCases) { p in
                Button { page = p } label: {
                    HStack(spacing: 12) {
                        Image(systemName: p.icon).frame(width: 20)
                        Text(p.rawValue)
                        Spacer()
                    }
                    .font(.system(size: 14, weight: page == p ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(page == p ? .white : DashboardView.dim)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(page == p ? Brand.blue.opacity(0.16) : .clear))
                    .overlay(alignment: .leading) {
                        if page == p { Capsule().fill(Brand.blue).frame(width: 3, height: 18).offset(x: -1) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Label("Character on screen", systemImage: "rectangle.inset.topright.filled")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                Segmented(options: [("always", "Always"), ("talking", "Talking"), ("hidden", "Hidden")], value: $mode)
                Text(modeHint).font(.system(size: 11)).foregroundStyle(DashboardView.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.04)))
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 12)
    }

    var modeHint: String {
        switch mode {
        case "always": return "Stays on screen. Drag it anywhere."
        case "hidden": return "Never shown. Aivanta still talks and works."
        default: return "Shows up when you talk, hides 4 s after."
        }
    }
}

private struct TopBar: View {
    @ObservedObject var c: Controller
    @AppStorage(Controller.modelKey) private var model = Controller.defaultModel

    var body: some View {
        HStack(spacing: 12) {
            Text(Live.modelTitle(model)).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            Spacer()
            Chip(text: c.on ? (c.mode == .handsFree ? "Hands-free" : "Push to talk") : "Off",
                 color: c.on ? Color(red: 0.35, green: 0.9, blue: 0.6) : DashboardView.dim)
            HStack(spacing: 5) {
                Image(systemName: c.micOpen && c.on ? "mic.fill" : "mic.slash")
                Text(c.micOpen && c.on ? "Mic on" : "Mic off")
            }
            .font(.system(size: 13, weight: .medium)).foregroundStyle(c.micOpen && c.on ? Brand.blue : DashboardView.dim)
            Button { c.stop() } label: {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).frame(width: 9, height: 9)
                    Text("Stop").fontWeight(.semibold)
                }
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(c.on ? .white : DashboardView.dim)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.15)))
            }
            .buttonStyle(.plain).disabled(!c.on)
        }
        .padding(.horizontal, 24).frame(height: 54)
        .padding(.top, 8)
    }
}

// MARK: - Pages

private struct HomePage: View {
    @ObservedObject var c: Controller
    var go: (DashboardView.Page) -> Void
    @State private var task = ""
    @AppStorage(Controller.callMeKey) private var callMe = "Sir"
    @AppStorage(Controller.skinKey) private var skinName = "bit"

    static let ideas = ["Pause YouTube", "Milk and bread in my Flipkart cart", "Flights Indore to Delhi tomorrow"]

    var body: some View {
        VStack(spacing: 18) {
            CharacterArt(skin: Skin.resolve(skinName), mood: c.on ? .listening : .idle, level: c.level, height: 110)
                .padding(.top, 20)
            VStack(spacing: 6) {
                Text("What shall we do today, \(callMe.isEmpty ? "Sir" : callMe)?")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text("Hold \(AppDelegate.hotKeyLabel) and speak, or type a task.").font(.system(size: 14)).foregroundStyle(DashboardView.dim)
            }
            HStack(spacing: 10) {
                TextField("Tell Aivanta what to do…", text: $task)
                    .textFieldStyle(.plain).font(.system(size: 16))
                    .onSubmit(send)
                Button { c.toggle() } label: {
                    Image(systemName: c.on ? "mic.fill" : "mic").font(.system(size: 16, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(c.on ? Brand.blue.opacity(0.25) : Color.white.opacity(0.07)))
                        .foregroundStyle(c.on ? Brand.blue : .white)
                }
                .buttonStyle(.plain).help(c.on ? "Stop listening" : "Start hands-free")
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(task.isEmpty ? Color.white.opacity(0.15) : Brand.blue))
                        .foregroundStyle(Color(red: 0.09, green: 0.07, blue: 0.05))
                }
                .buttonStyle(.plain).disabled(task.isEmpty || !c.hasKey)
            }
            .padding(.leading, 20).padding(.trailing, 8).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 28).fill(DashboardView.card))
            .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.08)))
            .frame(maxWidth: 620)
            HStack(spacing: 8) {
                ForEach(Self.ideas, id: \.self) { idea in
                    Button { task = idea } label: {
                        Text(idea).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().strokeBorder(Color.white.opacity(0.14)))
                    }.buttonStyle(.plain)
                }
            }
            if !c.hasKey {
                Button("Add your Gemini key to start") { go(.connection) }.buttonStyle(PrimaryButton())
            }
            HStack(spacing: 28) {
                let d = UsageStore.day()
                let total = d["total"] ?? 0, mine = max(0, total - (d["test_total"] ?? 0))
                let share = total > 0 ? Double(mine) / Double(total) : 0
                MiniStat(big: "₹" + String(format: "%.1f", UsageStore.inr(d) * share), small: "your use today (estimate)")
                MiniStat(big: mine.formatted(), small: "your tokens today")
                MiniStat(big: "\(c.history.filter { Calendar.current.isDateInToday($0.at) }.count)", small: "requests today")
            }
            .padding(.top, 14)
            Button("See activity and costs") { go(.activity) }.buttonStyle(.link)
        }
        .frame(maxWidth: .infinity)
    }

    func send() {
        let t = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        c.typed(t)
        task = ""
    }
}

private struct CharacterPage: View {
    @ObservedObject var c: Controller
    @AppStorage(Controller.skinKey) private var skinName = "bit"
    @AppStorage(Controller.voiceKey) private var voice = Controller.defaultVoice
    @AppStorage(AppDelegate.characterModeKey) private var mode = "talking"
    @AppStorage(Controller.assistantNameKey) private var assistantName = "Aivanta"

    var body: some View {
        PageTitle("Character", "Who sits on your screen and how they talk.")
            .onAppear {
                if skinName == "iron" || skinName == "doom" {
                    skinName = Skin.nova.rawValue
                    voice = Skin.nova.voice
                }
            }
        HStack(spacing: 14) {
            ForEach(Skin.allCases) { k in card(k) }
        }
        Card("Wake name") {
            LabeledRow("Call the character") {
                TextField("Aivanta", text: $assistantName).textFieldStyle(.roundedBorder).frame(width: 190)
            }
            Text("The wake phrase defaults to “Hey \(assistantName.isEmpty ? "Aivanta" : assistantName)”. You can change it under Talking.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: assistantName) { _, _ in
            if UserDefaults.standard.bool(forKey: Controller.wakeEnabledKey) { c.updateWakeListening() }
        }
        Card("On screen") {
            Segmented(options: AppDelegate.CharacterMode.allCases.map { ($0.rawValue, $0.title) }, value: $mode)
            Row(icon: "hand.draw", text: "Drag the character to any spot on any screen. Aivanta remembers it.")
            Row(icon: "hand.tap", text: "Click the character to start or stop hands-free.")
            Row(icon: "menubar.arrow.up.rectangle", text: "The arrow in the menu bar can also switch this.")
            HStack {
                Button("Put it back at the top") { AppDelegate.shared?.resetPosition() }
                Spacer()
            }
        }
    }

    func card(_ k: Skin) -> some View {
        let on = skinName == k.rawValue
        return Button { skinName = k.rawValue; voice = k.voice } label: {
            VStack(spacing: 10) {
                CharacterArt(skin: k, mood: on ? .speaking : .idle, level: 0, height: 96)
                    .frame(height: 110)
                VStack(spacing: 3) {
                    Text(k.title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Text(k.blurb).font(.system(size: 11.5)).foregroundStyle(DashboardView.dim)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text("Voice: \(k.voice)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Brand.blue.opacity(0.9))
                        .padding(.top, 2)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 230, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 16).fill(on ? Brand.blue.opacity(0.13) : DashboardView.card))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? Brand.blue : Color.white.opacity(0.06), lineWidth: on ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct VoicePage: View {
    @ObservedObject var c: Controller
    @ObservedObject var preview = VoicePreview.shared
    @AppStorage(Controller.voiceKey) private var voice = Controller.defaultVoice
    @AppStorage(Controller.callMeKey) private var callMe = "Sir"
    @AppStorage(Controller.languageKey) private var language = "auto"
    @AppStorage(Controller.skinKey) private var skinName = "bit"
    @AppStorage(Controller.myAccountsKey) private var myAccounts = ""

    static let voices: [(String, String)] = [
        ("Charon", "Deep, calm male · the Jarvis pick"), ("Orus", "Firm, steady male"),
        ("Puck", "Upbeat, friendly male"), ("Fenrir", "Lively, energetic male"),
        ("Kore", "Firm, clear female"), ("Aoede", "Light, breezy female"),
        ("Leda", "Young, bright female"), ("Zephyr", "Soft, bright female"),
    ]

    var body: some View {
        PageTitle("Voice", "Press ▶ to hear a voice right here. Nothing else starts.")
        Card("Voices") {
            VStack(spacing: 4) {
                ForEach(Self.voices, id: \.0) { v in row(v.0, v.1) }
                Text("Indian English · female")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Brand.cyan)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.top, 12)
                ForEach(VoiceCatalog.indianFemale, id: \.0) { v in row(v.0, v.1) }
            }
            if let p = preview.problem { Text(p).font(.caption).foregroundStyle(.red) }
            Text("Each voice says a line as your current character. The first play of a voice costs about 200 tokens (under ₹0.01); after that it is saved on this Mac.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
        }
        Card("How Aivanta talks to you") {
            LabeledRow("Call me") {
                TextField("Sir", text: $callMe).textFieldStyle(.roundedBorder).frame(width: 160)
            }
            LabeledRow("Reply language") {
                Picker("", selection: $language) {
                    Text("Match my language").tag("auto")
                    Text("Always English").tag("english")
                    Text("Always Hinglish").tag("hinglish")
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("My accounts").foregroundStyle(DashboardView.dim)
                TextField("YouTube @MyChannel, Instagram my.handle", text: $myAccounts).textFieldStyle(.roundedBorder)
                Text("So “my channel” or “my reels” goes to the right place.").font(.caption).foregroundStyle(DashboardView.dim)
            }
            Text("Changes apply to the next session.").font(.caption).foregroundStyle(DashboardView.dim)
        }
    }

    func row(_ name: String, _ desc: String) -> some View {
        let on = voice == name
        let state: PlayState = preview.loading == name ? .loading : (preview.playing == name ? .playing : .idle)
        return HStack(spacing: 12) {
            Button { voice = name } label: {
                HStack(spacing: 12) {
                    Circle().strokeBorder(on ? Brand.blue : DashboardView.dim.opacity(0.5), lineWidth: 2)
                        .background(Circle().fill(on ? Brand.blue : .clear).padding(4))
                        .frame(width: 16, height: 16)
                    Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).frame(width: 70, alignment: .leading)
                    Text(desc).font(.system(size: 13)).foregroundStyle(DashboardView.dim).lineLimit(1)
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                VoicePreview.shared.play(voice: name, skin: Skin.resolve(skinName), name: callMe.isEmpty ? "Sir" : callMe)
            } label: {
                HStack(spacing: 6) {
                    switch state {
                    case .loading: ProgressView().controlSize(.small).frame(width: 12, height: 12)
                    case .playing: Image(systemName: "stop.fill")
                    case .idle: Image(systemName: "play.fill")
                    }
                    Text(state == .playing ? "Stop" : "Test voice").fixedSize()
                }
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(state == .idle ? .white : Brand.blue)
                .padding(.horizontal, 11).padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(state == .idle ? 0.07 : 0.12)))
            }
            .buttonStyle(.plain).disabled(!c.hasKey)
        }
        .padding(.vertical, 6).padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 9).fill(on ? Brand.blue.opacity(0.12) : .clear))
    }

    enum PlayState { case idle, loading, playing }
}

private struct TalkingPage: View {
    @ObservedObject var c: Controller
    @AppStorage(AppDelegate.hotKeyKey) private var hotKey = "optSpace"
    @AppStorage(Controller.tapKey) private var tapHandsFree = true
    @AppStorage(Controller.stopWordsKey) private var stopWords = Controller.defaultStopWords
    @AppStorage(Controller.idleKey) private var idle = 45
    @AppStorage(Controller.wakeEnabledKey) private var wakeEnabled = false
    @AppStorage(Controller.wakePhraseKey) private var wakePhrase = ""
    @AppStorage(Controller.assistantNameKey) private var assistantName = "Aivanta"

    var body: some View {
        PageTitle("Talking", "How you start, stop and hand over the mic.")
        Card("Wake word") {
            LabeledRow("Listen for “\(effectiveWakePhrase)”") {
                Toggle("", isOn: $wakeEnabled).labelsHidden().toggleStyle(.switch)
                    .onChange(of: wakeEnabled) { _, _ in c.updateWakeListening() }
            }
            LabeledRow("Wake phrase") {
                TextField("Hey \(assistantName.isEmpty ? "Aivanta" : assistantName)", text: $wakePhrase)
                    .textFieldStyle(.roundedBorder).frame(width: 230)
                    .onChange(of: wakePhrase) { _, _ in if wakeEnabled { c.updateWakeListening() } }
            }
            .onChange(of: assistantName) { _, _ in if wakeEnabled && wakePhrase.isEmpty { c.updateWakeListening() } }
            Text(c.wakeStatus).font(.caption).foregroundStyle(DashboardView.dim)
            Text("When heard, Aivanta opens hands-free and says “Hi \(c.callMe.isEmpty ? "Sir" : c.callMe)”. Wake listening is local and pauses during a voice session. Always, Talking and Hidden still control only the character’s visibility.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
        }
        Card("Shortcut") {
            LabeledRow("Talk key") {
                Picker("", selection: $hotKey) {
                    ForEach(AppDelegate.hotKeys, id: \.id) { Text($0.label).tag($0.id) }
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
            }
            Row(icon: "hand.point.down", text: "Hold \(label): talk, let go to send. The mic is off otherwise.")
            LabeledRow("Tap \(label) for hands-free (tap again to stop)") {
                Toggle("", isOn: $tapHandsFree).labelsHidden().toggleStyle(.switch)
            }
        }
        Card("Stop words") {
            TextField(Controller.defaultStopWords, text: $stopWords).textFieldStyle(.roundedBorder)
            Text("Say any of these (comma separated) and Aivanta says goodbye and turns the mic off. The stop button on the character and in this window stops everything at once.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
            Button("Reset to default") { stopWords = Controller.defaultStopWords }.buttonStyle(.link)
        }
        Card("Quiet time") {
            LabeledRow("Close a push-to-talk session after") {
                Picker("", selection: $idle) {
                    Text("30 s").tag(30); Text("45 s").tag(45); Text("90 s").tag(90); Text("3 min").tag(180)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            Text("A new session starts with an empty memory, which keeps every request cheap. Hands-free closes after 3 quiet minutes.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    var label: String { AppDelegate.hotKeys.first { $0.id == hotKey }?.label ?? "⌥ Space" }
    var effectiveWakePhrase: String { wakePhrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Hey \(assistantName.isEmpty ? "Aivanta" : assistantName)" : wakePhrase }
}

private struct ActivityPage: View {
    @ObservedObject var c: Controller
    @State private var taskContext = TaskMemory.context

    var body: some View {
        let d = UsageStore.day()
        let total = d["total"] ?? 0, test = d["test_total"] ?? 0
        PageTitle("Activity", "What Aivanta did and what it cost, on this Mac only.")
        Card("Task memory") {
            Text(taskContext.isEmpty ? "No active or paused task checkpoints." : taskContext)
                .font(.system(size: 13)).foregroundStyle(taskContext.isEmpty ? DashboardView.dim : .white)
                .fixedSize(horizontal: false, vertical: true)
            Text("Aivanta saves short task goals and progress on this Mac so it can resume matching work later. Credentials and passwords are excluded.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: TaskMemory.changed).receive(on: RunLoop.main)) { _ in
            taskContext = TaskMemory.context
        }
        Card("Today") {
            HStack(alignment: .firstTextBaseline, spacing: 30) {
                MiniStat(big: "₹" + String(format: "%.1f", UsageStore.inr(d)), small: "estimated cost")
                MiniStat(big: total.formatted(), small: "tokens")
                MiniStat(big: "\(c.todaySessions)", small: "sessions")
            }
            if test > 0 {
                Text("\(test.formatted()) of these tokens (\(total > 0 ? test * 100 / total : 0)%) were automated test runs while Aivanta was being built, not your own use.")
                    .font(.callout).foregroundStyle(Brand.blue)
            }
            VStack(spacing: 6) {
                ForEach(UsageStore.names, id: \.0) { k, name in
                    HStack {
                        Text(name).foregroundStyle(DashboardView.dim)
                        Spacer()
                        Text((d[k] ?? 0).formatted()).monospacedDigit().foregroundStyle(.white).frame(width: 110, alignment: .trailing)
                        Text("₹" + String(format: "%.2f", UsageStore.inr(d, kind: k))).monospacedDigit().foregroundStyle(.white).frame(width: 80, alignment: .trailing)
                    }
                    .font(.system(size: 13))
                }
            }
            .padding(.top, 4)
            Text("Why it adds up: every turn resends the whole conversation (instructions, page text, screenshots) to Gemini, so one 5-task request is about 20,000 tokens (≈₹1.5). Estimate at Google's paid Live rates: $0.75/M text in, $1/M images, $3/M voice in, $4.50/M text out, $12/M voice out, ₹\(Int(UsageStore.inrPerUsd))/$. Your Google AI Studio billing page is the exact figure.")
                .font(.caption).foregroundStyle(DashboardView.dim).fixedSize(horizontal: false, vertical: true)
        }
        Card("Last 7 days") {
            let week = UsageStore.week()
            let top = max(week.map(\.1).max() ?? 0, 1)
            HStack(alignment: .bottom, spacing: 14) {
                ForEach(week, id: \.0) { label, inr, _ in
                    VStack(spacing: 5) {
                        Text(inr > 0 ? "₹" + String(format: "%.0f", inr) : "").font(.system(size: 10.5)).foregroundStyle(DashboardView.dim)
                        RoundedRectangle(cornerRadius: 4).fill(label == "Today" ? Brand.blue : Brand.blue.opacity(0.45))
                            .frame(height: max(3, 90 * inr / top))
                        Text(label).font(.system(size: 11)).foregroundStyle(DashboardView.dim)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 125)
        }
        Card("Recent requests") {
            if c.history.isEmpty {
                Text("Nothing yet. Requests show up here after Aivanta answers.").foregroundStyle(DashboardView.dim)
            }
            ForEach(c.history.prefix(30)) { r in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(r.at.formatted(date: .omitted, time: .shortened)).font(.system(size: 11.5)).foregroundStyle(DashboardView.dim)
                        if r.test { Chip(text: "test", color: DashboardView.dim) }
                        Text(r.text.isEmpty ? "(voice)" : r.text).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        Text("\(r.tools.count) actions · \(r.tokens.formatted()) tokens").font(.system(size: 11.5)).foregroundStyle(DashboardView.dim)
                    }
                    if !r.said.isEmpty {
                        Text("“\(r.said)”").font(.system(size: 12.5)).foregroundStyle(DashboardView.dim).lineLimit(2)
                    }
                }
                .padding(.vertical, 6)
                Divider().opacity(0.4)
            }
            if !c.history.isEmpty {
                HStack {
                    Spacer()
                    Button("Clear history") { Request.clear(); c.history = [] }
                }
            }
        }
    }
}

private struct VaultPage: View {
    @State private var entries = Keychain.vaultEntries()
    @State private var name = ""
    @State private var url = "https://"
    @State private var username = ""
    @State private var password = ""
    @State private var notes = ""
    @State private var status = ""
    @State private var reveal = false
    @State private var deleteTarget: Keychain.VaultEntry?

    var body: some View {
        PageTitle("Private vault", "Save sign-ins on this Mac. Credentials stay in Keychain and are never sent to Gemini or added to activity logs.")
        Card("Add a login") {
            LabeledRow("Name") { TextField("Work, GitHub, bank…", text: $name).textFieldStyle(.roundedBorder) }
            LabeledRow("Login URL") { TextField("https://example.com/login", text: $url).textFieldStyle(.roundedBorder) }
            LabeledRow("Username / email") { TextField("Username", text: $username).textFieldStyle(.roundedBorder) }
            LabeledRow("Password") {
                HStack {
                    Group {
                        if reveal { TextField("Password", text: $password) }
                        else { SecureField("Password", text: $password) }
                    }.textFieldStyle(.roundedBorder)
                    Button { reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye") }.buttonStyle(.borderless)
                }
            }
            LabeledRow("Notes (optional)") { TextField("Account hint", text: $notes).textFieldStyle(.roundedBorder) }
            HStack {
                Button("Save securely", action: save).buttonStyle(PrimaryButton()).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || username.isEmpty || password.isEmpty)
                if !status.isEmpty { Text(status).font(.caption).foregroundStyle(DashboardView.dim) }
            }.padding(.top, 5)
        }
        Card("Saved logins · \(entries.count)") {
            if entries.isEmpty {
                Text("No saved logins yet. Add one above. The password is stored in the macOS Keychain.")
                    .font(.system(size: 13)).foregroundStyle(DashboardView.dim)
            } else {
                ForEach(entries) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: "key.horizontal").foregroundStyle(Brand.blue).frame(width: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                            Text("\(entry.username) · \(entry.url)").font(.caption).foregroundStyle(DashboardView.dim).lineLimit(1)
                            if !entry.notes.isEmpty { Text(entry.notes).font(.caption2).foregroundStyle(DashboardView.dim) }
                        }
                        Spacer()
                        Button("Open") { Task { status = await Vault.open(entry) } }
                        Button("Use login") { Task { status = await Vault.login(entry) } }.buttonStyle(PrimaryButton())
                        Button(role: .destructive) { deleteTarget = entry } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                    }
                    .padding(.vertical, 7)
                    if entry.id != entries.last?.id { Divider().opacity(0.35) }
                }
            }
        }
        Card("How it works") {
            Row(icon: "lock.fill", text: "Login details are encrypted by macOS Keychain and set to remain on this Mac.")
            Row(icon: "eye.slash", text: "Gemini only sees the saved entry name or website, never the username or password.")
            Row(icon: "hand.raised", text: "Use login opens the saved site, fills clearly labeled sign-in fields, and submits the form. Aivanta still checks the page before claiming the login succeeded.")
            Row(icon: "trash", text: "Remove an entry here to delete it from Keychain.")
        }
        .alert("Delete saved login?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Cancel", role: .cancel) { deleteTarget = nil }
            Button("Delete", role: .destructive) {
                if let target = deleteTarget { Keychain.deleteVaultEntry(target.id) }
                entries = Keychain.vaultEntries(); deleteTarget = nil
            }
        } message: { Text("This removes the login and password from this Mac's Keychain.") }
        .onAppear { entries = Keychain.vaultEntries() }
        .onReceive(NotificationCenter.default.publisher(for: Keychain.vaultChanged).receive(on: RunLoop.main)) { _ in
            entries = Keychain.vaultEntries()
        }
    }

    private func save() {
        var rawURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawURL.contains("://") { rawURL = "https://" + rawURL }
        guard let parsed = URL(string: rawURL), ["https", "http"].contains(parsed.scheme?.lowercased() ?? ""), parsed.host != nil else {
            status = "Enter a valid http or https login URL."; return
        }
        let item = Keychain.VaultEntry(id: UUID().uuidString, name: name.trimmingCharacters(in: .whitespaces),
                                       url: parsed.absoluteString, username: username, password: password,
                                       notes: notes, updatedAt: Date())
        guard Keychain.saveVaultEntry(item) else { status = "Keychain save failed. Please try again."; return }
        entries = Keychain.vaultEntries()
        name = ""; url = "https://"; username = ""; password = ""; notes = ""; status = "Saved in Keychain."
    }
}

private struct ConnectionPage: View {
    @ObservedObject var c: Controller
    @State private var key = ""
    @State private var reveal = false
    @State private var note = ""
    @State private var refresh = false
    @AppStorage(Controller.modelKey) private var model = Controller.defaultModel

    static let models = [("gemini-4-live", "Gemini 4 Live · newest, best at tasks"),
                         ("gemini-3.8-live", "Gemini 3.8 Live · a little cheaper"),
                         ("gemini-2.5-flash-native-audio-latest", "Gemini 2.5 Flash audio · cheapest")]

    var body: some View {
        PageTitle("Connection", "Your AI provider and key. The key stays in this Mac's Keychain.")
        Card("Current connection") {
            HStack(spacing: 10) {
                Circle().fill(c.hasKey ? Color.green : Brand.blue).frame(width: 9, height: 9).id(refresh)
                Text(c.hasKey ? "Google Gemini · key saved" : "No key yet").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).id(refresh)
            }
            LabeledRow("Live model") {
                Picker("", selection: $model) {
                    ForEach(Self.models, id: \.0) { Text($0.1).tag($0.0) }
                    if !Self.models.contains(where: { $0.0 == model }) { Text(model).tag(model) }
                }
                .labelsHidden().pickerStyle(.menu).fixedSize()
            }
        }
        Card("Gemini API key") {
            HStack {
                Group {
                    if reveal { TextField("Gemini API key (starts with AIza…)", text: $key) }
                    else { SecureField("Gemini API key (starts with AIza…)", text: $key) }
                }.textFieldStyle(.roundedBorder)
                Button { reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye") }.buttonStyle(.borderless)
            }
            HStack {
                Button("Paste") {
                    key = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    note = key.isEmpty ? "The clipboard has no text." : "Pasted \(key.count) characters. Click Save key."
                }
                Button("Save key") { save() }.buttonStyle(PrimaryButton())
                Spacer()
                Link("Get a key at Google AI Studio", destination: URL(string: "https://aistudio.google.com/apikey")!)
                Button("Remove") { Keychain.delete(Controller.keyAccount); note = "Key removed."; refresh.toggle() }
            }
            if !note.isEmpty { Text(note).font(.caption).foregroundStyle(DashboardView.dim) }
        }
        Card("Safety") {
            Row(icon: "cart.badge.questionmark", text: "Aivanta never places an order or pays. It fills the cart and stops.")
            Row(icon: "paperplane", text: "It asks before sending a message, posting or deleting. Emails are saved as drafts.")
            Row(icon: "eye", text: "It only says something is done when it has seen it on screen.")
            Row(icon: "lock", text: "Screen and voice go only to Google, only while a session runs.")
        }
    }

    func save() {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { note = "The field is empty. Click Paste, or press ⌘V in the field."; return }
        if Keychain.save(Controller.keyAccount, k) {
            key = ""
            note = "Saved. Press \(AppDelegate.hotKeyLabel) and talk." + (k.hasPrefix("AIza") ? "" : " (Gemini keys usually start with AIza.)")
            Trace.log("key_saved", ["length": k.count])
        } else { note = "Couldn't save to the Keychain. Try again." }
        refresh.toggle()
    }
}

private struct SettingsPage: View {
    @State private var permissionRefresh = false

    var body: some View {
        let _ = permissionRefresh
        PageTitle("Settings", "Permissions, logs and version.")
        Card("Permissions") {
            perm("Accessibility", "to click and type", AX.trusted) {
                let o = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(o)
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            perm("Screen Recording", "to see the full screen, Finder, apps and Trash", Screen.canCapture) {
                CGRequestScreenCaptureAccess()
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
            perm("Microphone", "to hear you", AVCaptureDevice.authorizationStatus(for: .audio) == .authorized) {
                AVCaptureDevice.requestAccess(for: .audio) { _ in }
            }
            HStack {
                Image(systemName: "internaldrive").foregroundStyle(Brand.blue)
                Text("Full Disk Access").foregroundStyle(.white)
                Text("to search and read files anywhere, including protected folders").foregroundStyle(DashboardView.dim)
                Spacer()
                Button("Open Settings") { LocalFiles.openFullDiskAccessSettings() }
            }
            .help("macOS requires you to enable Aivanta manually under Privacy & Security > Full Disk Access.")
        }
        Card("Logs") {
            HStack {
                Text("Every request, action, result and timing, on this Mac only.").foregroundStyle(DashboardView.dim)
                Spacer()
                Button("Show trace") { NSWorkspace.shared.activateFileViewerSelecting([Trace.file]) }
            }
        }
        Card("About") {
            Text("Aivanta \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · made by Pratik Shourabh")
                .foregroundStyle(.white)
            Text("If you just changed a permission, quit and reopen Aivanta so macOS can apply it.")
                .font(.caption).foregroundStyle(DashboardView.dim)
            if UserDefaults.standard.bool(forKey: "devInbox") {
                Text("Developer test inbox is on (used for automated tests).").font(.caption).foregroundStyle(Brand.blue)
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                permissionRefresh.toggle()
            }
        }
    }

    func perm(_ title: String, _ why: String, _ ok: Bool, fix: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(ok ? .green : Brand.blue)
            Text(title).foregroundStyle(.white)
            Text(why).foregroundStyle(DashboardView.dim)
            Spacer()
            if !ok { Button("Allow", action: fix) }
        }
    }
}

// MARK: - Pieces

/// The character as it looks on screen.
struct CharacterArt: View {
    var skin: Skin
    var mood: BitView.Mood
    var level: Float
    var height: CGFloat

    var body: some View {
        if skin == .bit {
            BitView(mood: mood, level: level, scale: height / 60)
        } else if skin == .nova {
            GalaxyOrb(mood: mood, level: level, diameter: height * 0.82)
        } else if skin == .bujji {
            BujjiAnimationView(mood: mood)
                .frame(width: height, height: height)
                .scaleEffect(0.175)
        } else if skin == .lucy {
            LucyCharacterView(mood: mood, size: height * 0.82)
        } else if let art = ImageSkin.load(skin) {
            ImageSkinView(art: art, skin: skin, mood: mood, level: level, height: height)
        } else {
            SkinView(skin: skin, mood: mood, level: level, cell: height / 20)
        }
    }
}

private struct PageTitle: View {
    let title: String, sub: String
    init(_ t: String, _ s: String) { title = t; sub = s }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(sub).font(.system(size: 14)).foregroundStyle(DashboardView.dim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 6)
    }
}

private struct Card<V: View>: View {
    let title: String
    let content: V
    init(_ title: String, @ViewBuilder _ content: () -> V) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(DashboardView.card))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.05)))
        .padding(.bottom, 14)
    }
}

private struct LabeledRow<V: View>: View {
    let label: String
    let content: V
    init(_ label: String, @ViewBuilder _ content: () -> V) { self.label = label; self.content = content() }
    var body: some View {
        HStack(spacing: 12) {
            Text(label).foregroundStyle(DashboardView.dim).fixedSize()
            Spacer()
            content
        }
    }
}

private struct Row: View {
    let icon: String, text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).foregroundStyle(Brand.blue).frame(width: 18)
            Text(text).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 13))
    }
}

private struct Chip: View {
    let text: String, color: Color
    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().strokeBorder(color.opacity(0.45)))
            .fixedSize()
    }
}

private struct MiniStat: View {
    let big: String, small: String
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(big).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(.white).monospacedDigit()
            Text(small).font(.caption).foregroundStyle(DashboardView.dim)
        }
    }
}

/// A row of pill buttons, one chosen.
private struct Segmented: View {
    let options: [(String, String)]
    @Binding var value: String
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { id, label in
                Button { value = id } label: {
                    Text(label).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1)
                        .foregroundStyle(value == id ? Color(red: 0.09, green: 0.07, blue: 0.05) : DashboardView.dim)
                        .padding(.vertical, 6).frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 7).fill(value == id ? Brand.blue : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.06)))
    }
}
