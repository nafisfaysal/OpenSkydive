import XCTest

@testable import OpenSkydive

/// Exercise the Mac approval policy without accessing an actual desktop or model.
@MainActor
private final class RoutingProbe: Desktop, Planning, Targeting {
    let practice = false
    var scene = ModelTests.scene
    var proposal = Step(action: .click, target: 1)
    var decline = false
    var miss = false
    var predictedLabel: String?
    var predictBlank = false
    var plans = [Request]()
    var predictions = [String]()
    var reviews = [Intent]()
    var performed = [Intent]()

    func observe(labels: Bool, image: Bool) async throws -> Scene { scene }
    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws {
        if intent.action.input { XCTAssertEqual(reviews.last, intent) }
        performed.append(intent)
    }
    func close() {}

    func next(_ request: Request) async throws -> Step {
        plans.append(request)
        return request.completed.isEmpty ? proposal : .finish("Verified")
    }
    func predict(_ label: String, on scene: Scene) async throws -> Prediction {
        predictions.append(label)
        if predictBlank { return Prediction(x: 0.095, y: 0.05, passes: 1, ms: 1) }
        guard !miss, let target = scene.targets.first(where: { $0.label == (predictedLabel ?? label) }) else {
            throw DiveError("No visual match")
        }
        return Prediction(
            x: target.center.x / scene.bounds.width, y: target.center.y / scene.bounds.height, passes: 1, ms: 1)
    }

    func run(_ goal: String, mode: Mode = .assist, enabled: Bool = true, instructions: String = "") async throws {
        let agent = Agent(
            desktop: self, planner: self, targeting: self,
            review: { intent, _ in
                self.reviews.append(intent)
                if self.decline { throw CancellationError() }
            })
        let options = Options(
            engine: .qwen, mode: mode, pace: .fast, instructions: instructions, dexter: true, preferExactLabels: enabled
        )
        _ = try await agent.run(goal: goal, previous: [], options: options)
    }
}

final class AdaptiveAgentTests: XCTestCase {
    private let polite = "Could you click the New Note button?"

    @MainActor func testExactRequestsSkipBothModelsButStillRequireAssistApproval() async throws {
        for (goal, id) in [(polite, 2), ("Click Archive", 1)] {
            let probe = RoutingProbe()
            try await probe.run(goal)
            XCTAssertTrue(probe.plans.isEmpty)
            XCTAssertTrue(probe.predictions.isEmpty)
            XCTAssertEqual(probe.reviews.map(\.action), [.click])
            XCTAssertEqual(probe.performed, probe.reviews)
            XCTAssertEqual(probe.performed.first?.start?.id, id)
        }
    }

    @MainActor func testGuideOnlyMarksTheExactTarget() async throws {
        let probe = RoutingProbe()
        try await probe.run(polite, mode: .guide)
        XCTAssertTrue(probe.reviews.isEmpty)
        XCTAssertEqual(probe.performed.map(\.action), [.circle])
        XCTAssertEqual(probe.performed.first?.start?.id, 2)
    }

    @MainActor func testCancelledReviewStopsAnExactClick() async throws {
        let probe = RoutingProbe()
        probe.decline = true
        do {
            try await probe.run(polite)
            XCTFail("Cancelled click continued")
        } catch is CancellationError {}
        XCTAssertEqual(probe.reviews.map(\.start?.id), [2])
        XCTAssertTrue(probe.performed.isEmpty)
    }

    @MainActor func testRestrictedAppBlocksBeforeRouting() async throws {
        let probe = RoutingProbe()
        probe.scene.app = "Passwords"
        do {
            try await probe.run(polite)
            XCTFail("Restricted app was accepted")
        } catch let error as DiveError { XCTAssertTrue(error.message.contains("Passwords")) }
        XCTAssertTrue(probe.plans.isEmpty && probe.predictions.isEmpty)
        XCTAssertTrue(probe.reviews.isEmpty && probe.performed.isEmpty)
    }

    @MainActor func testMissingLabelPreservesOriginalPlannerRequest() async throws {
        let probe = RoutingProbe()
        probe.scene.targets.removeLast()
        probe.proposal = Step(action: .ask, text: "Which button?")
        try await probe.run(polite)
        XCTAssertEqual(probe.plans.map(\.goal), [polite])
        XCTAssertTrue(probe.reviews.isEmpty && probe.performed.isEmpty)
    }

    @MainActor func testNamedPlannerTargetSkipsOnlyDexterAndStillVerifies() async throws {
        let probe = RoutingProbe()
        try await probe.run("Please organize files using the Archive button.")
        XCTAssertEqual(probe.plans.map { $0.completed.count }, [0, 1])
        XCTAssertTrue(probe.predictions.isEmpty)
        XCTAssertEqual(probe.performed.map(\.start?.id), [1])
    }

