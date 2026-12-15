import AppKit
import ApplicationServices

enum Focus {
    static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success else { return nil }
        return result
    }
    static func element(_ app: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = self.attribute(app, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }
    static func inspect(_ pid: pid_t) throws -> (AXUIElement?, AXUIElement?) {
        guard AXIsProcessTrusted() else { return (nil, nil) }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.18)
        let field = element(app, kAXFocusedUIElementAttribute)
        if let field, let role = attribute(field, kAXSubroleAttribute) as? String, role == kAXSecureTextFieldSubrole {
            throw DiveError("A protected field is focused. Handle it manually, then try again.")
        }
        return (element(app, kAXFocusedWindowAttribute), field)
    }
    static func ensureSame(_ before: AXUIElement?, _ now: AXUIElement?) throws {
        if let before, now.map({ CFEqual(before, $0) }) != true {
            throw DiveError("Focus changed. Check the target and try again.")
        }
    }
}

@MainActor
final class MacDesktop: Desktop {
    let practice = false
    static let eventTag: Int64 = 0x4F53_4449_5645
    let feed: ScreenFeed
    private let ownsFeed: Bool
    private var original: CGImage?
    private var capturedPID: pid_t?
    private var closed = false
    private var window: AXUIElement?
    private var field: AXUIElement?
    private var serial: UInt64 = 0
    var mark: (Intent, Scene) -> Void
    var prepare: (Intent, Scene) throws -> Void
    var streaming: () -> Void
    private lazy var source = CGEventSource(stateID: .privateState)

    init(
        display: CGDirectDisplayID, mark: @escaping (Intent, Scene) -> Void,
        prepare: @escaping (Intent, Scene) throws -> Void, streaming: @escaping () -> Void,
        session: DisplaySession? = nil
    ) {
        self.ownsFeed = session == nil
        self.feed = session?.sharedFeed(display: display) ?? ScreenFeed(displayID: display)
        self.mark = mark
        self.prepare = prepare
        self.streaming = streaming
    }

    func observe(labels: Bool, image: Bool) async throws -> Scene {
        guard !closed else { throw CancellationError() }
        original = nil
        capturedPID = nil
        guard let app = NSWorkspace.shared.frontmostApplication else {
            throw DiveError("Select the app you want to work in.")
        }
        serial += 1
        var scene = Scene(
            app: app.localizedName ?? "App", bundle: app.bundleIdentifier ?? "", pid: app.processIdentifier,
            bounds: feed.bounds, targets: [], serial: serial)
        try Safety.check(scene)
        (window, field) = try Focus.inspect(scene.pid)
        if labels || image {
            streaming()
            let observation = try await feed.capture(labels: labels, image: image, requireLatest: !ownsFeed)
            try validate(scene)
            original = observation.original
            capturedPID = scene.pid
            scene.targets = observation.targets
            scene.allowsRoleLookup = true
            scene.jpeg = observation.jpeg
            scene.previous = observation.previous
            scene.cursor = CGEvent(source: nil)?.location
        }
        return scene
    }

    /// Only a still-open draft for the identical live observation can be
    /// considered. Normal focus, target and review checks still apply.
    func matches(_ other: MacDesktop) -> Bool {
        func same(_ a: AXUIElement?, _ b: AXUIElement?) -> Bool {
            guard let a, let b else { return a == nil && b == nil }
            return CFEqual(a, b)
        }
        guard !closed, !other.closed, feed === other.feed,
            let original, original === other.original,
            let capturedPID, capturedPID == other.capturedPID
        else { return false }
        return same(window, other.window) && same(field, other.field) && feed.latestIs(original)
    }

