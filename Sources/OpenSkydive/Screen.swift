import AppKit
import CoreImage
import ScreenCaptureKit
import Vision

enum Pixels {
    static let maxTargets = 300
    static let maxLabelLength = 180

    /// Convert Vision's bottom-left normalized rectangles to Quartz display coordinates.
    static func quartz(_ v: CGRect, in b: CGRect) -> CGRect {
        CGRect(
            x: b.minX + v.minX * b.width, y: b.minY + (1 - v.maxY) * b.height,
            width: v.width * b.width, height: v.height * b.height)
    }

    static func read(
        _ image: CGImage, in bounds: CGRect, request ocr: VNRecognizeTextRequest = VNRecognizeTextRequest()
    ) throws -> [Target] {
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
                    id: result.count + 1, label: String(candidate.string.prefix(maxLabelLength)),
                    bounds: quartz(item.boundingBox, in: bounds)))
            if result.count >= maxTargets { break }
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
            let raw = info[.status] as? Int, let status = SCFrameStatus(rawValue: raw)
        else { return }
        // Only an idle frame explicitly means that the old pixels are current.
        if status == .idle { return }
        guard status == .complete, let pixel = sample.imageBuffer else {
            invalidateFrame()
            return
        }
        let image = CIImage(cvPixelBuffer: pixel)
        guard let cg = context.createCGImage(image, from: image.extent) else {
            invalidateFrame()
            return
        }
        lock.withLock {
            if !ended {
                let now = ProcessInfo.processInfo.systemUptime
                previous = now - arrival < 0.4 ? frame : nil
                frame = cg
                arrival = now
            }
        }
    }
    private func invalidateFrame() {
        lock.withLock {
            frame = nil
            previous = nil
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock {
            self.error = error
            frame = nil
            previous = nil
        }
    }
    /// Snapshot the pair together, even if a newer frame arrives while OCR is running.
    func read() throws -> DisplayFrame? {
        try lock.withLock {
            if ended { throw CancellationError() }
            if let error { throw error }
            guard let frame else { return nil }
            let recent = ProcessInfo.processInfo.systemUptime - arrival < 0.4
            return DisplayFrame(current: frame, previous: recent ? previous : nil)
        }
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
final class ScreenSource: DisplaySource {
    let displayID: CGDirectDisplayID
    let bounds: CGRect
    private let inbox = FrameInbox()
    private var stream: SCStream?
    private let pixelSize: CGSize
    private var starting = false
    var current: Bool {
        CGDisplayIsActive(displayID) != 0 && CGDisplayBounds(displayID) == bounds
            && Self.pixels(displayID) == pixelSize
    }

    private static func pixels(_ id: CGDirectDisplayID) -> CGSize {
        guard let mode = CGDisplayCopyDisplayMode(id) else { return .zero }
        return CGSize(width: mode.pixelWidth, height: mode.pixelHeight)
    }
    private let queue = DispatchQueue(label: "org.openskydive.frames", qos: .userInitiated)
    init(displayID: CGDirectDisplayID) {
        self.displayID = displayID
        self.bounds = CGDisplayBounds(displayID)
        self.pixelSize = Self.pixels(displayID)
    }

    func start() async throws {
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
        starting = true
        defer { starting = false }
        do {
            try await stream.startCapture()
        } catch {
            self.stream = nil
            try? await stream.stopCapture()
            throw error
        }
        // close() may have run while ScreenCaptureKit was starting. Stop the
        // actual stream once it exists, even after its owner has gone away.
        if self.stream !== stream || Task.isCancelled {
            self.stream = nil
            try? await stream.stopCapture()
            throw CancellationError()
        }
    }

    func read() throws -> DisplayFrame? { try inbox.read() }

    func close() {
        inbox.clear()
        if !starting, let stream { stream.stopCapture(completionHandler: { _ in }) }
        stream = nil
    }
}
