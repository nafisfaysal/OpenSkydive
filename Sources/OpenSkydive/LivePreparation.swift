import AppKit

/// Lifetime is one explicitly started microphone session. A committed task
/// may borrow its display until the task ends. No provider sees partial audio.
@MainActor
final class LivePreparation {
    private(set) var screen: DisplaySession?
    private let displayID: CGDirectDisplayID
    private let practice: PracticeBoard?
    private let planner: Planning
    private var warming: [Task<Void, Never>] = []
    private var refresh: Task<Void, Never>?
    private var startup: Task<Void, Never>?
    private var reading: Task<Void, Never>?
    private var draft: LocalDraft?
    private var fragment = ""
    private var planningAllowed = false
    var onUnavailable: () -> Void = {}

    init(display: CGDirectDisplayID, practice: PracticeBoard?, screen: DisplaySession?, planner: Planning = Planner()) {
        displayID = display
        self.practice = practice
        self.screen = practice == nil ? screen : nil
        self.planner = planner
    }

    func begin(warm: Bool, engine: Engine, dexter: Bool) {
        if warm {
            var workers = [ModelProcess]()
            if engine == .qwen && ModelProcess.qwen.installed { workers.append(.qwen) }
            if dexter && Dexter.installed { workers.append(.dexter) }
            if !workers.isEmpty {
                warmWorkers(workers)
                // Keep selected workers inside the three-minute idle deadline.
                // A ready worker only returns a status on subsequent probes.
                refresh = Task { [weak self, workers] in
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(120)) } catch { return }
                        guard let self, !Task.isCancelled else { return }
                        self.warmWorkers(workers)
                    }
                }
            }
        }
        guard let screen else { return }
        startup = Task { [weak self, displayID] in
            do { try await screen.prefetch(display: displayID) } catch {
                guard !Task.isCancelled else { return }
                self?.unavailable()
            }
        }
    }

    private func warmWorkers(_ workers: [ModelProcess]) {
        warming = workers.map { worker in Task { try? await worker.warm() } }
    }

    private func unavailable() {
        discardTurn()
        screen?.close()
        screen = nil
        onUnavailable()
    }

    func update(_ text: String, history: [String], options: Options, allowPlan: Bool = true) {
        // Voice clears the transcript immediately before delivering its final.
        guard !text.isEmpty, text != fragment || planningAllowed != allowPlan, screen != nil || practice != nil else {
            return
        }
        discardTurn()
        fragment = text
        planningAllowed = allowPlan
        reading = Task { [weak self] in
            do {
                try await sleepMS(220)
                guard let self, !Task.isCancelled else { return }
                let shouldPlan = allowPlan && LocalDraft.eligible(text, options.engine)
                let source: Desktop
                if let practice = self.practice {
                    guard shouldPlan else { return }
                    source = practice
                } else if let screen = self.screen {
                    if !shouldPlan {
                        try await screen.prefetch(display: self.displayID)
                        return
                    }
                    source = MacDesktop(
                        display: self.displayID, mark: { _, _ in },
                        prepare: { _, _ in throw CancellationError() }, streaming: {}, session: screen)
                } else {
                    return
                }
                let scene = try await source.observe(labels: true, image: false)
                try Task.checkCancellation()
                let request = Request(goal: text, history: history, scene: scene, options: options)
                self.draft = LocalDraft(request, source: source, planner: self.planner)
            } catch {
                if !Task.isCancelled { self?.unavailable() }
            }
        }
    }

    func takeDraft(for goal: String) -> LocalDraft? {
        startup?.cancel()
        startup = nil
        defer { discardTurn() }
        guard goal == fragment else { return nil }
        let candidate = draft
        draft = nil
        return candidate
    }

    func discardTurn() {
        reading?.cancel()
        reading = nil
        draft?.discard()
        draft = nil
        fragment = ""
    }

    func end(borrowed: DisplaySession? = nil, completing: Bool = false) {
        discardTurn()
        startup?.cancel()
        startup = nil
        refresh?.cancel()
        refresh = nil
        if !completing {
            for task in warming { task.cancel() }
        }
        warming = []
        if screen !== borrowed { screen?.close() }
        screen = nil
    }
}
