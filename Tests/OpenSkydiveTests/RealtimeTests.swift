import XCTest

@testable import OpenSkydive

private struct DraftPlanner: Planning {
    var delay = 0
    var step: Step = Step(action: .circle, target: 2)
    func next(_ request: Request) async throws -> Step {
        if delay > 0 { try? await sleepMS(delay) }
        return step
    }
}

@MainActor
private final class ReviewDesktop: Desktop {
    let practice = false
    var inputs = 0
    func observe(labels: Bool, image: Bool) async throws -> Scene { ModelTests.scene }
    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws { inputs += 1 }
    func close() {}
}

final class RealtimeTests: XCTestCase {
    private let goal = "Where is the star on this note?"

    @MainActor func testLatencySeparatesApprovalTimeAndRecordsNoContent() async throws {
        var clock: TimeInterval = 10
        let board = ReviewDesktop()
        let timing = LatencyTrace(practice: false, voiceEnd: 9.6, now: { clock })
        let agent = Agent(
            desktop: board, progress: { _ in clock += 0.02 },
            review: { _, _ in clock += 1 }, recorded: { _ in clock += 0.03 }, timing: timing)
        _ = try await agent.run(goal: "Click Archive", previous: [], options: Options())
        let result = timing.finish()
        XCTAssertEqual(board.inputs, 1)
        XCTAssertEqual(try XCTUnwrap(result.endpoint), 0.4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(result.proposal), 0.02, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(result.dispatch), 1.04, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(result.voiceToDispatch), 1.44, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(result.performed), 1.04, accuracy: 0.001)
        XCTAssertEqual(result.total, 1.07, accuracy: 0.001)
        XCTAssertEqual(result.reviewTime, 1, accuracy: 0.001)
        XCTAssertFalse(result.lines.joined().contains("Archive"))
    }

    @MainActor func testReviewCancellationIsNotLoggedAsDispatch() async throws {
        let board = ReviewDesktop()
        let trace = LatencyTrace(practice: false)
        let agent = Agent(desktop: board, review: { _, _ in throw CancellationError() }, timing: trace)
        do {
            _ = try await agent.run(goal: "Click Archive", previous: [], options: Options())
            XCTFail("Cancelled review proceeded")
        } catch is CancellationError {}
        let report = trace.finish(interrupted: true)
        XCTAssertTrue(report.interrupted)
        XCTAssertNotNil(report.proposal)
        XCTAssertNil(report.dispatch)
        XCTAssertNil(report.voiceToDispatch)
        XCTAssertEqual(board.inputs, 0)
    }

    @MainActor func testOnlyMatchingLocalFirstStepIsConsumed() async throws {
        let board = PracticeBoard()
        let prep = LivePreparation(display: 0, practice: board, screen: nil, planner: DraftPlanner())
        let options = Options(engine: .qwen, mode: .guide)
        prep.update(goal, history: [], options: options)
        try await sleepMS(350)
        XCTAssertNil(board.highlight)
        XCTAssertEqual(board.revision, 0)
        let draft = try XCTUnwrap(prep.takeDraft(for: goal))
        let trace = LatencyTrace(practice: true)
        let agent = Agent(
            desktop: board, planner: DraftPlanner(step: .finish("Unexpected fallback")),
            review: { _, _ in XCTFail() }, timing: trace, draft: draft)
        _ = try await agent.run(goal: goal, previous: [], options: options)
        XCTAssertTrue(trace.finish().reusedPlan)
        XCTAssertEqual(board.highlight?.start?.label, "Star")
        XCTAssertFalse(board.starred)
        XCTAssertNil(prep.takeDraft(for: goal))
        prep.end()
    }

    @MainActor func testRevisionContextOrDisplayChangeDiscardsTheDraft() async throws {
        let board = PracticeBoard()
        let scene = try await board.observe(labels: true, image: false)
        let request = Request(goal: goal, history: [], scene: scene, options: Options())
        board.click(3)
        let other = try await board.observe(labels: true, image: false)
        for actual in [
            Request(goal: goal + " please", history: [], scene: scene, options: Options()),
            Request(goal: goal, history: ["new"], scene: scene, options: Options()),
            Request(goal: goal, history: [], scene: scene, options: Options(mode: .guide)),
            Request(goal: goal, history: [], scene: scene, options: Options(engine: .openAI)),
            Request(goal: goal, history: [], scene: scene, options: Options(instructions: "Changed")),
            Request(goal: goal, history: [], scene: scene, options: Options(), completed: ["one step"]),
            Request(goal: goal, history: [], scene: other, options: Options()),
        ] {
            let draft = try XCTUnwrap(LocalDraft(request, source: board, planner: DraftPlanner()))
            let result = try await draft.consume(actual, on: board)
            XCTAssertNil(result)
        }
        XCTAssertFalse(board.starred)
    }

    @MainActor func testNoNetworkOrDirectCommandDraftAndNoLateResultOnCancel() async throws {
        let board = PracticeBoard()
        let scene = try await board.observe(labels: true, image: false)
        for engine in Engine.allCases where engine.vision {
            let external = Request(goal: goal, history: [], scene: scene, options: Options(engine: engine))
            XCTAssertNil(LocalDraft(external, source: board, planner: DraftPlanner()))
        }
        XCTAssertFalse(LocalDraft.eligible("Click Star", .qwen))
        let request = Request(goal: goal, history: [], scene: scene, options: Options())
        let planner = DraftPlanner(delay: 300, step: Step(action: .click, target: 2))
        let draft = try XCTUnwrap(LocalDraft(request, source: board, planner: planner))
        let agent = Agent(desktop: board, planner: planner, review: { _, _ in XCTFail() }, draft: draft)
        let task = Task { try await agent.run(goal: goal, previous: [], options: Options()) }
        try await sleepMS(30)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("The cancelled turn should have failed")
        } catch is CancellationError {}
        XCTAssertFalse(board.starred)
    }

    @MainActor func testSessionDropsPartialsAndRevokesOutstandingRunOnSpeech() async throws {
        let session = Session()
        session.switchTarget()
        session.warmModels = false
        XCTAssertFalse(session.prepareWhileSpeaking)
        session.prepareWhileSpeaking = true
        session.voice.onReady()
        XCTAssertFalse(session.liveScreen)
        session.voice.onText("Click Star")
        session.voice.onPhrase("Click Star", true)
        XCTAssertTrue(session.activity.isEmpty)
        XCTAssertFalse(session.busy)
        session.voice.onPhrase("Wait then click Star", false)
        try await sleepMS(40)
        XCTAssertTrue(session.busy)
        session.voice.onSpeechBegan()
        XCTAssertFalse(session.busy)
        XCTAssertTrue(try XCTUnwrap(session.lastTiming).interrupted)
        XCTAssertNil(session.lastTiming?.dispatch)
        session.voice.onText("Click Color")
        session.voice.onText("")
        session.voice.onPhrase("Click Color", false)
        session.voice.onHoldFinished()
        XCTAssertFalse(session.listening)
        for _ in 0..<120 where session.busy { try await sleepMS(10) }
        XCTAssertTrue(session.board.blue)
        XCTAssertFalse(session.board.starred)
        XCTAssertEqual(session.board.revision, 2)
        XCTAssertNotNil(session.lastTiming?.performed)
        XCTAssertNil(session.lastTiming?.endpoint)
        session.resetConversation()
        XCTAssertNil(session.lastTiming)
        XCTAssertNil(session.lastInterruption)
        session.voice.onPhrase("Click Star", false)
        XCTAssertFalse(session.busy)
    }
}
