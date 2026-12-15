import AppKit
import XCTest

@testable import OpenSkydive

/// No screen, Accessibility, input, microphone or network calls.
@MainActor
private final class FakeFrames: DisplaySource {
    let displayID: CGDirectDisplayID
    let bounds = CGRect(x: -160, y: 0, width: 160, height: 100)
    var current = true
    var frame: DisplayFrame?
    var onStart: () async throws -> Void = {}
    var starts = 0
    var stops = 0

    init(_ id: CGDirectDisplayID = 1) {
        displayID = id
        frame = DisplayFrame(current: Self.image(160))
    }
    static func image(_ width: Int) -> CGImage {
        let c = CGContext(
            data: nil, width: width, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(gray: width == 160 ? 0 : 1, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: width, height: 100))
        return c.makeImage()!
    }
    func start() async throws {
        starts += 1
        try await onStart()
    }
    func read() throws -> DisplayFrame? { frame }
    func close() {
        stops += 1
        frame = nil
    }
    func makeFeed() -> ScreenFeed {
        ScreenFeed(source: self) { image, rect in
            [Target(id: 1, label: String(image.width), bounds: rect)]
        }
    }
}

@MainActor
private final class Pause {
    private var waiting: CheckedContinuation<Void, Never>?
    private var entered: CheckedContinuation<Void, Never>?
    func hold() async {
        await withCheckedContinuation { continuation in
            waiting = continuation
            entered?.resume()
            entered = nil
        }
    }
    func waitForEntry() async {
        if waiting == nil { await withCheckedContinuation { entered = $0 } }
    }
    func resume() {
        waiting?.resume()
        waiting = nil
    }
}

final class DisplaySessionTests: XCTestCase {
    @MainActor func testSharedLabelCacheUsesExactFrameAndKeepsOriginalPerObservation() async throws {
        let frames = FakeFrames()
        let session = DisplaySession(makeFeed: { _ in frames.makeFeed() }, foreground: { 15 })
        let feed = session.sharedFeed(display: 1)
        XCTAssertFalse(session.active)
        try await session.prefetch(display: 1)
        XCTAssertTrue(session.active)
        XCTAssertEqual(session.counters.prefetchedFrames, 1)
        let first = try await feed.capture(labels: true, image: false)
        XCTAssertNil(first.jpeg)
        XCTAssertNil(first.previous)
        XCTAssertEqual(first.targets.first?.label, "160")
        XCTAssertEqual(session.counters.ocrStarts, 1)
        XCTAssertEqual(session.counters.ocrReuses, 1)

        frames.frame = DisplayFrame(current: FakeFrames.image(320), previous: first.original)
        try await session.prefetch(display: 1)
        let second = try await feed.capture(labels: true, image: true)
        XCTAssertEqual(second.targets.first?.label, "320")
        XCTAssertEqual(try NSBitmapImageRep(data: XCTUnwrap(second.jpeg))?.pixelsWide, 320)
        XCTAssertEqual(try NSBitmapImageRep(data: XCTUnwrap(second.previous))?.pixelsWide, 160)
        XCTAssertEqual(session.counters.ocrStarts, 2)
        XCTAssertEqual(session.counters.ocrReuses, 2)
        XCTAssertEqual(frames.starts, 1)
        XCTAssertThrowsError(try feed.validate(first.targets, original: first.original))
        XCTAssertNoThrow(try feed.validate(second.targets, original: second.original))
        session.close()
        session.close()
        XCTAssertFalse(session.active)
        XCTAssertEqual(frames.stops, 1)
        XCTAssertEqual(session.counters.ocrStarts, 0)
        XCTAssertThrowsError(try feed.validate(second.targets, original: second.original))
    }

    @MainActor func testFrameChangesDuringRecognition() async throws {
        let frames = FakeFrames()
        let pause = Pause()
        let feed = ScreenFeed(source: frames) { image, rect in
            if image.width == 160 { await pause.hold() }
            return [Target(id: 1, label: String(image.width), bounds: rect)]
        }
        let observing = Task { try await feed.capture(labels: true, image: true) }
        await pause.waitForEntry()
        frames.frame = DisplayFrame(current: FakeFrames.image(320))
        pause.resume()
        let result = try await observing.value
        XCTAssertEqual(result.targets.first?.label, "320")
        XCTAssertEqual(try NSBitmapImageRep(data: XCTUnwrap(result.jpeg))?.pixelsWide, 320)
        XCTAssertEqual(feed.counters.ocrStarts, 2)
        feed.close()
    }

