import AppKit
import XCTest

@testable import OpenSkydive

private func ms() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }

/// Single sequential consumer. Each iteration gets new instrumentation.
private final class Span: @unchecked Sendable {
    private let lock = NSLock()
    private var data = [String: Double]()
    func add(_ name: String, _ value: Double) {
        lock.withLock { data[name, default: 0] += value }
    }
    func emit(_ path: String, _ i: Int, _ ok: Bool) throws {
        var row: [String: Any] = lock.withLock { data.mapValues { ($0 * 1000).rounded() / 1000 } }
        row["path"] = path
        row["i"] = i
        row["ok"] = ok
        let json = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        try FileHandle.standardOutput.write(contentsOf: Data("SAMPLE ".utf8) + json + Data([10]))
    }
}
private struct TimedPlanner: Planning {
    let span: Span
    func next(_ request: Request) async throws -> Step {
        let start = ms()
        defer { span.add(request.completed.isEmpty ? "plan" : "verify", ms() - start) }
        return try await Planner().next(request)
    }
}
private struct TimedTarget: Targeting {
    let span: Span
    func predict(_ label: String, on scene: Scene) async throws -> Prediction {
        let start = ms()
        defer { span.add("target", ms() - start) }
        let p = try await Dexter.shared.predict(label, on: scene)
        span.add("passes", Double(p.passes))
        return p
    }
}
@MainActor private final class TimedNote: Desktop {
    let practice = true
    let board = PracticeBoard()
    let span = Span()
    var start = 0.0
    var useVision = false
    var first = true
    func observe(labels: Bool, image: Bool) async throws -> Scene {
        let t = ms()
        defer { span.add("observe", ms() - t) }
        var scene = try await board.observe(labels: labels, image: image || useVision)
        if useVision {
            let frame = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(scene.jpeg))?.cgImage)
            let visionStart = ms()
            scene.targets = try Pixels.read(frame, in: scene.bounds)
            span.add("ocr", ms() - visionStart)
        }
        return scene
    }
    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws {
        let t = ms()
        if first { span.add("dispatch", t - start) }
        try await board.perform(intent, on: scene, pace: pace)
        if first { span.add("change", ms() - start) }
        first = false
        span.add("perform", ms() - t)
    }
    func close() { board.close() }
}

final class LatencyStudy: XCTestCase {
    @MainActor private func trial(_ name: String, _ i: Int) async throws {
        let note = TimedNote()
        let models = name.hasPrefix("qwen")
        let dexter = name.hasSuffix("-dexter")
        note.useVision = name.hasPrefix("ocr")
        let agent = Agent(
            desktop: note, planner: TimedPlanner(span: note.span),
            targeting: TimedTarget(span: note.span), review: { _, _ in XCTFail("Practice only") })
        let goal = models ? "Please mark this note as a favorite using the Star button." : "Click Star"
        let options = Options(engine: .qwen, pace: .fast, limit: 4, dexter: dexter)
        note.start = ms()
        let answer = try? await agent.run(goal: goal, previous: [], options: options)
        note.span.add("total", ms() - note.start)
        let ok = answer != nil && note.board.starred && note.board.revision == 1
        try note.span.emit(name, i, ok)
        XCTAssertTrue(ok, "Expected exactly one successful state change in \(name) trial \(i)")
    }
    @MainActor func testLatency() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["STUDY"] == "1" else { throw XCTSkip("Set STUDY=1 for timing") }
        let count = max(1, min(200, Int(env["SAMPLES"] ?? "10") ?? 10))
        if env["TEST_MLX"] == "1" {
            defer {
                ModelProcess.qwen.shutdown()
                Dexter.shared.shutdown()
            }
            guard ModelProcess.qwen.installed, Dexter.installed else {
                XCTFail("Install both local models before TEST_MLX=1")
                return
            }
            // Index 0 initializes both Python workers. Alternate warm order.
            try await trial("qwen-dexter", 0)
            for i in 1...count {
                let paths = i.isMultiple(of: 2) ? ["qwen-dexter", "qwen"] : ["qwen", "qwen-dexter"]
                for name in paths { try await trial(name, i) }
            }
        }
        for i in 0...max(30, count) {
            try await trial("direct", i)
            try await trial("ocr", i)
        }
    }
}