    private func validate(_ scene: Scene) throws {
        try Task.checkCancellation()
        guard !closed, scene.serial == serial, feed.current,
            NSWorkspace.shared.frontmostApplication?.processIdentifier == scene.pid
        else {
            throw DiveError("The active app or display changed. Run the request again.")
        }
    }
    private func post(_ event: CGEvent?, to pid: pid_t? = nil) throws {
        guard let event else { throw DiveError("macOS couldn’t create the requested input.") }
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventTag)
        if let pid { event.postToPid(pid) } else { event.post(tap: .cghidEventTap) }
    }
    private func mouse(_ type: CGEventType, _ p: CGPoint, count: Int = 1, right: Bool = false) throws {
        let event = CGEvent(
            mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: right ? .right : .left)
        event?.setIntegerValueField(.mouseEventClickState, value: Int64(count))
        try post(event)
    }
    private func travel(from a: CGPoint, to b: CGPoint, drag: Bool, scene: Scene, pace: Pace) async throws {
        let steps = max(3, pace.motion / 15)
        for i in 1...steps {
            try validate(scene)
            let t = CGFloat(i) / CGFloat(steps)
            let f = t * t * (3 - 2 * t)
            let p = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
            try mouse(drag ? .leftMouseDragged : .mouseMoved, p, count: 0)
            try await sleepMS(15)
        }
    }
    private func button(_ intent: Intent, scene: Scene, pace: Pace) async throws {
        guard let p = intent.focus else { throw DiveError("A pointer target is required.") }
        try await travel(from: CGEvent(source: nil)?.location ?? p, to: p, drag: false, scene: scene, pace: pace)
        try validate(scene)
        if intent.action == .move { return }
        try feed.validate([intent.start, intent.end].compactMap { $0 }, original: original)
        if intent.action == .drag, let end = intent.end {
            try mouse(.leftMouseDown, p)
            defer { try? mouse(.leftMouseUp, CGEvent(source: nil)?.location ?? p) }
            try await travel(from: p, to: end.center, drag: true, scene: scene, pace: pace)
            return
        }
        let right = intent.action == .rightClick
        for count in 1...(intent.action == .doubleClick ? 2 : 1) {
            try validate(scene)
            try mouse(right ? .rightMouseDown : .leftMouseDown, p, count: count, right: right)
            try mouse(right ? .rightMouseUp : .leftMouseUp, p, count: count, right: right)
            if count == 1 && intent.action == .doubleClick { try await sleepMS(65) }
        }
    }
    private func key(_ chord: Chord, pid: pid_t) throws {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: chord.code, keyDown: down)
            event?.flags = chord.flags
            try post(event, to: pid)
        }
    }
    private func type(_ text: String, scene: Scene, pace: Pace) async throws {
        // Unicode events keep the user's pasteboard intact. Never split a grapheme.
        let chunks = try Self.chunks(text)
        for chunk in chunks {
            try validate(scene)
            let (now, focused) = try Focus.inspect(scene.pid)
            try Focus.ensureSame(window, now)
            try Focus.ensureSame(field, focused)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                event?.flags = []
                chunk.withUnsafeBufferPointer {
                    event?.keyboardSetUnicodeString(stringLength: $0.count, unicodeString: $0.baseAddress)
                }
                try post(event, to: scene.pid)
            }
            try await sleepMS(max(8, pace.motion / 10))
        }
    }
    nonisolated static func chunks(_ text: String) throws -> [[UInt16]] {
        var result = [[UInt16]]()
        var chunk = [UInt16]()
        for character in text {
            let units = Array(String(character).utf16)
            guard units.count <= 20 else { throw DiveError("One character is too long to type safely.") }
            if chunk.count + units.count > 20 {
                result.append(chunk)
                chunk = []
            }
            chunk += units
        }
        if !chunk.isEmpty { result.append(chunk) }
        return result
    }
    private func launch(_ name: String) async throws {
        try Safety.validateApp(name)
        let manager = FileManager.default
        let paths = [
            "/Applications", "/System/Applications", "/System/Applications/Utilities", "/System/Library/CoreServices",
            manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path,
        ]
        var url: URL?
        for path in paths {
            let directory = URL(fileURLWithPath: path, isDirectory: true)
            let contents =
                (try? manager.contentsOfDirectory(
                    at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
            url = contents.first {
                $0.pathExtension == "app"
                    && $0.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
            }
            if url != nil { break }
        }
        guard let url, let bundle = Bundle(url: url)?.bundleIdentifier, !Safety.restricted(bundle) else {
            throw DiveError("I couldn’t open “\(name)”. Use its exact name in Applications.")
        }
        try Task.checkCancellation()
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.promptsUserIfNeeded = false
        let opened = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
        for _ in 0..<45 {
            try Task.checkCancellation()
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == opened.processIdentifier { return }
            try await sleepMS(75)
        }
        throw DiveError("The requested app did not come to the front. I stopped.")
    }

    func perform(_ intent: Intent, on scene: Scene, pace: Pace) async throws {
        try validate(scene)
        if intent.action.marker {
            mark(intent, scene)
            return
        }
        guard intent.action.input else { throw DiveError("Unknown desktop operation.") }
        try prepare(intent, scene)
        try validate(scene)
        if intent.action == .open {
            try await launch(intent.text)
            return
        }
        guard AXIsProcessTrusted() else {
            throw DiveError("Enable Accessibility in Settings so OpenSkydive can operate the Mac.")
        }
        let (now, focused) = try Focus.inspect(scene.pid)
        try Focus.ensureSame(window, now)
        if intent.action == .key || intent.action == .type { try Focus.ensureSame(field, focused) }
        let targets = [intent.start, intent.end].compactMap { $0 }
        if !targets.isEmpty { try feed.validate(targets, original: original) }
        try validate(scene)
        switch intent.action {
        case .click, .doubleClick, .rightClick, .move, .drag: try await button(intent, scene: scene, pace: pace)
        case .type: try await type(intent.text, scene: scene, pace: pace)
        case .key: try key(Chord(intent.text), pid: scene.pid)
        case .scroll:
            let direction = intent.text.lowercased()
            let v: Int32 = direction == "up" ? 420 : direction == "down" ? -420 : 0
            let h: Int32 = direction == "left" ? 420 : direction == "right" ? -420 : 0
            let event = CGEvent(
                scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: v, wheel2: h, wheel3: 0)
            event?.location = intent.focus ?? CGPoint(x: scene.bounds.midX, y: scene.bounds.midY)
            try post(event, to: scene.pid)
        default: throw DiveError("Unsupported input.")
        }
    }

    func close() {
        closed = true
        serial += 1
        original = nil
        capturedPID = nil
        window = nil
        field = nil
        if ownsFeed { feed.close() }
    }
}
