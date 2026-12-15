import Foundation
import XCTest

@testable import OpenSkydive

/// Starts with labels already available. No screen, network, mouse, approval
/// or animation is involved. Stop at the first dispatch, before any UI work.
@MainActor
private final class VirtualNote: Desktop, Planning {
    enum Stop: Error { case dispatched }
    let practice = true
    let scene: Scene
    let control: Target
    let delayMS: Int
    let useQwen: Bool
    var plannerCalls = 0
    var firstStep: Step?
    var dispatches = 0
    var hitTime: UInt64?

    init(scene: Scene, control: Target, delayMS: Int, useQwen: Bool) {
        self.scene = scene
        self.control = control
        self.delayMS = delayMS
        self.useQwen = useQwen
    }

    func observe(labels: Bool, image: Bool) async throws -> Scene { scene }
    func close() {}

    func next(_ request: Request) async throws -> Step {
        plannerCalls += 1
        if useQwen {
            let step = try await Planner().next(request)
            firstStep = step
            return step
        }
        if delayMS > 0 { try await Task.sleep(for: .milliseconds(delayMS), tolerance: .zero) }
        return Step(action: .click, target: control.id)
    }

    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws {
        let now = DispatchTime.now().uptimeNanoseconds
        dispatches += 1
        if intent.action == .click, let point = intent.focus, control.bounds.contains(point) {
            hitTime = now
        }
        throw Stop.dispatched
    }
}

private struct StudyCase: Decodable {
    let name: String
    let goal: String
    let id: Int
}

private struct PlayerFixture: Decodable {
    struct Label: Decodable {
        let title, role: String
        let x, y, w, h: CGFloat
    }
    let app: String
    let width, height: CGFloat
    let labels: [Label]
    let cases: [StudyCase]

    static func load() throws -> Self {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("benchmarks/player.json"))
        return try JSONDecoder().decode(Self.self, from: data)
    }

    var scene: Scene {
        let targets = labels.enumerated().map { index, label in
            Target(
                id: index + 1, label: label.title,
                bounds: CGRect(x: label.x, y: label.y, width: label.w, height: label.h),
                role: ControlRole(accessibility: label.role))
        }
        return Scene(
            app: app, bundle: "org.example.player", pid: 0,
            bounds: CGRect(x: 0, y: 0, width: width, height: height), targets: targets)
    }
}

final class RoutingStudy: XCTestCase {
    private func emit(_ line: String) throws {
        try FileHandle.standardOutput.write(contentsOf: Data("ROUTING \(line)\n".utf8))
    }

    /// ROUTING_STUDY=1 runs the scripted control. ROUTING_STUDY=qwen runs
    /// the installed local planner on the note. Use player for a second scene.
    @MainActor func testRouting() async throws {
        let mode = ProcessInfo.processInfo.environment["ROUTING_STUDY"]
        guard mode == "1" || mode == "qwen" || mode == "player" else {
            throw XCTSkip("Set ROUTING_STUDY=1, qwen or player")
        }
        let useQwen = mode != "1"
        let player = mode == "player" ? try PlayerFixture.load() : nil
        if useQwen && !ModelProcess.qwen.installed {
            XCTFail("Install local Qwen before running ROUTING_STUDY=qwen")
            return
        }
        defer { if useQwen { ModelProcess.qwen.shutdown() } }
        var cases: [StudyCase] = [
            .init(name: "color", goal: "Click Color", id: 3),
            .init(name: "title", goal: "Could you click the Title field?", id: 1),
            .init(name: "star", goal: "Please mark this note as a favorite using the Star button.", id: 2),
        ]
        if let player {
            cases = player.cases
        } else if useQwen {
            // These requests do not name a control. Every one requires planning.
            cases += [
                .init(name: "rename", goal: "Select the field where I can rename this note.", id: 1),
                .init(name: "background", goal: "Change the note background from peach to blue.", id: 3),
                .init(name: "favorite", goal: "Add this note to my favorites.", id: 2),
            ]
        }
        let provider = useQwen ? "qwen" : "scripted"
        let delays = useQwen ? [0] : [0, 100]
        let options = Options(engine: .qwen, pace: .fast, limit: 1, dexter: false, preferExactLabels: true)
        let warmups = useQwen ? 2 : 3
        let trials = useQwen ? 10 : 30
        try emit("project,task,provider,delay_ms,trial,elapsed_us,planner_calls,ok")
        for i in (1 - warmups)...trials {
            let reverse = i.isMultiple(of: 2)
            for delay in reverse ? Array(delays.reversed()) : delays {
                for item in reverse ? Array(cases.reversed()) : cases {
                    let scene: Scene
                    if let player {
                        scene = player.scene
                    } else {
                        scene = try await PracticeBoard().observe(labels: true, image: false)
                    }
                    let control = try XCTUnwrap(scene.targets.first { $0.id == item.id })
                    let note = VirtualNote(scene: scene, control: control, delayMS: delay, useQwen: useQwen)
                    let agent = Agent(desktop: note, planner: note, review: { _, _ in XCTFail("Practice only") })
                    let start = DispatchTime.now().uptimeNanoseconds
                    do {
                        _ = try await agent.run(goal: item.goal, previous: [], options: options)
                    } catch VirtualNote.Stop.dispatched {
                        // This dispatch is the endpoint, including for wrong actions.
                    } catch {
                        XCTFail("\(item.name) trial \(i) failed before dispatch: \(error)")
                    }
                    let ok = note.dispatches == 1 && note.hitTime != nil
                    if i > 0 {
                        let elapsed = note.hitTime.map { String(($0 - start + 500) / 1000) } ?? ""
                        try emit(
                            "openskydive,\(item.name),\(provider),\(delay),\(i),\(elapsed),\(note.plannerCalls),\(ok)")
                    }
                    if i == 1, let step = note.firstStep {
                        print("First prediction", item.name, step.action.rawValue, step.target)
                    }
                    XCTAssertTrue(ok, "Expected a single click on \(item.name) for trial \(i)")
                }
            }
        }
    }
}
