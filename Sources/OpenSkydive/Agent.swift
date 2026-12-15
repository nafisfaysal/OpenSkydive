import Foundation

@MainActor
protocol Desktop: AnyObject {
    var practice: Bool { get }
    func observe(labels: Bool, image: Bool) async throws -> Scene
    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws
    func close()
}

/// All providers pass through this loop. Each iteration resolves one proposal
/// against one observation and checks for cancellation before dispatch.
@MainActor
struct Agent {
    let desktop: Desktop
    var planner: Planning = Planner()
    var targeting: Targeting = Dexter.shared
    var progress: (String) -> Void = { _ in }
    var review: (Intent, Scene) async throws -> Void
    var willPerform: (Intent) -> Void = { _ in }
    var recorded: (String) -> Void = { _ in }

    var timing: LatencyTrace? = nil
    var draft: LocalDraft? = nil

    func run(goal: String, previous: [String], options: Options, skip: Int = 0) async throws -> String {
        defer {
            draft?.discard()
            desktop.close()
        }
        guard !goal.trimmed.isEmpty, goal.count <= 1400 else {
            throw DiveError("Enter a request of up to 1,400 characters.")
        }
        let direct = Command.parse(goal).map { Array($0.dropFirst(skip)) }
        if direct?.isEmpty == true { return "All requested steps have already run." }
        let limit = min(24, max(1, options.limit))
        if let direct, direct.count > limit { throw DiveError("This request exceeds your \(limit)-step limit.") }
        let polite =
            direct == nil && skip == 0 && options.instructions.trimmed.isEmpty
            ? ExactLabel.polite(goal) : nil
        var actions = [String]()
        var last: Intent?
        var repetitions = 0
        for index in 0..<limit {
            try Task.checkCancellation()
            let next = direct?[index]
            progress(next == nil ? "Reading the screen" : "Step \(index + 1) of \(direct?.count ?? 1)")
            timing?.enter(.observe)
            let scene = try await desktop.observe(
                labels: next?.needsLabels ?? true,
                image: (next == nil && options.engine.vision) || (options.dexter && (next?.needsLabels ?? true)))
            try Task.checkCancellation()
            try Safety.check(scene)
            timing?.enter(.plan)
            let single = index == 0 ? polite : nil
            let candidate = next ?? single
            let exact =
                try options.preferExactLabels
                ? candidate.flatMap { try ExactLabel.resolve($0, on: scene) } : nil
            var step: Step
            if let exact {
                step = exact
            } else if let next {
                step = options.dexter && next.needsLabels ? next.step : try next.resolve(scene)
            } else {
                progress("Planning step \(index + 1) · \(options.engine.rawValue)")
                let request = Request(
                    goal: goal, history: previous + actions, scene: scene, options: options, completed: actions)
                if index == 0, let prepared = try await draft?.consume(request, on: desktop) {
                    step = prepared
                    timing?.reused()
                } else {
                    try Task.checkCancellation()
                    step = try await planner.next(request)
                }
            }
            try Task.checkCancellation()
            if step.action.terminal {
                guard !step.text.trimmed.isEmpty else { throw DiveError("The planner returned an empty answer.") }
                return String(step.text.trimmed.prefix(1600))
            }
            // A single, explicit click is complete once dispatched. Even when
            // the planner and Dexter are forced, asking for a second proposal
            // can toggle the control back or incorrectly report a loop.
            var requestedTarget: Target?
            if let single, single.step.action == step.action, step.target > 0 {
                let expected = exact ?? (try? ExactLabel.resolve(single, on: scene))
                if expected?.target == step.target {
                    requestedTarget = scene.targets.first { $0.id == step.target }
                }
            }
            let checkPlan = options.preferExactLabels && options.dexter && next == nil && exact == nil
            let confirmed = try checkPlan && ExactLabel.confirms(step, goal: goal, on: scene)
            if exact != nil || confirmed {
                timing?.matchedLabel()
                if step.reason.isEmpty && !step.action.marker { step.reason = "Exact visible label" }
            } else if options.dexter && step.action.targeted {
                timing?.enter(.target)
                do { step = try await locate(step, direct: next, on: scene, using: targeting) } catch let failure
                    as DiveError
                {
                    try Task.checkCancellation()
                    // A single, exact OCR match is the only allowed fallback.
                    guard let next, let name = next.name, next.destination == nil,
                        let match = try? ExactLabel.match(name, on: scene)
                    else { throw failure }
                    step = next.step
                    step.target = match.id
                    timing?.matchedLabel()
                    step.reason = "Dexter did not resolve this target. Using the exact visible label."
                    progress("Using the exact label for “\(name)”")
                }
            }
            var intent = try step.resolved(on: scene)
            // Vision bounds cover text, not the entire button. A visual
            // prediction on an unlabeled icon can use the unique requested
            // text instead. A point on a different label is a conflict.
            if let requestedTarget, let point = intent.start, point.id == 0,
                !requestedTarget.contains(point.center) || point.label != requestedTarget.label
            {
                guard !scene.targets.contains(where: { $0.contains(point.center) }) else {
                    throw DiveError("The predicted point missed the requested label. Check the target and try again.")
                }
                step.target = requestedTarget.id
                step.x = -1
                step.y = -1
                step.reason = "The predicted point had no label. Using the exact visible label."
                intent = try step.resolved(on: scene)
                timing?.matchedLabel()
            }
            if options.mode == .guide { intent = Safety.guide(intent) }
            if direct == nil, let last, intent.repeats(last) {
                repetitions += 1
                if repetitions >= (intent.action == .scroll || intent.action == .wait ? 3 : 1) {
                    throw DiveError("The planner repeated a step. I stopped to avoid a loop.")
                }
            } else {
                repetitions = 0
            }
            last = intent
            if intent.action != .wait { timing?.proposed() }
            if !desktop.practice && Safety.needsReview(intent, mode: options.mode, direct: direct != nil) {
                timing?.enter(.review)
                try await review(intent, scene)
            }
            try Task.checkCancellation()
            timing?.enter(.perform)
            progress(intent.summary)
            willPerform(intent)
            if intent.action == .wait {
                try await sleepMS(900)
            } else {
                timing?.dispatched()
                try await desktop.perform(intent, on: scene, pace: options.pace)
                timing?.performed()
            }
            try Task.checkCancellation()
            let entry = String(intent.summary.prefix(240))
            actions.append("Performed: " + entry)
            recorded(entry)
            if let direct {
                if index + 1 == direct.count {
                    if intent.action.marker { return intent.text.isEmpty ? entry : intent.text }
                    return direct.count == 1 ? "Finished · \(entry)" : "Finished \(direct.count) steps · \(entry)"
                }
            } else if intent.action.marker {
                return !intent.text.isEmpty ? intent.text : (!intent.reason.isEmpty ? intent.reason : entry)
            } else if requestedTarget != nil {
                return "Finished · \(entry)"
            }
            timing?.enter(.settle)
            try await sleepMS(options.pace.settle)
        }
        return "Stopped at your \(limit)-step limit. Check the result before continuing."
    }
}
