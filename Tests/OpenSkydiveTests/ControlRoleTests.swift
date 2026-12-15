import XCTest

@testable import OpenSkydive

final class ControlRoleTests: XCTestCase {
    func testOnlyRecognizedRolesAreUsed() {
        XCTAssertEqual(ControlRole(accessibility: "AXTextField"), .field)
        XCTAssertEqual(ControlRole(accessibility: "AXButton"), .button)
        XCTAssertEqual(ControlRole(accessibility: "AXLink"), .link)
        XCTAssertEqual(ControlRole(accessibility: "AXCheckBox"), .checkbox)
        XCTAssertEqual(ControlRole(accessibility: "AXStaticText"), .text)
        XCTAssertEqual(ControlRole(accessibility: "AXMenuItem"), .menu)
        XCTAssertNil(ControlRole(accessibility: "AXWindow"))
        XCTAssertNil(ControlRole(accessibility: "unknown"))
    }

    func testPreservesKnownLabelsAndSkipsOffscreenTargets() {
        var scene = ModelTests.scene
        scene.targets[0].role = .link
        scene.targets.append(Target(id: 3, label: "Other", bounds: CGRect(x: -50, y: 1, width: 10, height: 10)))
        XCTAssertEqual(ControlRole.labels(for: scene), scene.targets)
        var points: [CGPoint] = []
        let labels = ControlRole.annotated(
            scene, now: { 0 },
            lookup: {
                points.append($0)
                return .button
            })
        XCTAssertEqual(points, [scene.targets[1].center])
        XCTAssertEqual(labels.map(\.role), [.link, .button, nil])
        XCTAssertEqual(labels.map(\.id), scene.targets.map(\.id))
        XCTAssertNil(scene.targets[1].role)
    }

    func testRespectsLabelLimitAndSoftDeadline() {
        var scene = ModelTests.scene
        scene.targets = Array(repeating: scene.targets[0], count: 60)
        let labels = ControlRole.annotated(scene, now: { 0 }, lookup: { _ in .text })
        XCTAssertEqual(labels.filter { $0.role != nil }.count, 24)
        var time: TimeInterval = 0
        let slow = ControlRole.annotated(
            scene, now: { time },
            lookup: { _ in
                time += 0.020
                return .field
            })
        XCTAssertEqual(slow.filter { $0.role != nil }.count, 3)
    }

    func testLocalPromptKeepsControlDataSeparateFromTheUserGoal() {
        var scene = ModelTests.scene
        scene.targets[0].role = .button
        let request = Request(
            goal: "Select New Note", history: ["Earlier turn"], scene: scene, options: Options(engine: .qwen))
        let local = request.localPrompt(labels: scene.targets)
        XCTAssertTrue(local.contains("#1 button \"Archive\""))
        XCTAssertTrue(local.contains("Earlier turn"))
        XCTAssertTrue(local.hasSuffix("User instruction: Select New Note"))
        XCTAssertFalse(request.prompt.contains("#1 button"))
    }
}
