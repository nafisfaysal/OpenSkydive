import AppKit
import CoreImage
import ScreenCaptureKit
import Vision

enum Pixels {
    /// Convert Vision's bottom-left normalized rectangles to Quartz display coordinates.
    static func quartz(_ v: CGRect, in b: CGRect) -> CGRect {
        CGRect(
            x: b.minX + v.minX * b.width, y: b.minY + (1 - v.maxY) * b.height,
            width: v.width * b.width, height: v.height * b.height)
    }

    static func read(_ image: CGImage, in bounds: CGRect) throws -> [Target] {
        let ocr = VNRecognizeTextRequest()
        ocr.recognitionLevel = .fast
        ocr.usesLanguageCorrection = false
        ocr.minimumTextHeight = 0.006
        try VNImageRequestHandler(cgImage: image).perform([ocr])
        var result = [Target]()
        for item in ocr.results ?? [] {
            guard let candidate = item.topCandidates(1).first, candidate.confidence >= 0.28,
                !candidate.string.trimmed.isEmpty
            else { continue }
            result.append(
                Target(
                    id: result.count + 1, label: String(candidate.string.prefix(180)),
                    bounds: quartz(item.boundingBox, in: bounds)))
            if result.count >= 300 { break }
        }
        return result
    }

    static func jpeg(_ image: CGImage) throws -> Data {
        guard
            let data = NSBitmapImageRep(cgImage: image).representation(
                using: .jpeg, properties: [.compressionFactor: 0.78])
        else {
            throw DiveError("Couldn’t encode the screen image.")
        }
        return data
    }

    /// Compare a small area around a proposed click, including unlabeled icons.
    static func patch(_ image: CGImage, around p: CGPoint, in b: CGRect) -> [UInt8] {
        let x = (p.x - b.minX) / b.width * CGFloat(image.width)
        let y = (p.y - b.minY) / b.height * CGFloat(image.height)
        let rect = CGRect(x: x - 32, y: y - 18, width: 64, height: 36).integral
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let crop = image.cropping(to: rect) else { return [] }
        var values = [UInt8](repeating: 0, count: 16 * 10 * 4)
        return values.withUnsafeMutableBytes { bytes -> [UInt8] in
            guard
                let ctx = CGContext(
                    data: bytes.baseAddress, width: 16, height: 10, bitsPerComponent: 8, bytesPerRow: 64,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return [] }
            ctx.interpolationQuality = .medium
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 16, height: 10))
            return Array(bytes)
        }
    }

    static func unchanged(_ first: [UInt8], _ second: [UInt8]) -> Bool {
        guard !first.isEmpty, first.count == second.count else { return false }
        let delta = zip(first, second).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return delta < 12 * first.count
    }
}

/// ScreenCaptureKit delivers frames on a dedicated queue. Replace the previous
/// frame instead of enqueuing a backlog or writing captures to disk.
private final class FrameInbox: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var frame: CGImage?
    private var previous: CGImage?
    private var arrival: TimeInterval = 0
    private var error: Error?
    private var ended = false
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid,
            let info =
                (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]])?.first,
            let raw = info[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
            let pixel = sample.imageBuffer
        else { return }
        let image = CIImage(cvPixelBuffer: pixel)
        guard let cg = context.createCGImage(image, from: image.extent) else { return }
        lock.withLock {
            if !ended {
                let now = ProcessInfo.processInfo.systemUptime
                previous = now - arrival < 0.4 ? frame : nil
                frame = cg
                arrival = now
            }
        }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock {
            self.error = error
            frame = nil
        }
    }
    func read() throws -> CGImage? {
        try lock.withLock {
            if let error { throw error }
            if ended { throw CancellationError() }
            return frame
        }
    }
    func earlier() -> CGImage? {
        lock.withLock { ProcessInfo.processInfo.systemUptime - arrival < 0.4 ? previous : nil }
    }
    func clear() {
        lock.withLock {
            ended = true
            frame = nil
            previous = nil
        }
    }
}

@MainActor
final class ScreenFeed {
    let displayID: CGDirectDisplayID
    let bounds: CGRect
    private let inbox = FrameInbox()
    private var stream: SCStream?
    private(set) var original: CGImage?
    private let queue = DispatchQueue(label: "org.openskydive.frames", qos: .userInitiated)
    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
        self.bounds = CGDisplayBounds(displayID)
    }

    private func start() async throws {
        guard CGPreflightScreenCaptureAccess() else {
            throw DiveError("Enable Screen Recording in Settings, then reopen OpenSkydive to read this display.")
        }
        let available = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        guard let display = available.displays.first(where: { $0.displayID == displayID }) else {
            throw DiveError("Your display changed. Open the panel on a connected display.")
        }
        let selfApps = available.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        guard !selfApps.isEmpty else {
            throw DiveError("Couldn’t exclude OpenSkydive from screen capture. Reopen the app.")
        }
        let filter = SCContentFilter(display: display, excludingApplications: selfApps, exceptingWindows: [])
        let config = SCStreamConfiguration()
        let ratio = min(2, 1920 / max(bounds.width, bounds.height))
        config.width = Int(bounds.width * ratio) / 2 * 2
        config.height = Int(bounds.height * ratio) / 2 * 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 6)
        config.showsCursor = false
        config.capturesAudio = false
        config.queueDepth = 3
        let stream = SCStream(filter: filter, configuration: config, delegate: inbox)
        try stream.addStreamOutput(inbox, type: .screen, sampleHandlerQueue: queue)
        self.stream = stream
        try await stream.startCapture()
        if Task.isCancelled {
            try? await stream.stopCapture()
            throw CancellationError()
        }
    }

    func capture(labels: Bool, image: Bool) async throws -> ([Target], Data?, Data?) {
        if stream == nil { try await start() }
        for _ in 0..<90 {
            try Task.checkCancellation()
            if let current = try inbox.read() {
                self.original = current
                let bounds = bounds
                let earlier = image ? inbox.earlier() : nil
                let result = try await Task.detached(priority: .userInitiated) {
                    let targets = labels ? try Pixels.read(current, in: bounds) : []
                    let jpeg = image ? try Pixels.jpeg(current) : nil
                    return (targets, jpeg, try earlier.map(Pixels.jpeg))
                }.value
                try Task.checkCancellation()
                return result
            }
            try await sleepMS(40)
        }
        throw DiveError("No screen frame arrived. Check your Screen Recording permission.")
    }

    func validate(_ targets: [Target]) throws {
        guard bounds == CGDisplayBounds(displayID), let original, let current = try inbox.read() else {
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
        inbox.clear()
        original = nil
        if let stream { stream.stopCapture(completionHandler: { _ in }) }
        stream = nil
    }
}
