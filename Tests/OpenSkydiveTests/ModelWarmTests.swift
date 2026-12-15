import CryptoKit
import XCTest

@testable import OpenSkydive

final class ModelWarmTests: XCTestCase {
    func testOnlyDefaultSystemTemplatesAreApprovedForCaching() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let bridge = try String(contentsOf: root.appendingPathComponent("Resources/qwen_bridge.py"), encoding: .utf8)
        for mode in [Mode.guide, .review, .assist] {
            for instructions in ["", "Sample preference", "User preferences: "] {
                let request = Request(
                    goal: "Synthetic goal", history: ["Synthetic history"], scene: ModelTests.scene,
                    options: Options(engine: .qwen, mode: mode, instructions: instructions))
                let digest = SHA256.hash(data: Data(request.system.utf8)).map { String(format: "%02x", $0) }.joined()
                XCTAssertEqual(
                    bridge.contains(digest), instructions.isEmpty,
                    "Review the built-in system template before updating the Qwen cache allowlist.")
            }
        }
    }

    func testWarmCommandIsConstantAndRequiresStatusOnly() {
        XCTAssertEqual(ModelProcess.warmCommand, ["op": "warm"])
        for invalid in ["{}", "null", #"{"ready":false}"#, #"{"ready":1}"#, #"{"ready":true,"click":true}"#] {
            XCTAssertFalse(ModelProcess.isReady(Data(invalid.utf8)))
        }
        XCTAssertTrue(ModelProcess.isReady(Data("{\"ready\":true}\n".utf8)))
    }

    func testCancellingQueuedWarmupLeavesInferenceRunning() throws {
        var requests = ModelRequests()
        let prediction = requests.enqueue()
        try requests.beginExchange(prediction)
        let warm = requests.enqueue()
        XCTAssertFalse(requests.cancel(warm))
        XCTAssertEqual(requests.active, prediction)
        requests.endExchange(prediction)
        XCTAssertThrowsError(try requests.beginExchange(warm)) { XCTAssertTrue($0 is CancellationError) }
    }

    func testCancellingWarmupOnlyTerminatesItsOwnExchange() throws {
        var requests = ModelRequests()
        let warm = requests.enqueue()
        try requests.beginExchange(warm)
        let prediction = requests.enqueue()
        XCTAssertTrue(requests.cancel(warm))
        requests.endExchange(warm)
        try requests.beginExchange(prediction)
        XCTAssertFalse(requests.cancel(warm))
        XCTAssertEqual(requests.active, prediction)
        XCTAssertTrue(requests.pending(prediction))
    }

    func testLateCancellationAfterWarmupDoesNotKillNextRequest() throws {
        var requests = ModelRequests()
        let warm = requests.enqueue()
        try requests.beginExchange(warm)
        requests.endExchange(warm)
        let prediction = requests.enqueue()
        try requests.beginExchange(prediction)
        XCTAssertFalse(requests.cancel(warm))
        XCTAssertTrue(requests.pending(prediction))
        requests.finish(warm)
        XCTAssertFalse(requests.pending(warm))
    }

    func testShutdownCancelsQueuedWorkBeforeItCanRestartTheChild() throws {
        var requests = ModelRequests()
        let first = requests.enqueue()
        try requests.beginExchange(first)
        let queued = requests.enqueue()
        requests.cancelAll()
        requests.endExchange(first)
        XCTAssertFalse(requests.pending(first))
        XCTAssertThrowsError(try requests.beginExchange(queued))
        let replacement = requests.enqueue()
        try requests.beginExchange(replacement)
        XCTAssertFalse(requests.cancel(first))
        XCTAssertEqual(requests.active, replacement)
    }

    @MainActor func testWarmThenUseLocalModels() async throws {
        guard ProcessInfo.processInfo.environment["TEST_MLX"] == "1" else {
            throw XCTSkip("Set TEST_MLX=1 to run the local model warm-up.")
        }
        defer {
            ModelProcess.qwen.shutdown()
            ModelProcess.dexter.shutdown()
        }
        for worker in [ModelProcess.qwen, ModelProcess.dexter] {
            try await worker.warm()
            try await worker.warm()
        }
        let board = PracticeBoard()
        let agent = Agent(desktop: board, review: { _, _ in XCTFail() })
        _ = try await agent.run(
            goal: "Please mark this note as a favorite using the Star button.", previous: [],
            options: Options(engine: .qwen, pace: .fast, limit: 4, dexter: true))
        XCTAssertTrue(board.starred)
        XCTAssertEqual(board.revision, 1)
    }

    @MainActor func testLocalDraftCanOverlapSpeechWithoutActing() async throws {
        guard ProcessInfo.processInfo.environment["TEST_MLX"] == "1" else {
            throw XCTSkip("Set TEST_MLX=1 to run the local draft.")
        }
        let board = PracticeBoard()
        let live = LivePreparation(display: 0, practice: board, screen: nil)
        defer {
            live.end()
            ModelProcess.qwen.shutdown()
        }
        let goal = "Please mark this note as a favorite using the Star button."
        let options = Options(engine: .qwen, pace: .fast, limit: 4)
        live.begin(warm: true, engine: .qwen, dexter: false)
        live.update(goal, history: [], options: options)
        try await sleepMS(400)
        XCTAssertFalse(board.starred)
        let draft = try XCTUnwrap(live.takeDraft(for: goal))
        let trace = LatencyTrace(practice: true)
        let agent = Agent(desktop: board, review: { _, _ in XCTFail() }, timing: trace, draft: draft)
        _ = try await agent.run(goal: goal, previous: [], options: options)
        XCTAssertTrue(trace.finish().reusedPlan)
        XCTAssertTrue(board.starred)
        XCTAssertEqual(board.revision, 1)
    }
}
