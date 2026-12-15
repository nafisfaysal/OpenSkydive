import XCTest

@testable import OpenSkydive

final class ModelTests: XCTestCase {
    static let scene = Scene(
        app: "Notes", bundle: "com.example.Notes", pid: 1, bounds: CGRect(x: 0, y: 0, width: 900, height: 600),
        targets: [
            Target(id: 1, label: "Archive", bounds: CGRect(x: 10, y: 15, width: 55, height: 22)),
            Target(id: 2, label: "New Note", bounds: CGRect(x: 90, y: 15, width: 70, height: 22)),
        ],
        jpeg: Data([1, 2, 3]))
    @MainActor func testQwenAndDexter() async throws {
        guard ProcessInfo.processInfo.environment["TEST_MLX"] == "1" else {
            throw XCTSkip("Set TEST_MLX=1 to run the optional MLX models.")
        }
        XCTAssertTrue(ModelProcess.qwen.installed)
        XCTAssertTrue(Dexter.installed)
        defer {
            ModelProcess.qwen.shutdown()
            Dexter.shared.shutdown()
        }
        var events = [String]()
        let board = PracticeBoard()
        let agent = Agent(
            desktop: board,
            progress: { value in
                print("Local models:", value)
                events.append(value)
            }, review: { _, _ in XCTFail() })
        let goal = "Please mark this note as a favorite using the Star button."
        XCTAssertNil(Command.parse(goal))
        let result = try await agent.run(
            goal: goal, previous: [], options: Options(engine: .qwen, pace: .fast, limit: 4, dexter: true))
        print("Local result:", result)
        XCTAssertTrue(board.starred)
        XCTAssertEqual(board.revision, 1)
        XCTAssertEqual(events.filter { $0.hasPrefix("Click “Star”") }.count, 1)
        XCTAssertTrue(events.contains { $0.contains("Dexter · Locating") })
        XCTAssertFalse(events.contains { $0.contains("Using the exact label") })
    }

    func testNativePlanner() async throws {
        guard ProcessInfo.processInfo.environment["TEST_NATIVE"] == "1", Planner.deviceAvailable else {
            throw XCTSkip("Set TEST_NATIVE=1 on a Mac with Apple Intelligence to run inference.")
        }
        let request = Request(
            goal: "Circle the New Note button.", history: [], scene: Self.scene, options: Options(mode: .guide))
        let step = try await Planner().next(request)
        print("On-device inference:", step)
        XCTAssertTrue([.circle, .point, .box].contains(step.action))
        XCTAssertEqual(step.target, 2)
    }
}
