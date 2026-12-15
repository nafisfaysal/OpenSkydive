import AVFoundation
import AppKit
import Combine
import Speech

enum Drawer { case none, settings, activity, examples }
enum Preference: String, CaseIterable {
    case access = "Access"
    case engine = "Model"
    case general = "General"
}
enum Shortcut: String, CaseIterable {
    case space = "⌃⌥Space"
    case d = "⌃⌥D"
    case s = "⌃⌥S"
    var code: UInt32 {
        switch self {
        case .space: return 49
        case .d: return 2
        case .s: return 1
        }
    }
}
struct Approval: Identifiable {
    let id = UUID()
    let intent: Intent
    let app: String
}
struct Entry: Identifiable {
    let id = UUID()
    let symbol: String
    let value: String
}

@MainActor
final class Session: ObservableObject {
    @Published var prompt = ""
    @Published var message = ""
    @Published var error = false
    @Published var busy = false
    @Published var listening = false
    @Published var startingVoice = false
    @Published var transcript = ""
    @Published var capture = false
    @Published var marks = false
    @Published var pending: Approval?
    @Published var activity: [Entry] = []
    @Published var drawer: Drawer = .none
    @Published var tab: Preference = .access
    @Published var practice = false
    @Published var screenAccess = false
    @Published var inputAccess = false
    @Published var micAccess = false
    @Published var mode: Mode = .review
    @Published var engine: Engine = .device {
        didSet {
            if engine != oldValue {
                resetConversation()
                cloudOK = false
                if oldValue == .qwen { ModelProcess.qwen.shutdown() }
            }
        }
    }
    @Published var useDexter = false {
        didSet { if !useDexter { Dexter.shared.shutdown() } }
    }
    @Published var cloudOK = false
    @Published var apiKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? ""
    @Published var ollama = UserDefaults.standard.string(forKey: "ollama") ?? "qwen3-vl:4b" {
        didSet { UserDefaults.standard.set(ollama, forKey: "ollama") }
    }
    @Published var openAI = UserDefaults.standard.string(forKey: "openai") ?? "gpt-5.4-mini" {
        didSet { UserDefaults.standard.set(openAI, forKey: "openai") }
    }
    @Published var instructions = UserDefaults.standard.string(forKey: "instructions") ?? "" {
        didSet { UserDefaults.standard.set(instructions, forKey: "instructions") }
    }
    @Published var locale = UserDefaults.standard.string(forKey: "locale") ?? "en-US" {
        didSet { UserDefaults.standard.set(locale, forKey: "locale") }
    }
    @Published var pace = Pace(rawValue: UserDefaults.standard.string(forKey: "pace") ?? "") ?? .normal {
        didSet { UserDefaults.standard.set(pace.rawValue, forKey: "pace") }
    }
    @Published var ink = Ink(rawValue: UserDefaults.standard.string(forKey: "ink") ?? "") ?? .mint {
        didSet { UserDefaults.standard.set(ink.rawValue, forKey: "ink") }
    }
    @Published var shortcut = Shortcut(rawValue: UserDefaults.standard.string(forKey: "shortcut") ?? "") ?? .space {
        didSet {
            UserDefaults.standard.set(shortcut.rawValue, forKey: "shortcut")
            changeShortcut()
        }
    }
    @Published var limit = 12
    @Published var focusToken = 0
    @Published var canResume = false
    @Published var shortcutWorks = true

    var hidePanel: () -> Void = {}
    var releaseInput: () -> Void = {}
    var display: () -> CGDirectDisplayID = { CGMainDisplayID() }
    var preview: (Intent?, Scene?) -> Void = { _, _ in }
    var annotate: (Intent, Scene) -> Void = { _, _ in }
    var clearOverlay: () -> Void = {}
    var prepare: (Intent, Scene) throws -> Void = { _, _ in }
    var changeShortcut: () -> Void = {}
    let board = PracticeBoard()
    let voice = Voice()
    private var task: Task<Void, Never>?
    private var activeDesktop: Desktop?
    private var token = UUID()
    private var permission: CheckedContinuation<Void, Error>?
    private var context: [String] = []
    private var goal = ""
    private var completedSteps = 0
    private var voiceFollowup: String?
    private var isPreview = false
    private var dispatching = false