    @MainActor func testPlannerIDAloneIsInsufficientToSkipDexter() async throws {
        let probe = RoutingProbe()
        try await probe.run("Organize my notes")
        XCTAssertEqual(probe.predictions, ["Archive"])
        XCTAssertEqual(probe.performed.map(\.start?.id), [0])
    }

    @MainActor func testDisabledShortcutPreservesBothModelCalls() async throws {
        let probe = RoutingProbe()
        probe.proposal.target = 2
        try await probe.run(polite, enabled: false)
        XCTAssertEqual(probe.plans.map(\.goal), [polite])
        XCTAssertEqual(probe.predictions, ["New Note"])
        XCTAssertEqual(probe.performed.map(\.start?.id), [0])
    }

    @MainActor func testAmbiguityStopsBeforePredictionOrApproval() async throws {
        let probe = RoutingProbe()
        probe.scene.targets.append(Target(id: 3, label: "New Note", bounds: probe.scene.targets[0].bounds))
        do {
            try await probe.run(polite)
            XCTFail("Should ask for a more specific label")
        } catch let error as DiveError { XCTAssertTrue(error.message.contains("ambiguous")) }
        XCTAssertTrue(probe.reviews.isEmpty && probe.performed.isEmpty)
        XCTAssertTrue(probe.predictions.isEmpty && probe.plans.isEmpty)
    }

    @MainActor func testCustomInstructionsStayWithPlanner() async throws {
        let probe = RoutingProbe()
        probe.proposal = Step(action: .ask, text: "Which notebook?")
        try await probe.run(polite, instructions: "Ask which notebook before opening a new note.")
        XCTAssertEqual(probe.plans.count, 1)
        XCTAssertTrue(probe.performed.isEmpty)
    }

    @MainActor func testDifferentFirstActionStillNeedsFollowUp() async throws {
        let probe = RoutingProbe()
        probe.proposal = Step(action: .click, target: 1)
        try await probe.run(polite, enabled: false)
        XCTAssertEqual(probe.plans.count, 2)
        XCTAssertEqual(probe.predictions, ["Archive"])
    }

    @MainActor func testVisualPredictionCannotSilentlySwitchLabels() async throws {
        let probe = RoutingProbe()
        probe.proposal.target = 2
        probe.predictedLabel = "Archive"
        do {
            try await probe.run(polite, enabled: false)
            XCTFail("Should reject a prediction outside New Note")
        } catch let error as DiveError { XCTAssertTrue(error.message.contains("missed")) }
        XCTAssertEqual(probe.predictions, ["New Note"])
        XCTAssertTrue(probe.reviews.isEmpty && probe.performed.isEmpty)
    }

    @MainActor func testUnlabeledPointUsesVerifiedTextForReview() async throws {
        let probe = RoutingProbe()
        probe.proposal.target = 2
        probe.predictBlank = true
        try await probe.run(polite, enabled: false)
        XCTAssertEqual(probe.predictions, ["New Note"])
        XCTAssertEqual(probe.reviews.map(\.start?.id), [2])
        XCTAssertEqual(probe.performed, probe.reviews)
        XCTAssertTrue(probe.reviews.first?.reason.contains("no label") == true)
    }

    @MainActor func testPracticeRechecksStateDuringExactClick() async throws {
        let board = PracticeBoard()
        let agent = Agent(desktop: board, review: { _, _ in XCTFail() }, willPerform: { _ in board.reset() })
        do {
            _ = try await agent.run(
                goal: "Can you click the Star button?", previous: [],
                options: Options(preferExactLabels: true))
            XCTFail("Stale target was accepted")
        } catch let error as DiveError { XCTAssertTrue(error.message.contains("changed")) }
        XCTAssertFalse(board.starred)
        XCTAssertEqual(board.revision, 1)
    }

    @MainActor func testDexterFailureDoesNotFallbackToPunctuationCollision() async throws {
        let probe = RoutingProbe()
        probe.scene.targets = [Target(id: 1, label: "A B", bounds: ModelTests.scene.targets[0].bounds)]
        probe.miss = true
        do {
            try await probe.run("Click A/B", enabled: false)
            XCTFail("Matched a different spelling")
        } catch let error as DiveError { XCTAssertEqual(error.message, "No visual match") }
        XCTAssertEqual(probe.predictions, ["A/B"])
        XCTAssertTrue(probe.reviews.isEmpty && probe.performed.isEmpty)
    }
}