    @MainActor func testClosedDuringStartupCannotResumeOrCloseReplacement() async throws {
        let first = FakeFrames()
        let second = FakeFrames(2)
        let pause = Pause()
        first.onStart = { await pause.hold() }
        let session = DisplaySession(makeFeed: { ($0 == 1 ? first : second).makeFeed() }, foreground: { 15 })
        let pending = Task { try await session.prefetch(display: 1) }
        await pause.waitForEntry()
        session.close()
        try await session.prefetch(display: 2)
        pause.resume()
        do {
            try await pending.value
            XCTFail("Closed stream returned a frame")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(first.stops, 1)
        XCTAssertEqual(second.starts, 1)
        XCTAssertTrue(session.active)
        session.close()
        XCTAssertEqual(second.stops, 1)
    }

    @MainActor func testOverlappingReadsShareStartupAndRecognition() async throws {
        let frames = FakeFrames()
        let pause = Pause()
        frames.onStart = { await pause.hold() }
        let session = DisplaySession(makeFeed: { _ in frames.makeFeed() }, foreground: { 15 })
        let pending = Task { try await session.prefetch(display: 1) }
        await pause.waitForEntry()
        let feed = session.sharedFeed(display: 1)
        let observation = Task { try await feed.capture(labels: true, image: false) }
        await Task.yield()
        pause.resume()
        try await pending.value
        let result = try await observation.value
        XCTAssertEqual(result.targets.first?.label, "160")
        XCTAssertEqual(frames.starts, 1)
        XCTAssertEqual(feed.counters.ocrStarts, 1)
        XCTAssertEqual(feed.counters.ocrReuses, 1)
        session.close()
    }

    @MainActor func testExpiredDisplayAndDeniedPrefetch() async throws {
        let frames = FakeFrames()
        let replacement = FakeFrames()
        var deny = false
        let session = DisplaySession(
            makeFeed: { _ in (frames.current ? frames : replacement).makeFeed() },
            foreground: {
                if deny { throw DiveError("Restricted foreground") }
                return 15
            })
        try await session.prefetch(display: 1)
        frames.current = false
        try await session.prefetch(display: 1)
        XCTAssertEqual(frames.stops, 1)
        XCTAssertEqual(replacement.starts, 1)
        XCTAssertEqual(session.counters.ocrReuses, 0)
        deny = true
        do {
            try await session.prefetch(display: 1)
            XCTFail("A restricted foreground was read")
        } catch { XCTAssertEqual(error as? DiveError, DiveError("Restricted foreground")) }
        XCTAssertFalse(session.active)
        XCTAssertEqual(replacement.stops, 1)
    }
}

extension DisplaySessionTests {
    @MainActor func testSharedDesktopCloseLeavesFeedUntilSessionEnds() async throws {
        let frames = FakeFrames()
        let session = DisplaySession(makeFeed: { _ in frames.makeFeed() }, foreground: { 15 })
        try await session.prefetch(display: 1)
        let draft = MacDesktop(display: 1, mark: { _, _ in }, prepare: { _, _ in }, streaming: {}, session: session)
        let actual = MacDesktop(display: 1, mark: { _, _ in }, prepare: { _, _ in }, streaming: {}, session: session)
        XCTAssertTrue(draft.feed === actual.feed)
        XCTAssertFalse(draft.matches(actual), "Missing observations cannot match")
        draft.close()
        XCTAssertTrue(session.active)
        let oldFrame = try XCTUnwrap(frames.frame?.current)
        XCTAssertTrue(actual.feed.latestIs(oldFrame))
        frames.frame = DisplayFrame(current: FakeFrames.image(oldFrame.width))
        XCTAssertFalse(actual.feed.latestIs(oldFrame), "Identical dimensions and colors cannot imply frame identity")
        actual.close()
        XCTAssertEqual(frames.stops, 0)
        session.close()
        XCTAssertEqual(frames.stops, 1)
    }

    @MainActor func testCloseDuringOCRDiscardsLateResult() async throws {
        let frames = FakeFrames()
        let pause = Pause()
        let feed = ScreenFeed(source: frames) { _, _ in
            await pause.hold()
            return []
        }
        let session = DisplaySession(makeFeed: { _ in feed }, foreground: { 15 })
        let pending = Task { try await session.prefetch(display: 1) }
        await pause.waitForEntry()
        session.close()
        pause.resume()
        do {
            try await pending.value
            XCTFail("Cancelled OCR delivered a result")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertFalse(session.active)
        XCTAssertEqual(frames.stops, 1)
        XCTAssertEqual(feed.counters.prefetchedFrames, 0)
    }

    @MainActor func testStandaloneSnapshotStillWorksDuringAnimation() async throws {
        let frames = FakeFrames()
        let pause = Pause()
        let feed = ScreenFeed(source: frames) { image, rect in
            await pause.hold()
            return [Target(id: 1, label: String(image.width), bounds: rect)]
        }
        let pending = Task { try await feed.capture(labels: true, image: true, requireLatest: false) }
        await pause.waitForEntry()
        frames.frame = DisplayFrame(current: FakeFrames.image(320))
        pause.resume()
        let observation = try await pending.value
        XCTAssertEqual(observation.targets.first?.label, "160")
        XCTAssertEqual(try NSBitmapImageRep(data: XCTUnwrap(observation.jpeg))?.pixelsWide, 160)
        XCTAssertFalse(feed.latestIs(observation.original))
        XCTAssertThrowsError(try feed.validate(observation.targets, original: observation.original))
        feed.close()
    }
}
