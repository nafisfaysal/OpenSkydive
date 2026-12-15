import XCTest

@testable import OpenSkydive

@MainActor
private final class FakeDesktop: Desktop {
    let practice = false
    var observations = [(Bool, Bool)]()
    var intents = [Intent]()
    var scene = ModelTests.scene
    var closed = false
    func observe(labels: Bool, image: Bool) async throws -> Scene {
        observations.append((labels, image))
        return scene
    }
    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws { intents.append(intent) }
    func close() { closed = true }
}

private struct RecordedPlanner: Planning {
    var steps: [Step]
    func next(_ request: Request) async throws -> Step {
        guard request.history.count < steps.count else { throw DiveError("Planner out of steps") }
        return steps[request.history.count]
    }
}
private struct NonCooperativePlanner: Planning {
    func next(_ request: Request) async throws -> Step {
        try? await sleepMS(250)
        return Step(action: .click, target: 1)
    }
}
private struct Miss: Targeting {
    func predict(_ label: String, on scene: Scene) async throws -> Prediction { throw DiveError("Missing") }
}

final class AgentTests: XCTestCase {
    @MainActor func testPracticeFlow() async throws {
        let board = PracticeBoard()
        let agent = Agent(desktop: board, review: { _, _ in XCTFail("Practice must stay isolated") })
        let run = try await agent.run(goal: PracticeBoard.example, previous: [], options: Options(pace: .fast))
        XCTAssertEqual(board.title, "Sunday ideas")
        XCTAssertTrue(board.starred)
        XCTAssertTrue(run.contains("3 steps"))
    }
    @MainActor func testReviewAndReobserve() async throws {
        let desktop = FakeDesktop()
        var checked = [Action]()
        let agent = Agent(desktop: desktop, review: { action, _ in checked.append(action.action) })
        _ = try await agent.run(goal: "Click New Note then type Hello", previous: [], options: Options(pace: .fast))
        XCTAssertEqual(checked, [.click, .type])
        XCTAssertEqual(desktop.intents.map(\.action), checked)
        XCTAssertEqual(desktop.observations.map(\.0), [true, false])
        XCTAssertFalse(desktop.observations.contains { $0.1 })
        XCTAssertTrue(desktop.closed)
    }
    @MainActor func testGuideCannotMutate() async throws {
        let desktop = FakeDesktop()
        let agent = Agent(
            desktop: desktop, planner: RecordedPlanner(steps: [Step(action: .click, target: 1)]),
            review: { _, _ in XCTFail() })
        _ = try await agent.run(goal: "Take care of these notes", previous: [], options: Options(mode: .guide))
        XCTAssertEqual(desktop.intents.map(\.action), [.circle])
        XCTAssertEqual(desktop.intents.first?.start?.label, "Archive")
    }
    @MainActor func testModelStepsAndFreshContext() async throws {
        let desktop = FakeDesktop()
        let agent = Agent(
            desktop: desktop,
            planner: RecordedPlanner(steps: [
                Step(action: .click, target: 2), Step(action: .type, text: "Hello"), .finish("OK"),
            ]),
            review: { _, _ in })
        let result = try await agent.run(
            goal: "Write a greeting in a new note.", previous: [], options: Options(pace: .fast))
        XCTAssertEqual(result, "OK")
        XCTAssertEqual(desktop.observations.count, 3)
        XCTAssertEqual(desktop.intents.map(\.action), [.click, .type])
    }
    @MainActor func testRejectReview() async {
        let desktop = FakeDesktop()
        let agent = Agent(desktop: desktop, review: { _, _ in throw CancellationError() })
        do {
            _ = try await agent.run(goal: "click Archive", previous: [], options: Options())
            XCTFail()
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(desktop.intents.isEmpty)
        XCTAssertTrue(desktop.closed)
    }
    @MainActor func testLatePlannerAfterCancellation() async throws {
        let desktop = FakeDesktop()
        let agent = Agent(desktop: desktop, planner: NonCooperativePlanner(), review: { _, _ in XCTFail() })
        let task = Task { try await agent.run(goal: "Organize notes", previous: [], options: Options()) }
        try await sleepMS(30)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail()
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(desktop.intents.isEmpty)
    }
    @MainActor func testStepLimitAndLoopGuard() async throws {
        let desktop = FakeDesktop()
        let repeated = Step(action: .click, target: 1)
        let agent = Agent(desktop: desktop, planner: RecordedPlanner(steps: [repeated, repeated]), review: { _, _ in })
        do {
            _ = try await agent.run(goal: "Organize", previous: [], options: Options(pace: .fast))
            XCTFail()
        } catch { XCTAssertTrue(error.localizedDescription.contains("repeated")) }
        XCTAssertEqual(desktop.intents.count, 1)
        do {
            _ = try await agent.run(goal: "Click Archive then click New Note", previous: [], options: Options(limit: 1))
            XCTFail()
        } catch { XCTAssertTrue(error.localizedDescription.contains("limit")) }
        XCTAssertEqual(desktop.intents.count, 1)
    }
    @MainActor func testResumeDoesNotReplay() async throws {
        let desktop = FakeDesktop()
        let agent = Agent(desktop: desktop, review: { _, _ in })
        _ = try await agent.run(goal: "Click Archive then click New Note", previous: [], options: Options(), skip: 1)
        XCTAssertEqual(desktop.intents.map(\.start?.label), ["New Note"])
    }
    @MainActor func testDexterFallbackOnlyOnExactMatch() async throws {
        let desktop = FakeDesktop()
        let agent = Agent(desktop: desktop, targeting: Miss(), review: { _, _ in })
        _ = try await agent.run(goal: "Click New Note", previous: [], options: Options(dexter: true))
        XCTAssertEqual(desktop.intents.first?.start?.id, 2)
        do {
            _ = try await agent.run(goal: "Click New", previous: [], options: Options(dexter: true))
            XCTFail()
        } catch { XCTAssertTrue(error is DiveError) }
        XCTAssertEqual(desktop.intents.count, 1)
    }
    @MainActor func testPreviousTurnCannotApproveNewTask() async throws {
        let s = Session()
        s.switchTarget()
        s.start("wait then click Star")
        try await sleepMS(60)
        s.start("Click Color")
        try await sleepMS(990)
        XCTAssertFalse(s.board.starred)
        XCTAssertTrue(s.board.blue)
        XCTAssertFalse(s.busy)
    }
}
