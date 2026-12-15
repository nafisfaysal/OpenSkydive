import AVFoundation
import AppKit
import Combine
import Speech

enum Drawer { case none, settings, activity, examples }
enum Preference: String, CaseIterable {
    case access = "Access"
    case engine = "Model"
    case live = "Live"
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
    @Published var performingStep = false
    @Published var listening = false
    @Published var startingVoice = false
    @Published var transcript = ""
    @Published var prepareWhileSpeaking = false
    @Published var warmModels = true
    @Published var requireCanopy = UserDefaults.standard.bool(forKey: "requireCanopy") {
        didSet { UserDefaults.standard.set(requireCanopy, forKey: "requireCanopy") }
    }
    @Published private(set) var holding = false
    @Published private(set) var liveScreen = false
    @Published private(set) var lastTiming: LatencyReport?
    @Published private(set) var lastInterruption: TimeInterval?
    @Published var capture = false
    @Published var marks = false
    @Published var pending: Approval?
    @Published var activity: [Entry] = []
    @Published var drawer: Drawer = .none
    @Published var panelMode: PanelMode = .automatic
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
                if oldValue == .qwen { ModelProcess.qwen.shutdown() }
            }
        }
    }
    @Published var preferExactLabels = UserDefaults.standard.object(forKey: "preferExactLabels") as? Bool ?? true {
        didSet { UserDefaults.standard.set(preferExactLabels, forKey: "preferExactLabels") }
    }
    @Published var useDexter = false {
        didSet { if !useDexter { Dexter.shared.shutdown() } }
    }
    @Published var cloudOK = false {
        didSet {
            // A running agent has its own copy of the credentials.
            if oldValue && !cloudOK && busy { cancelWork() }
        }
    }
    // Keep credentials separate from saved model names. Forgetting a key
    // must not reload it from the environment when changing providers.
    @Published private var credentials: [Engine: String] = {
        guard !CommandLine.arguments.contains("--practice-test") else { return [:] }
        let env = ProcessInfo.processInfo.environment
        var keys = [Engine: String]()
        for engine in Engine.allCases {
            if let variable = engine.keyVariable { keys[engine] = env[variable] }
        }
        return keys
    }()
    @Published private var models: [Engine: String] = {
        var settings = [Engine: String]()
        for engine in Engine.allCases {
            if let choice = engine.modelSetting {
                settings[engine] = UserDefaults.standard.string(forKey: choice.key) ?? choice.initial
            }
        }
        return settings
    }()
    var apiKey: String {
        get { credentials[engine] ?? "" }
        set {
            guard engine.cloud, newValue != apiKey else { return }
            cloudOK = false
            credentials[engine] = newValue
        }
    }
    var modelName: String {
        get { models[engine] ?? "" }
        set {
            guard let choice = engine.modelSetting, newValue != modelName else { return }
            cloudOK = false
            models[engine] = newValue
            UserDefaults.standard.set(newValue, forKey: choice.key)
        }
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
    private var live: LivePreparation?
    private var activeScreen: DisplaySession?
    private var activeDraft: LocalDraft?
    private var timing: LatencyTrace?
    private var voiceEnd: TimeInterval?
    private var holdLimit: Task<Void, Never>?
    private var dispatching = false

    var active: Bool { busy || listening || startingVoice }
    var status: String {
        if listening && (capture || liveScreen) { return "Mic + screen" }
        if pending != nil && !listening { return capture ? "Review · screen" : "Review action" }
        if startingVoice { return "Starting mic" }
        if listening { return holding ? "Hold to talk" : "Listening" }
        if capture { return "Viewing display" }
        if busy { return phase.rawValue }
        if practice { return useDexter ? "Practice · Dexter" : "Practice" }
        let name =
            engine == .device
            ? (Planner.deviceAvailable ? "On device" : "Quick commands") : (engine == .qwen ? "Qwen" : engine.rawValue)
        if useDexter { return name + " + Dexter" }
        return name
    }

    init() {
        voice.onSpeechBegan = { [weak self] in
            guard let self, self.listening else { return }
            self.voiceEnd = nil
            if self.busy {
                self.cancelWork(interruptAt: self.voice.onsetTime)
                self.say("Paused for your next instruction.")
            }
        }
        voice.onSpeechEnded = { [weak self] in
            guard let self, self.listening else { return }
            self.voiceEnd = self.voice.lastVoiceActivity
            self.prepareFragment()
        }
        voice.onText = { [weak self] value in
            guard let self, self.listening else { return }
            if !value.isEmpty && self.busy {
                self.cancelWork(interruptAt: self.voice.onsetTime)
            }
            // Voice clears the transcript immediately before delivering its
            // final result. Keep a matching draft until we check that result.
            guard !value.isEmpty else {
                self.transcript = ""
                return
            }
            guard let request = self.spokenRequest(value) else { return }
            self.transcript = request
            self.prepareFragment()
        }
        voice.onPhrase = { [weak self] value, early in
            guard let self, self.listening, !early else { return }
            let end = self.voiceEnd
            self.voiceEnd = nil
            // Re-evaluate the whole utterance. Recognition can revise the
            // address or turn a command into reported speech.
            guard let request = self.spokenRequest(value) else { return }
            self.start(request, spoken: true, end: end)
        }
        voice.onStop = { [weak self] in self?.stop() }
        voice.onError = { [weak self] error in
            self?.stop(silent: true)
            self?.say(error, failure: true)
        }
        voice.onHoldFinished = { [weak self] in self?.mute() }
        voice.onReady = { [weak self] in
            guard let self else { return }
            self.startingVoice = false
            self.listening = true
            self.refresh()
            let withScreen = self.prepareWhileSpeaking && !self.practice && self.screenAccess
            let prep = LivePreparation(
                display: self.display(), practice: self.practice ? self.board : nil,
                screen: withScreen ? DisplaySession() : nil)
            self.live = prep
            self.liveScreen = withScreen
            prep.onUnavailable = { [weak self, weak prep] in
                guard let self, self.live === prep else { return }
                self.liveScreen = false
                self.say("Live preview paused. I’ll check the screen when you finish.")
            }
            prep.begin(warm: self.warmModels, engine: self.engine, dexter: self.useDexter)
        }
        refresh()
    }

    private func spokenRequest(_ value: String) -> String? {
        switch SpeechIntent.classify(
            value, locale: locale, holding: holding, requireCanopy: requireCanopy, hasHistory: !context.isEmpty)
        {
        case .request(let request): return request
        case .stop: stop()
        case .ignore:
            transcript = ""
            live?.discardTurn()
        }
        return nil
    }

    private func prepareFragment() {
        guard prepareWhileSpeaking, !transcript.isEmpty else { return }
        var local = options
        local.apiKey = ""
        // Restarting an interrupted MLX worker costs more than a prediction.
        // Prepare OCR as words arrive, and wait for an acoustic pause to start Qwen.
        live?.update(transcript, history: context, options: local, allowPlan: engine != .qwen || voiceEnd != nil)
    }

    var options: Options {
        Options(
            engine: engine, model: modelName.trimmed,
            apiKey: engine.cloud && cloudOK ? apiKey.trimmed : "", mode: mode, pace: pace, instructions: instructions,
            limit: limit, dexter: useDexter, preferExactLabels: preferExactLabels)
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
        beginVoice(hold: false)
    }
    func beginHold() {
        guard !listening, !startingVoice, !holding else { return }
        beginVoice(hold: true)
        holdLimit = Task { [weak self] in
            try? await sleepMS(60000)
            guard !Task.isCancelled, let self, self.holding else { return }
            self.stop()
        }
    }
    private func beginVoice(hold: Bool) {
        if busy { cancelWork(interruptAt: ProcessInfo.processInfo.systemUptime) }
        drawer = .none
        if !canResume { say("") }
        holding = hold
        startingVoice = true
        voice.locale = locale
        voice.start(holdToTalk: hold)
    }
    func endHold() {
        guard holding else { return }
        voice.finishHold()
    }
    func mute() {
        voice.stop()
        holdLimit?.cancel()
        holdLimit = nil
        holding = false
        listening = false
        startingVoice = false
        transcript = ""
        voiceEnd = nil
        if activeScreen?.active == true { capture = true }
        live?.end(borrowed: activeScreen, completing: busy)
        live = nil
        liveScreen = false
        if !busy { panelMode = .automatic }
    }
    func screenContextChanged() {
        guard liveScreen || activeScreen != nil else { return }
        stop(silent: true)
        say("Live session stopped because the app or display changed.")
    }
    func clear() {
        clearOverlay()
        marks = false
        board.highlight = nil
    }
    func resetConversation() {
        panelMode = .automatic
        stop(silent: true)
        clear()
        context = []
        activity = []
        lastTiming = nil
        lastInterruption = nil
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
        start("Please mark this note as a favorite using the Star button.", testModels: true)
    }
    func testDexter() {
        if !practice { switchTarget() }
        board.reset()
        mode = .review
        start("Click the Star button", testModels: true)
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

    private func releaseRun(interrupted: Bool) {
        if let timing { lastTiming = timing.finish(interrupted: interrupted) }
        timing = nil
        activeDraft?.discard()
        activeDraft = nil
        if let activeScreen, activeScreen !== live?.screen { activeScreen.close() }
        activeScreen = nil
        activeDesktop = nil
        capture = false
        dispatching = false
        performingStep = false
        busy = false
        if !active { panelMode = .automatic }
        task = nil
    }

    private func cancelWork(interruptAt: TimeInterval? = nil) {
        token = UUID()
        task?.cancel()
        activeDesktop?.close()
        let saved = permission
        pending = nil
        permission = nil
        saved?.resume(throwing: CancellationError())
        if let interruptAt, busy { lastInterruption = max(0, ProcessInfo.processInfo.systemUptime - interruptAt) }
        preview(nil, nil)
        releaseRun(interrupted: true)
        canResume = false
    }
    func stop(silent: Bool = false) {
        cancelWork(interruptAt: ProcessInfo.processInfo.systemUptime)
        mute()
        if !silent {
            say("Stopped. You’re in control.")
            log("stop.fill", "Stopped")
        }
    }
    func takeover() {
        guard busy, !practice, pending == nil else { return }
        let interrupted = dispatching
        cancelWork(interruptAt: ProcessInfo.processInfo.systemUptime)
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
        start(text)
    }
    func start(
        _ text: String, resuming: Bool = false, spoken: Bool = false, end: TimeInterval? = nil, testModels: Bool = false
    ) {
        let trace = LatencyTrace(practice: practice, voiceEnd: end)
        if !spoken && (listening || startingVoice) { stop(silent: true) }
        if ["stop", "cancel", "stop now"].contains(text.searchKey) {
            stop()
            return
        }
        if ["clear", "clear marks", "clear annotations", "clear drawings"].contains(text.searchKey) {
            cancelWork()
            live?.discardTurn()
            clear()
            say("Cleared annotations.")
            return
        }
        cancelWork()
        if engine.cloud && Command.parse(text) == nil
            && (!cloudOK || apiKey.trimmed.isEmpty || modelName.trimmed.isEmpty)
        {
            mute()
            tab = .engine
            drawer = .settings
            prompt = text
            say("Check your \(engine.rawValue) model and API key, then enable sharing for this session.", failure: true)
            return
        }
        if !resuming {
            completedSteps = 0
            goal = text
        }
        let offset = completedSteps
        let run = token
        timing = trace
        let draft = live?.takeDraft(for: text)
        activeDraft = draft
        let needsScreen = Command.parse(text)?.contains(where: { $0.needsLabels }) ?? true
        activeScreen = needsScreen ? live?.screen : nil
        let past = context
        var config = options
        // Model checks must exercise the selected models, even with shortcuts on.
        if testModels { config.preferExactLabels = false }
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
                }, prepare: prepare, streaming: { [weak self] in if self?.token == run { self?.capture = true } },
                session: activeScreen)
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
                guard let self, self.token == run else { return }
                self.dispatching = intent.action.input
                self.performingStep = true
            },
            recorded: { [weak self] entry in
                guard let self, self.token == run else { return }
                self.dispatching = false
                self.performingStep = false
                self.completedSteps += 1
                self.log("checkmark", entry)
                self.remember("Performed: " + entry)
            }, timing: trace, draft: draft)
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
            self.releaseRun(interrupted: false)
        }
    }
}
