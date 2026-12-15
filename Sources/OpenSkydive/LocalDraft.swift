import Foundation

/// A draft has no route to review, input, overlays or conversation history.
/// Only a committed first step can consume it after another observation.
@MainActor
final class LocalDraft {
    private let request: Request
    private let source: Desktop
    private let job: Task<Step, Error>
    private var discarded = false

    static func eligible(_ text: String, _ engine: Engine) -> Bool {
        (engine == .qwen || engine == .device) && (4...1400).contains(text.count)
            && !SpeechBoundary.stops(text) && Command.parse(text) == nil
    }

    init?(_ request: Request, source: Desktop, planner: Planning = Planner()) {
        guard Self.eligible(request.goal, request.options.engine), request.completed.isEmpty,
            request.options.apiKey.isEmpty, request.scene.jpeg == nil, request.scene.previous == nil
        else { return nil }
        do {
            try Safety.check(request.scene)
            if request.options.preferExactLabels, request.options.instructions.trimmed.isEmpty,
                let command = ExactLabel.polite(request.goal),
                try ExactLabel.resolve(command, on: request.scene) != nil
            {
                return nil
            }
        } catch { return nil }
        self.request = request
        self.source = source
        job = Task {
            try Task.checkCancellation()
            return try await planner.next(request)
        }
    }

    func discard() {
        guard !discarded else { return }
        discarded = true
        job.cancel()
        if !source.practice { source.close() }
    }

    private func matches(_ final: Request, on desktop: Desktop) -> Bool {
        let a = request.scene
        let b = final.scene
        guard !discarded, request.goal == final.goal, request.history == final.history, final.completed.isEmpty,
            request.options.engine == final.options.engine, request.options.mode == final.options.mode,
            request.options.instructions == final.options.instructions, request.options.dexter == final.options.dexter,
            request.options.preferExactLabels == final.options.preferExactLabels,
            a.app == b.app, a.bundle == b.bundle, a.pid == b.pid, a.bounds == b.bounds, a.targets == b.targets
        else { return false }
        if source.practice { return source === desktop && a.serial == b.serial }
        guard let before = source as? MacDesktop, let after = desktop as? MacDesktop else { return false }
        return before.matches(after)
    }

    func consume(_ final: Request, on desktop: Desktop) async throws -> Step? {
        defer { discard() }
        guard matches(final, on: desktop) else { return nil }
        let result = await withTaskCancellationHandler {
            await job.result
        } onCancel: { [job] in
            job.cancel()
        }
        try Task.checkCancellation()
        guard matches(final, on: desktop) else {
            throw DiveError("The screen changed during planning. Please repeat your request.")
        }
        return try? result.get()
    }
}
