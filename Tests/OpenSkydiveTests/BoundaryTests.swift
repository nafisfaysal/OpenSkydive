import AppKit
import XCTest

@testable import OpenSkydive

final class BoundaryTests: XCTestCase {
    func testQuotedSequence() throws {
        let steps = try XCTUnwrap(
            Command.parse("Please open TextEdit, then press Command + n then type “one then two”"))
        XCTAssertEqual(steps.map(\.step.action), [.open, .key, .type])
        XCTAssertEqual(steps.last?.step.text, "one then two")
        XCTAssertNil(Command.parse("click Star then invent something"))
        XCTAssertNil(Command.parse("Open Mail and summarize my inbox"))
        XCTAssertEqual(Command.parse("draw an arrow from Title to Color")?.first?.destination, "Color")
    }
    func testCredentialsAndApps() {
        for name in ["Terminal", "../../Foo", "file:///tmp/x", "iTerm2", "System Settings", "1Password", "Safari\nrun"]
        {
            XCTAssertThrowsError(try Safety.validateApp(name))
        }
        XCTAssertNoThrow(try Safety.validateApp("TextEdit"))
        var restricted = ModelTests.scene
        restricted.bundle = "com.apple.Terminal"
        XCTAssertThrowsError(try Safety.check(restricted))
    }
    func testCoordinatesOnOffsetDisplay() throws {
        var scene = ModelTests.scene
        scene.bounds = CGRect(x: -1920, y: -800, width: 1920, height: 1080)
        let focus = try XCTUnwrap(Step(action: .click, x: 1000, y: 1000).resolved(on: scene).focus)
        XCTAssertEqual(focus, CGPoint(x: -1, y: 279))
        XCTAssertThrowsError(try Step(action: .click, x: -1, y: 120).resolved(on: scene))
        XCTAssertThrowsError(try Step(action: .click, x: 1020, y: 200).resolved(on: scene))
        let box = Pixels.quartz(CGRect(x: 0.25, y: 0.5, width: 0.25, height: 0.25), in: scene.bounds)
        XCTAssertEqual(box, CGRect(x: -1440, y: -530, width: 480, height: 270))
    }
    func testBoundedSteps() {
        let scene = ModelTests.scene
        for bad in [
            Step(action: .click, target: 500), Step(action: .type, text: "a\u{0}b"),
            Step(action: .type, text: String(repeating: "A", count: 4001)),
            Step(action: .key, text: "right cmd+fake"), Step(action: .drag, target: 1),
            Step(action: .scroll, text: "sideways"),
        ] {
            XCTAssertThrowsError(try bad.resolved(on: scene))
        }
        XCTAssertThrowsError(try Prediction(x: .infinity, y: 0.5, passes: 1, ms: 600).coordinates())
        XCTAssertThrowsError(try Prediction(x: 0.1, y: 0.5, passes: 12, ms: 600).coordinates())
    }
    func testAmbiguity() throws {
        var scene = ModelTests.scene
        XCTAssertEqual(try scene.find("NEW NOTE").id, 2)
        scene.targets += [Target(id: 3, label: "New Note", bounds: scene.targets[0].bounds)]
        XCTAssertThrowsError(try scene.find("New Note"))
        XCTAssertThrowsError(try scene.find("Missing"))
    }
    func testDeviceInputPolicy() throws {
        let scene = ModelTests.scene
        for step in [
            Step(action: .key, text: "return"), Step(action: .key, text: "cmd+v"), Step(action: .click, target: 2),
            Step(action: .open, text: "TextEdit"), Step(action: .type, text: "hi"),
        ] {
            let input = try step.resolved(on: scene)
            XCTAssertTrue(Safety.needsReview(input, mode: .assist, direct: false))
            XCTAssertTrue(Safety.needsReview(input, mode: .review, direct: true))
            XCTAssertTrue(Safety.guide(input).action.marker)
        }
        XCTAssertFalse(
            Safety.needsReview(
                try Step(action: .scroll, text: "down").resolved(on: scene), mode: .assist, direct: false))
    }
    func testUnicode() throws {
        let copy = "Zażółć gęślą jaźń 🎉 family 👨‍👨‍👧‍👦. こんにちは"
        let chunks = try MacDesktop.chunks(copy)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 20 })
        XCTAssertEqual(chunks.map { String(decoding: $0, as: UTF16.self) }.joined(), copy)
    }
    func testEarlySpeechNeverMutates() {
        var fragment = SpeechSegment()
        XCTAssertNil(fragment.early("Click Star then type"))
        XCTAssertNil(fragment.early("Type hello then wait"))
        XCTAssertEqual(fragment.early("Circle Color then click"), "Circle Color")
        XCTAssertNil(fragment.early("Circle Color then click Star"))
        XCTAssertEqual(fragment.final("Circle Color then click Star"), "click Star")
        XCTAssertEqual(fragment.final("Click Color then click Star"), "Click Color then click Star")
    }
    func testRepeatCheckAllowsForPointDrift() throws {
        let scene = ModelTests.scene
        let first = try Step(action: .click, text: "First", x: 500, y: 500).resolved(on: scene)
        let next = try Step(action: .click, text: "Second", x: 517, y: 504).resolved(on: scene)
        XCTAssertTrue(first.repeats(next))
        let different = try Step(action: .click, x: 790, y: 812).resolved(on: scene)
        XCTAssertFalse(first.repeats(different))
    }
    func testDifferentPixelsRejectTarget() {
        XCTAssertFalse(Pixels.unchanged([], []))
        XCTAssertFalse(Pixels.unchanged([0, 5, 0], [200, 100, 30]))
        XCTAssertTrue(Pixels.unchanged([0, 5, 0], [5, 7, 9]))
    }
    @MainActor func testRealVisionOnPractice() async throws {
        let sample = try await PracticeBoard().observe(labels: true, image: true)
        let data = try XCTUnwrap(sample.jpeg)
        let cg = try XCTUnwrap(NSBitmapImageRep(data: data)?.cgImage)
        let labels = try Pixels.read(cg, in: sample.bounds)
        print("Vision labels on synthetic note:", labels.map(\.label))
        let result = try XCTUnwrap(labels.first(where: { $0.label.searchKey.contains("color") }))
        XCTAssertTrue(PracticeBoard.targets[2].bounds.contains(result.center))
    }
}
