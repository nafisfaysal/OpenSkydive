import XCTest

@testable import OpenSkydive

final class CanopyTests: XCTestCase {
    @MainActor func testIdleTogglePreservesTextAndNeverActivatesSensors() async {
        let session = Session()
        session.prompt = "Click Star"
        XCTAssertFalse(session.folded)
        session.togglePanelSize()
        XCTAssertTrue(session.folded)
        XCTAssertEqual(session.phase, .idle)
        XCTAssertTrue(session.sensors.isEmpty)
        session.togglePanelSize()
        XCTAssertFalse(session.folded)
        XCTAssertEqual(session.prompt, "Click Star")
        XCTAssertFalse(session.active)
        XCTAssertTrue(session.activity.isEmpty)
    }

    @MainActor func testCompactVoiceCanExpandAndRefoldWithoutLosingTaskOrIndicators() async {
        let session = Session()
        session.listening = true
        session.capture = true
        session.transcript = "Circle the File menu"
        XCTAssertTrue(session.folded)
        XCTAssertEqual(session.phase, .listening)
        XCTAssertEqual(session.compactDetail, session.transcript)
        XCTAssertEqual(session.sensors, "Mic + screen")
        session.togglePanelSize()
        XCTAssertFalse(session.folded)
        session.busy = true
        session.transcript = ""
        session.message = "Reading the screen"
        XCTAssertEqual(session.phase, .thinking)
        XCTAssertFalse(session.folded)
        session.togglePanelSize()
        XCTAssertTrue(session.folded)
        XCTAssertEqual(session.compactDetail, "Reading the screen")
        session.performingStep = true
        XCTAssertEqual(session.phase, .working)
        XCTAssertEqual(session.sensors, "Mic + screen")
        session.mute()
        XCTAssertTrue(session.busy)
        XCTAssertEqual(session.sensors, "Screen")
        session.stop(silent: true)
        XCTAssertFalse(session.folded)
        XCTAssertEqual(session.sensors, "")
        XCTAssertEqual(session.phase, .idle)
    }

    @MainActor func testReviewAndRecoveryCannotBeCollapsed() async {
        let session = Session()
        session.busy = true
        XCTAssertTrue(session.folded)
        let approval = Approval(
            intent: Intent(action: .type, text: "Sample", start: nil, end: nil, reason: ""), app: "Note")
        session.pending = approval
        session.togglePanelSize()
        XCTAssertFalse(session.folded)
        XCTAssertEqual(session.pending?.id, approval.id)
        session.pending = nil
        XCTAssertTrue(session.folded)
        session.takeover()
        XCTAssertTrue(session.canResume)
        session.togglePanelSize()
        XCTAssertFalse(session.folded)
        session.stop(silent: true)
        session.say("Check your selection", failure: true)
        session.togglePanelSize()
        XCTAssertFalse(session.folded)
        session.error = false
        session.drawer = .settings
        session.togglePanelSize()
        XCTAssertFalse(session.folded)
    }

    @MainActor func testPracticeShowsBoardDuringRealWorkAndResetsPhaseAfterInterruption() async throws {
        let session = Session()
        session.switchTarget()
        session.togglePanelSize()
        session.start("Wait then click Star")
        defer { session.stop(silent: true) }
        XCTAssertEqual(session.phase, .thinking)
        for _ in 0..<90 where !session.performingStep { try await sleepMS(5) }
        XCTAssertEqual(session.phase, .working)
        XCTAssertFalse(session.folded)
        session.stop(silent: true)
        XCTAssertEqual(session.phase, .idle)
        XCTAssertFalse(session.board.starred)
        XCTAssertFalse(session.performingStep)
    }

    func testResizingKeepsTopCenterAndDoesNotDrift() {
        let area = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let start = CGRect(x: 470, y: 630, width: 500, height: 220)
        var frame = start
        for size in [CGSize(width: 56, height: 56), CGSize(width: 282, height: 60), start.size] {
            frame = PanelFrame.resized(frame, to: size, in: area)
            XCTAssertEqual(frame.midX, start.midX)
            XCTAssertEqual(frame.maxY, start.maxY)
            XCTAssertEqual(frame.size, size)
        }
        XCTAssertEqual(start, frame)
    }

    func testReviewOpensInsideTheCurrentDisplayFromEveryCorner() {
        let area = CGRect(x: -1440, y: -225, width: 1440, height: 810)
        for x in [area.minX, area.maxX - 56] {
            for y in [area.minY, area.maxY - 56] {
                let orb = CGRect(x: x, y: y, width: 56, height: 56)
                let card = PanelFrame.resized(orb, to: CGSize(width: 500, height: 450), in: area)
                XCTAssertTrue(area.contains(card))
                XCTAssertTrue(card.contains(orb))
            }
        }
    }
}
