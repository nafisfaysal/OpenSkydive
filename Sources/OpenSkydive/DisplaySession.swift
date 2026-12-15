import AppKit
import Vision

struct DisplayFrame {
    let current: CGImage
    var previous: CGImage?
}

@MainActor
protocol DisplaySource: AnyObject {
    var displayID: CGDirectDisplayID { get }
    var bounds: CGRect { get }
    var current: Bool { get }
    func start() async throws
    func read() throws -> DisplayFrame?
    func close()
}

/// A session lives only as long as explicit live mode. Multiple desktop
/// requests may share frames and local OCR, never approvals or action state.
@MainActor
final class DisplaySession {
    private let makeFeed: (CGDirectDisplayID) -> ScreenFeed
    private let foreground: () throws -> pid_t
    private var feed: ScreenFeed?
    var active: Bool { feed?.active == true }
    var counters: ScreenFeed.Counters { feed?.counters ?? .init() }

    convenience init() {
        self.init(
            makeFeed: { ScreenFeed(displayID: $0) },
            foreground: {
                guard let app = NSWorkspace.shared.frontmostApplication else {
                    throw DiveError("Select the app you want to work in.")
                }
                let scene = Scene(
                    app: app.localizedName ?? "App", bundle: app.bundleIdentifier ?? "",
                    pid: app.processIdentifier, bounds: .zero, targets: [])
                try Safety.check(scene)
                _ = try Focus.inspect(scene.pid)
                return scene.pid
            })
    }

    init(makeFeed: @escaping (CGDirectDisplayID) -> ScreenFeed, foreground: @escaping () throws -> pid_t) {
        self.makeFeed = makeFeed
        self.foreground = foreground
    }

    func sharedFeed(display: CGDirectDisplayID) -> ScreenFeed {
        if let feed, feed.displayID == display, feed.current { return feed }
        close()
        let next = makeFeed(display)
        feed = next
        return next
    }

    /// The caller decides when a speech fragment is stable. This path
    /// generates no JPEGs, provider requests, actions or user history.
    func prefetch(display: CGDirectDisplayID) async throws {
        try Task.checkCancellation()
        let pid: pid_t
        do {
            pid = try foreground()
        } catch {
            close()
            throw error
        }
        let shared = sharedFeed(display: display)
        do {
            _ = try await shared.capture(labels: true, image: false, speculative: true)
            try Task.checkCancellation()
            guard feed === shared, try foreground() == pid else {
                throw DiveError("The active app changed while reading the screen.")
            }
        } catch {
            // A cancelled caller can hand off an in-flight read to the next
            // observation. Only this session's owner ends live capture.
            if feed === shared && !Task.isCancelled { close() }
            throw error
        }
    }

    func close() {
        feed?.close()
        feed = nil
    }
}

@MainActor
final class ScreenFeed {
    struct Counters {
        var ocrStarts = 0
        var ocrReuses = 0
        var prefetchedFrames = 0
    }

    struct Observation {
        let original: CGImage
        let targets: [Target]
        let jpeg: Data?
        let previous: Data?
    }

    typealias Reader = @Sendable (CGImage, CGRect) async throws -> [Target]
    private let source: DisplaySource
    private let recognize: Reader
    private var startup: Task<Void, Error>?
    private var closed = false
    private var ocr: (image: CGImage, task: Task<[Target], Error>)?
    private(set) var counters = Counters()

    var displayID: CGDirectDisplayID { source.displayID }
    var bounds: CGRect { source.bounds }
    var current: Bool { !closed && source.current }
    var active: Bool { startup != nil && !closed }

    convenience init(displayID: CGDirectDisplayID) {
        self.init(source: ScreenSource(displayID: displayID))
    }

    init(
        source: DisplaySource,
        recognize: @escaping Reader = { image, bounds in
            let request = VNRecognizeTextRequest()
            return try await withTaskCancellationHandler {
                try Task.checkCancellation()
                return try Pixels.read(image, in: bounds, request: request)
            } onCancel: {
                request.cancel()
            }
        }
    ) {
        self.source = source
        self.recognize = recognize
    }

    private func check() throws {
        try Task.checkCancellation()
        if closed { throw CancellationError() }
        guard source.current else {
            close()
            throw DiveError("The display changed. Request the action again.")
        }
    }

    private func read() throws -> DisplayFrame? {
        try check()
        do { return try source.read() } catch {
            close()
            throw error
        }
    }

    private func ready() async throws {
        try check()
        let task =
            startup
            ?? Task { [source] in
                try Task.checkCancellation()
                try await source.start()
            }
        startup = task
        do { try await task.value } catch {
            close()
            throw error
        }
        try check()
    }

    /// Coalesce an in-flight read as well as a completed one. ScreenSource
    /// creates a distinct immutable image for each complete frame.
    private func recognition(for image: CGImage) -> Task<[Target], Error> {
        if let ocr, ocr.image === image {
            counters.ocrReuses += 1
            return ocr.task
        }
        ocr?.task.cancel()
        counters.ocrStarts += 1
        let job = Task.detached(priority: .userInitiated) { [bounds, recognize] in
            try Task.checkCancellation()
            let labels = try await recognize(image, bounds)
            try Task.checkCancellation()
            return labels
        }
        ocr = (image, job)
        return job
    }

    private nonisolated static func encode(_ frame: DisplayFrame, needed: Bool) async throws -> (Data?, Data?) {
        guard needed else { return (nil, nil) }
        try Task.checkCancellation()
        let current = try Pixels.jpeg(frame.current)
        try Task.checkCancellation()
        return (current, try frame.previous.map(Pixels.jpeg))
    }

    func latestIs(_ image: CGImage) -> Bool { (try? read()?.current) === image }

    func capture(labels: Bool, image: Bool, speculative: Bool = false, requireLatest: Bool = true) async throws
        -> Observation
    {
        try await ready()
        var frame = try read()
        for _ in 0..<180 {
            if frame != nil { break }
            try await sleepMS(20)
            frame = try read()
        }
        for attempt in 0..<3 {
            if attempt > 0 { frame = try read() }
            guard let frame else {
                close()
                throw DiveError("No screen frame arrived. Check your Screen Recording permission.")
            }
            let job = labels ? recognition(for: frame.current) : nil
            // Image encoding and OCR are independent consumers of one snapshot.
            async let encoded = Self.encode(frame, needed: image)
            let targets: [Target]
            do { targets = try await job?.value ?? [] } catch {
                try check()
                // A concurrent reader may have superseded this frame.
                if ocr?.task != job { continue }
                ocr = nil
                throw error
            }
            let (jpeg, previous) = try await encoded
            try check()
            // Live clients may only consume the latest complete frame. A
            // standalone task keeps its snapshot semantics on animated screens
            // and still compares pixels at the proposed target before dispatch.
            if requireLatest, try read()?.current !== frame.current { continue }
            if speculative { counters.prefetchedFrames += 1 }
            return Observation(original: frame.current, targets: targets, jpeg: jpeg, previous: previous)
        }
        throw DiveError("The screen kept changing. Pause and try again.")
    }

    func validate(_ targets: [Target], original: CGImage?) throws {
        guard let original, let current = try read()?.current else {
            throw DiveError("The display changed. Request the action again.")
        }
        for target in targets {
            let a = Pixels.patch(original, around: target.center, in: bounds)
            let b = Pixels.patch(current, around: target.center, in: bounds)
            guard Pixels.unchanged(a, b) else {
                throw DiveError("The target moved or changed. I stopped before clicking.")
            }
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        startup?.cancel()
        startup = nil
        ocr?.task.cancel()
        ocr = nil
        source.close()
    }
}