    var active: Bool { busy || listening || startingVoice }
    var status: String {
        if pending != nil { return "Review action" }
        if startingVoice { return "Starting mic" }
        if listening { return "Listening" }
        if capture { return "Viewing display" }
        if busy { return "Working" }
        if practice { return useDexter ? "Practice · Dexter" : "Practice" }
        let name =
            engine == .device
            ? (Planner.deviceAvailable ? "On device" : "Quick commands") : (engine == .qwen ? "Qwen" : engine.rawValue)
        if useDexter { return name + " + Dexter" }
        return name
    }

    init() {
        voice.onText = { [weak self] value in self?.transcript = value }
        voice.onPhrase = { [weak self] value, early in
            guard let self else { return }
            if early && self.busy { return }
            if !early && self.busy && self.isPreview {
                self.voiceFollowup = value
                return
            }
            self.start(value, early: early)
        }
        voice.onStop = { [weak self] in self?.stop() }
        voice.onError = { [weak self] error in
            self?.mute()
            if self?.busy != true { self?.say(error, failure: true) }
        }
        voice.onReady = { [weak self] in
            self?.startingVoice = false
            self?.listening = true
            self?.refresh()
        }
        refresh()
    }

    func refresh() {
        screenAccess = CGPreflightScreenCaptureAccess()
        inputAccess = AXIsProcessTrusted()
        micAccess =
            AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            && SFSpeechRecognizer.authorizationStatus() == .authorized
    }
    func requestScreen() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        if !CGPreflightScreenCaptureAccess() { privacy("ScreenCapture") }
        refresh()
    }
    func requestInput() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(prompt) { privacy("Accessibility") }
        refresh()
    }
    func privacy(_ section: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(section)") {
            NSWorkspace.shared.open(url)
        }
    }

    func toggleVoice() {
        if startingVoice || listening {
            mute()
            return
        }
        drawer = .none
        startingVoice = true
        voice.locale = locale
        voice.start()
    }
    func mute() {
        voice.stop()
        listening = false
        startingVoice = false
        transcript = ""
        voiceFollowup = nil
    }
    func clear() {
        clearOverlay()
        marks = false
        board.highlight = nil
    }
    func resetConversation() {
        stop(silent: true)
        clear()
        context = []
        activity = []
        prompt = ""
        message = ""
        error = false
        cloudOK = false
    }
    func tryLocalModels() {
        resetConversation()
        engine = .qwen
        useDexter = true
        mode = .review
        practice = true
        board.reset()
        start("Please mark this note as a favorite using the Star button.")
    }
    func switchTarget() {
        resetConversation()
        drawer = .none
        practice.toggle()
        board.reset()
    }
    func show(_ menu: Drawer) {
        if busy || listening || startingVoice { stop(silent: true) }
        drawer = drawer == menu ? .none : menu
        if drawer == .settings { refresh() }
    }
    func example(_ value: String) {
        prompt = value
        drawer = .none
        focusToken += 1
    }
    func say(_ text: String, failure: Bool = false) {
        message = text
        error = failure
    }
    private func log(_ symbol: String, _ text: String) {
        activity.append(Entry(symbol: symbol, value: text))
        activity = Array(activity.suffix(48))
    }
    private func remember(_ text: String) {
        context.append(String(text.prefix(300)))
        context = Array(context.suffix(12))
    }

    private func cancelWork() {
        token = UUID()
        task?.cancel()
        task = nil
        activeDesktop?.close()
        activeDesktop = nil
        let saved = permission
        pending = nil
        permission = nil
        saved?.resume(throwing: CancellationError())
        preview(nil, nil)
        busy = false
        capture = false
        canResume = false
        dispatching = false
    }
    func stop(silent: Bool = false) {
        cancelWork()
        mute()
        if !silent {
            say("Stopped. You’re in control.")
            log("stop.fill", "Stopped")
        }
    }
    func takeover() {
        guard busy, !practice, pending == nil else { return }
        let interrupted = dispatching
        cancelWork()
        mute()
        canResume = !interrupted
        say(
            interrupted
                ? "Stopped during an action. Check for partial changes before continuing."
                : "Paused for your input. Check the screen before resuming.")
    }
    func resume() {
        guard canResume else { return }
        start(goal, resuming: true)
    }
    func approve(_ id: UUID) {
        guard pending?.id == id, let saved = permission else { return }
        permission = nil
        pending = nil
        preview(nil, nil)
        releaseInput()
        saved.resume()
    }

    func submit() {
        let text = prompt.trimmed
        guard !text.isEmpty else { return }
        prompt = ""
        if listening || startingVoice { mute() }
        start(text)
    }
    func start(_ text: String, resuming: Bool = false, early: Bool = false) {
        if ["stop", "cancel", "stop now"].contains(text.searchKey) {
            stop()
            return
        }
        if ["clear", "clear marks", "clear annotations", "clear drawings"].contains(text.searchKey) {
            cancelWork()
            clear()
            say("Cleared annotations.")
            return
        }
        cancelWork()
        if engine == .openAI && Command.parse(text) == nil && (!cloudOK || apiKey.trimmed.isEmpty) {
            tab = .engine
            drawer = .settings
            prompt = text
            say("Add your API key and enable sharing for this session.", failure: true)
            return
        }
        if !resuming {
            completedSteps = 0
            goal = text
        }
        let offset = completedSteps
        let run = token
        isPreview = early
        voiceFollowup = nil
        let past = context
        let config = Options(
            engine: engine, model: engine == .openAI ? openAI : ollama,
            apiKey: engine == .openAI ? apiKey : "", mode: mode, pace: pace, instructions: instructions, limit: limit,
            dexter: useDexter)
        drawer = .none
        log("person.fill", text)
        remember("User: " + text)
        if !practice { releaseInput() }
        let desktop: Desktop =
            practice
            ? board
            : MacDesktop(
                display: display(),
                mark: { [weak self] intent, scene in
                    self?.annotate(intent, scene)
                    self?.marks = intent.action != .clear
                }, prepare: prepare, streaming: { [weak self] in if self?.token == run { self?.capture = true } })
        activeDesktop = desktop
        busy = true
        let agent = Agent(
            desktop: desktop,
            progress: { [weak self] value in
                guard self?.token == run else { return }
                self?.say(value)
            },
            review: { [weak self] intent, scene in
                guard let self, self.token == run else { throw CancellationError() }
                try await withCheckedThrowingContinuation { (callback: CheckedContinuation<Void, Error>) in
                    self.permission = callback
                    self.pending = Approval(intent: intent, app: scene.app)
                    self.preview(intent, scene)
                }
            },
            willPerform: { [weak self] intent in
                if self?.token == run { self?.dispatching = intent.action.input }
            },
            recorded: { [weak self] entry in
                guard let self, self.token == run else { return }
                self.dispatching = false
                self.completedSteps += 1
                self.log("checkmark", entry)
                self.remember("Performed: " + entry)
            })
        task = Task { [weak self] in
            do {
                let reply = try await agent.run(goal: text, previous: past, options: config, skip: offset)
                guard let self, self.token == run else { return }
                self.say(reply)
                self.log("text.bubble", reply)
                self.remember("Assistant: " + reply)
                if self.practice { self.marks = self.board.highlight != nil }
            } catch {
                guard let self, self.token == run else { return }
                self.say(error.localizedDescription, failure: true)
                self.log("exclamationmark.triangle", error.localizedDescription)
            }
            guard let self, self.token == run else { return }
            self.busy = false
            self.capture = false
            self.activeDesktop = nil
            self.task = nil
            if let next = self.voiceFollowup {
                self.voiceFollowup = nil
                self.start(next)
            }
        }
    }
}
