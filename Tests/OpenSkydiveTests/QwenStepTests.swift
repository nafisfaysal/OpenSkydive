import XCTest

@testable import OpenSkydive

final class QwenStepTests: XCTestCase {
    func testCompactLabelActions() throws {
        for action: Action in [.click, .doubleClick, .rightClick, .move, .point, .box, .circle] {
            let input = try JSONEncoder().encode([action.rawValue: 2])
            let step = try Planner.decodeQwen(input, on: ModelTests.scene)
            XCTAssertEqual(step, Step(action: action, target: 2))
            XCTAssertEqual(try step.resolved(on: ModelTests.scene).start?.label, "New Note")
        }
    }

    func testLiteralTextAndCompletion() throws {
        for step in [
            Step(action: .type, text: "One\nTwo"), Step(action: .key, text: "command+f"),
            Step(action: .wait), Step(action: .clear), Step(action: .ask, text: "Which label?"), .finish("Done"),
        ] {
            let input = try JSONEncoder().encode([step.action.rawValue: step.text])
            XCTAssertEqual(try Planner.decodeQwen(input, on: ModelTests.scene), step)
        }
    }

    func testInvalidArgumentOrUnknownTargetCannotReachDexter() throws {
        for raw in [
            #"{"click":"1"}"#, #"{"click":true}"#, #"{"click":0}"#, #"{"click":999}"#, #"{"click":-2}"#,
            #"{"click":1,"type":"Hello"}"#, #"{"open":2}"#, #"{"clear":"text"}"#, #"{"type":""}"#,
            #"{"drag":1}"#, #"{"arrow":1}"#, #"{"command":"shell"}"#, #"{"ask":2}"#, "{}", "[]",
        ] {
            XCTAssertThrowsError(try Planner.decodeQwen(Data(raw.utf8), on: ModelTests.scene), raw)
        }
    }
}
