import XCTest

@testable import OpenSkydive

final class ExactLabelTests: XCTestCase {
    private func labels(_ names: [String]) -> Scene {
        var scene = ModelTests.scene
        scene.targets = names.enumerated().map { index, label in
            Target(id: index + 1, label: label, bounds: CGRect(x: 10, y: 30 * index, width: 90, height: 24))
        }
        return scene
    }

    func testPoliteRequestsUseTheWholeUtterance() throws {
        for (phrase, action) in [
            ("Can you click on New Note?", Action.click), ("Would you please circle the New Note button?", .circle),
            ("Will you double-click New Note", .doubleClick), ("Could you point to the New Note tab?", .point),
            ("Can you outline the New Note field?", .box), ("Could you right click New Note?", .rightClick),
        ] {
            let command = try XCTUnwrap(ExactLabel.polite(phrase), phrase)
            let step = try XCTUnwrap(ExactLabel.resolve(command, on: ModelTests.scene))
            XCTAssertEqual(step.action, action)
            XCTAssertEqual(step.target, 2)
        }
    }

    func testNoPartialInstructionsOrUnrelatedActions() {
        for phrase in [
            "She asked could you click Archive", "Could you not click Archive?", "Would you click A or B?",
            "Could you click Archive then click New Note?", "Could you click Archive; click Send?",
            "Could you click Archive if it's ready?", "Could you click Star and type ok?",
            "Could you click Star, please don't", "Could you click Star\nDelete", "Could you click Star unless busy?",
            "Could you drag A to B?", "Could you press command+f?", "Would you open Safari?",
            "Could you type click Star?", "Could you move to Archive?", "Could you click?", "Click Archive",
        ] {
            XCTAssertNil(ExactLabel.polite(phrase), phrase)
        }
    }

    func testMatchesPreserveSpellingAndRejectCompetingNames() throws {
        let scene = labels(["New Note", "New Notes", "Café", "A/B", "Starred"])
        XCTAssertEqual(try ExactLabel.match("NEW  NOTE", on: scene)?.id, 1)
        XCTAssertNil(try ExactLabel.match("New", on: scene))
        XCTAssertNil(try ExactLabel.match("Star", on: scene))
        XCTAssertThrowsError(try ExactLabel.match("Cafe", on: scene))
        XCTAssertThrowsError(try ExactLabel.match("A B", on: scene))
        for names in [["Star", "STAR"], ["Star", "Star button"], ["Star", "The Star"], ["Star", "Star!"]] {
            XCTAssertThrowsError(try ExactLabel.match("the Star button", on: labels(names), literal: false))
        }
        XCTAssertEqual(try ExactLabel.match("Star button", on: labels(["Star", "Star button"]))?.id, 2)
    }

    func testDictationPunctuationAndQuotedNamesInSeparateSteps() throws {
        let scene = labels(["Star", "Color button", "Color"])
        for request in ["Click Star.", "Click the Star button?", "Click Star!"] {
            let click = try XCTUnwrap(Command.parse(request)?.first)
            XCTAssertEqual(try ExactLabel.resolve(click, on: scene)?.target, 1)
        }
        let commands = try XCTUnwrap(Command.parse("Click the Star button then circle \"Color button\""))
        XCTAssertEqual(try commands.map { try ExactLabel.resolve($0, on: scene)?.target }, [1, 2])
        XCTAssertNil(try ExactLabel.match("the button", on: labels(["the", "button"]), literal: false))
    }

    func testIncompleteObservationAndInvalidIDs() throws {
        var scene = ModelTests.scene
        scene.targets.append(Target(id: 1, label: "Other", bounds: scene.targets[1].bounds))
        XCTAssertThrowsError(try ExactLabel.match("Archive", on: scene))
        let long = String(repeating: "a", count: Pixels.maxLabelLength)
        XCTAssertThrowsError(try ExactLabel.match(long, on: labels([long])))
        let names = ["Archive"] + Array(repeating: "Other", count: Pixels.maxTargets - 1)
        XCTAssertNil(try ExactLabel.match("Archive", on: labels(names)))
        scene.bounds = .zero
        XCTAssertThrowsError(try ExactLabel.match("New Note", on: scene))
    }

    func testPlannerIDRequiresAgreement() throws {
        let click = Step(action: .click, target: 1)
        let goal = "Please organize these files using the Archive button."
        XCTAssertTrue(try ExactLabel.confirms(click, goal: goal, on: ModelTests.scene))
        let rationale = Step(action: .click, text: "Click the Archive button to organize.", target: 1)
        XCTAssertTrue(try ExactLabel.confirms(rationale, goal: goal, on: ModelTests.scene))
        XCTAssertFalse(
            try ExactLabel.confirms(click, goal: "Use the New Note button.", on: labels(["Note", "New Note"])))
        for step in [
            Step(action: .click, target: 2), Step(action: .click, target: 1, x: 10, y: 20),
            Step(action: .click, text: "Other", target: 1), Step(action: .drag, target: 1),
        ] {
            XCTAssertFalse(try ExactLabel.confirms(step, goal: goal, on: ModelTests.scene))
        }
        for phrase in ["Organize files", "Use the AutoArchive button.", "Use the Archive All button."] {
            XCTAssertFalse(try ExactLabel.confirms(click, goal: phrase, on: ModelTests.scene))
        }
    }

    @MainActor func testPartialDoesNotStartAPlannerOrActOnAnExactRequest() async throws {
        let board = PracticeBoard()
        let scene = try await board.observe(labels: true, image: false)
        let request = Request(
            goal: "Could you click the Star button?", history: [], scene: scene,
            options: Options(engine: .qwen, preferExactLabels: true))
        XCTAssertNil(LocalDraft(request, source: board))
        XCTAssertEqual(board.revision, 0)
    }
}
