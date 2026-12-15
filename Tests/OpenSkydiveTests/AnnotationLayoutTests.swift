import XCTest

@testable import OpenSkydive

final class AnnotationLayoutTests: XCTestCase {
    let display = CGRect(x: -1536, y: -430, width: 1536, height: 900)

    func testSecondaryDisplayTranslatesTargetsUsingBothAxes() {
        let layout = AnnotationLayout(screen: display)
        let local = CGRect(x: 340, y: 121, width: 70, height: 22)
        let global = local.offsetBy(dx: display.minX, dy: display.minY)
        let ring = layout.ring(for: Target(id: 1, label: "Settings", bounds: global))
        XCTAssertEqual(ring.midX, local.midX)
        XCTAssertEqual(ring.midY, local.midY)
        XCTAssertTrue(ring.contains(local))
        let appKitDisplay = CGRect(x: -1536, y: 430, width: 1536, height: 900)
        let panel = CGRect(x: -1150, y: 1100, width: 500, height: 180)
        let blocked = AnnotationLayout.localFrame(panel, on: appKitDisplay)
        XCTAssertEqual(blocked, CGRect(x: 386, y: 50, width: 500, height: 180))
        let visible = CGRect(x: 0, y: 30, width: 1536, height: 816)
        let label = layout.callout(
            size: CGSize(width: 124, height: 36), anchor: ring, avoiding: [blocked], visible: visible)
        XCTAssertTrue(visible.contains(label))
        XCTAssertFalse(blocked.intersects(label))
    }

    func testCalloutsStayClearOfTargetsAtAllFourCorners() {
        let layout = AnnotationLayout(screen: display)
        let surface = CGRect(origin: .zero, size: display.size)
        for x in [display.minX, display.maxX - 1] {
            for y in [display.minY, display.maxY - 1] {
                let bounds = CGRect(x: x - 1, y: y - 1, width: 2, height: 2)
                let target = Target(id: 0, label: "", bounds: bounds)
                let ring = layout.ring(for: target)
                XCTAssertEqual(layout.point(for: target), CGPoint(x: x - display.minX, y: y - display.minY))
                let box = layout.callout(size: CGSize(width: 290, height: 92), anchor: ring, avoiding: [])
                XCTAssertTrue(surface.contains(ring))
                XCTAssertTrue(surface.contains(box))
                XCTAssertFalse(box.intersects(ring))
                XCTAssertFalse(ring.isEmpty)
            }
        }
    }

    func testCrowdedTargetAndFreeNotesUseSeparateSpaces() {
        let layout = AnnotationLayout(screen: display)
        let ring = CGRect(x: 725, y: 284, width: 80, height: 42)
        var occupied = [ring]
        for index in 0..<9 {
            let frame = layout.callout(
                size: CGSize(width: 154, height: 38), anchor: index < 6 ? ring : nil, avoiding: occupied)
            XCTAssertFalse(occupied.contains(where: frame.intersects))
            occupied.append(frame)
        }
    }

    @MainActor func testPracticeCalloutsFitAlongsideControls() async {
        let screen = CGRect(origin: .zero, size: PracticeBoard.size)
        let layout = AnnotationLayout(screen: screen)
        for target in PracticeBoard.targets {
            let ring = layout.ring(for: target)
            let obstacles = PracticeBoard.targets.map(\.bounds) + [CGRect(x: 18, y: 95, width: 207, height: 23)]
            let frame = layout.callout(size: CGSize(width: 80, height: 27), anchor: ring, avoiding: obstacles)
            XCTAssertTrue(screen.contains(frame))
            XCTAssertFalse(ring.intersects(frame))
            XCTAssertFalse(obstacles.contains(where: frame.intersects))
        }
    }

    func testCaptionsDescribeMarkersAndKeepPreviewDetailsInPanel() {
        let first = Target(id: 1, label: "File", bounds: .zero)
        let last = Target(id: 2, label: "Edit", bounds: .zero)
        func caption(_ action: Action, text: String = "", review: Bool = false) -> String {
            let intent = Intent(
                action: action, text: text, start: first, end: action == .arrow ? last : nil, reason: "Private reason")
            return Mark(intent: intent, screen: display, color: Theme.mint, review: review).caption
        }
        XCTAssertEqual(caption(.circle), "File")
        XCTAssertEqual(caption(.box), "File")
        XCTAssertEqual(caption(.arrow), "File → Edit")
        XCTAssertEqual(caption(.point, text: "Look here"), "Look here")
        XCTAssertEqual(caption(.click, text: "Private text", review: true), "Click here")
        XCTAssertEqual(caption(.type, text: "Private text", review: true), "Type here")
    }
}
