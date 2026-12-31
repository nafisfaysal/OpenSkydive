import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

private final class CommandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class WindowController: NSObject, NSApplicationDelegate {
    private let session = Session()
    private let overlay = Overlay()
    private var statusItem: NSStatusItem!
    private var panel: CommandPanel!
    private var global: Any?
    private var monitoring: AnyCancellable?
    private var local: Any?
    private var holdKeyDown = false
    private var observers = Set<AnyCancellable>()
    private var lastEscape = -10.0
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var inspecting = false
    private var reviewRect: CGRect?
    private var annotationRect: CGRect?
    private var resizeRequest: CGSize?

    func applicationDidFinishLaunching(_ notification: Notification) {
        inspecting = CommandLine.arguments.contains("--practice-test")
        buildPanel()
        if inspecting {
            Task { await runPracticeTest() }
            return
        }
        installMenu()
        setShortcut()
        installMonitors()
        show()
    }

    private func buildPanel() {
        let w = CommandPanel(
            contentRect: CGRect(x: 0, y: 0, width: Theme.width, height: 220),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel = w
        overlay.panel = w
        if inspecting {
            let dark = CommandLine.arguments.contains("--dark")
            w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        }
        w.isFloatingPanel = true
        w.isReleasedWhenClosed = false
        w.isMovableByWindowBackground = true
        w.hidesOnDeactivate = false
        w.becomesKeyOnlyIfNeeded = false
        w.backgroundColor = .clear
        w.isOpaque = false
        w.hasShadow = true
        w.level = .statusBar
        w.title = "OpenSkydive"
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(
            rootView: PanelView(
                s: session, snapshot: inspecting && CommandLine.arguments.contains("--save-panels"),
                resize: { [weak self] size in
                    self?.scheduleResize(size)
                }))
        host.sizingOptions = []
        w.contentView = host
        session.hidePanel = { [weak self] in self?.hide() }
        session.releaseInput = { [weak self] in self?.yieldFocus() }
        session.changeShortcut = { [weak self] in self?.setShortcut() }
        session.display = { [weak self] in
            self?.panel.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
                ?? CGMainDisplayID()
        }
        session.preview = { [weak self] intent, scene in
            if let intent, let scene {
                self?.reviewRect = self?.targetRect(intent, scene)
                self?.avoid(intent, scene)
            } else {
                self?.reviewRect = nil
            }
            self?.overlay.preview(intent, scene)
        }
        session.annotate = { [weak self] intent, scene in
            guard let self else { return }
            self.annotationRect = self.targetRect(intent, scene)
            self.avoid(intent, scene)
            self.overlay.add(intent, scene, self.session.ink)
        }
        session.clearOverlay = { [weak self] in
            self?.annotationRect = nil
            self?.overlay.clear()
        }
        session.prepare = { [weak self] intent, scene in
            guard let self, self.panel.isVisible else { throw CancellationError() }
            self.yieldFocus()
            self.avoid(intent, scene)
            if let hit = self.targetRect(intent, scene), self.panel.frame.intersects(hit) {
                throw DiveError("Move the panel away from the target and try again.")
            }
        }
        if !inspecting { position() }
    }
    private func position() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let rect = screen?.visibleFrame else { return }
        panel.setFrameTopLeftPoint(NSPoint(x: (rect.midX - panel.frame.width / 2).rounded(), y: rect.maxY - 14))
    }
    private func scheduleResize(_ measured: CGSize) {
        let size = CGSize(width: ceil(measured.width), height: ceil(measured.height))
        guard size.width > 10, size.height > 10 else { return }
        let queued = resizeRequest != nil
        resizeRequest = size
        guard !queued else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let size = self.resizeRequest else { return }
            self.resizeRequest = nil
            guard self.panel.frame.size != size else { return }
            let frame = PanelFrame.resized(self.panel.frame, to: size, in: self.panel.screen?.visibleFrame)
            self.panel.setFrame(frame, display: true)
            self.panel.invalidateShadow()
            // A preview or mark may have been positioned while still compact.
            if let rect = self.reviewRect ?? self.annotationRect { self.avoid(rect) }
        }
    }
    private func targetRect(_ intent: Intent, _ scene: Scene) -> CGRect? {
        var rect = intent.start?.bounds
        if let end = intent.end { rect = rect?.union(end.bounds) ?? end.bounds }
        if intent.action == .scroll && rect == nil {
            rect = CGRect(x: scene.bounds.midX, y: scene.bounds.midY, width: 1, height: 1)
        }
        return rect.map { Overlay.cocoa($0).insetBy(dx: -18, dy: -18) }
    }
    private func avoid(_ intent: Intent, _ scene: Scene) {
        if let rect = targetRect(intent, scene) { avoid(rect) }
    }
    private func avoid(_ rect: CGRect) {
        guard panel.frame.intersects(rect), let area = panel.screen?.visibleFrame else { return }
        for y in [area.minY + 20, area.maxY - panel.frame.height - 20] {
            for x in [area.midX - panel.frame.width / 2, area.minX + 12, area.maxX - panel.frame.width - 12] {
                let frame = CGRect(origin: CGPoint(x: x, y: y), size: panel.frame.size)
                if !frame.intersects(rect) {
                    panel.setFrame(frame, display: true)
                    return
                }
            }
        }
    }
    private func yieldFocus() {
        guard panel.isVisible, panel.isKeyWindow else { return }
        // A nonactivating panel can still own the keyboard. Release its key
        // status before checking the frontmost app and targeting input.
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    @objc func show() {
        if !panel.isVisible { position() }
        session.refresh()
        panel.makeKeyAndOrderFront(nil)
        session.focusToken += 1
    }
    @objc func hide() {
        session.stop(silent: true)
        session.clear()
        session.cloudOK = false
        session.panelMode = .automatic
        session.drawer = .none
        session.message = ""
        panel.orderOut(nil)
    }
    @objc func toggle() { if panel.isVisible { hide() } else { show() } }
    @objc func settings() {
        session.stop(silent: true)
        session.drawer = .settings
        show()
    }
    @objc func stop() { session.stop() }
    @objc func quit() { NSApplication.shared.terminate(nil) }

    private func installMenu() {
        let menu = NSMenu()
        for (label, action) in [
            ("Show or hide OpenSkydive", #selector(toggle)), ("Stop", #selector(stop)),
            ("Settings…", #selector(settings)), ("Quit OpenSkydive", #selector(quit)),
        ] {
            let item = menu.addItem(withTitle: label, action: action, keyEquivalent: "")
            item.target = self
        }
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = Theme.mark
        status.button?.toolTip = "OpenSkydive"
        status.menu = menu
        statusItem = status
        let bar = NSMenu()
        let edit = NSMenu(title: "Edit")
        for (name, selector, key) in [
            ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
            ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        let item = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        item.submenu = edit
        bar.addItem(item)
        NSApp.mainMenu = bar
    }
    private func setShortcut() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(
                GetApplicationEventTarget(),
                { _, _, _ in
                    DispatchQueue.main.async { (NSApp.delegate as? WindowController)?.toggle() }
                    return noErr
                }, 1, &spec, nil, &handler)
        }
        let id = EventHotKeyID(signature: 0x4F53_4456, id: 1)
        let result = RegisterEventHotKey(
            session.shortcut.code, UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
        session.shortcutWorks = result == noErr && handler != nil
    }
    private func escape(_ event: NSEvent) -> Bool {
        guard panel.isVisible, event.type == .keyDown, event.keyCode == 53, !event.isARepeat else { return false }
        let now = event.timestamp
        if now - lastEscape < 1 {
            lastEscape = -10
            if session.active { session.stop() } else { hide() }
        } else {
            lastEscape = now
        }
        return true
    }
    private func watchForTakeover(_ active: Bool) {
        if let global {
            NSEvent.removeMonitor(global)
            self.global = nil
        }
        guard active else { return }
        var events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged,
        ]
        if AXIsProcessTrusted() { events.insert(.keyDown) }
        global = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            guard let self, self.panel.isVisible else { return }
            guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != MacDesktop.eventTag else { return }
            if self.escape(event) { return }
            if self.session.busy {
                if event.type == .mouseMoved && abs(event.deltaX) + abs(event.deltaY) < 1.5 { return }
                if self.session.pending != nil {
                    if event.type != .mouseMoved { self.session.stop() }
                } else {
                    self.session.takeover()
                }
            }
        }
    }

    private func installMonitors() {
        // Only watch for takeover while an actual desktop task or voice session is active.
        monitoring = session.$busy.combineLatest(session.$listening, session.$practice)
            .map { ($0 || $1) && !$2 }.removeDuplicates()
            .sink { [weak self] enabled in self?.watchForTakeover(enabled) }
        let workspace = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.publisher(for: event).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.session.stop(silent: true) }.store(in: &observers)
        }
        let center = NotificationCenter.default
        Publishers.Merge3(
            workspace.publisher(for: NSWorkspace.didActivateApplicationNotification),
            center.publisher(for: NSApplication.didChangeScreenParametersNotification),
            center.publisher(for: NSWindow.didChangeScreenNotification, object: panel)
        ).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.session.screenContextChanged() }.store(in: &observers)
        center.publisher(for: NSWindow.didResignKeyNotification, object: panel)
            .sink { [weak self] _ in
                guard let self, self.holdKeyDown else { return }
                self.holdKeyDown = false
                if self.session.holding { self.session.stop(silent: true) }
            }.store(in: &observers)
        local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.keyCode == kVK_ANSI_V && self.holdKeyDown {
                if event.type == .keyUp {
                    self.holdKeyDown = false
                    self.session.endHold()
                }
                return nil
            }
            guard event.type == .keyDown else { return event }
            if self.escape(event) { return nil }
            if self.panel.isKeyWindow, event.keyCode == kVK_ANSI_V, !event.isARepeat,
                event.modifierFlags.intersection([.command, .control, .option, .shift]) == [.control, .option]
            {
                self.holdKeyDown = true
                self.session.beginHold()
                return nil
            }
            if self.panel.isKeyWindow, event.keyCode == kVK_ANSI_M,
                event.modifierFlags.intersection(.deviceIndependentFlagsMask) == [.command, .shift]
            {
                if !event.isARepeat { self.session.togglePanelSize() }
                return nil
            }
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
                if event.keyCode == 12 {
                    self.quit()
                    return nil
                }
                if event.keyCode == 2 {
                    self.session.toggleVoice()
                    return nil
                }
                if event.keyCode == 43 {
                    self.settings()
                    return nil
                }
            }
            if self.session.busy && event.keyCode != 36 { self.session.takeover() }
            return event
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        session.stop(silent: true)
        Dexter.shared.shutdown()
        ModelProcess.qwen.shutdown()
        if let global { NSEvent.removeMonitor(global) }
        if let local { NSEvent.removeMonitor(local) }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }

    /// The smoke test renders only this app's own view, never the desktop.
    /// It uses no global monitor, remote provider, real screen or microphone.
    private func runPracticeTest() async {
        func capture(_ name: String) async throws {
            try await sleepMS(350)
            guard let view = panel.contentView else { throw DiveError("Missing panel.") }
            view.layoutSubtreeIfNeeded()
            let expected: CGSize? =
                switch name {
                case "orb": CGSize(width: 56, height: 56)
                case "compact-listening", "compact-thinking", "compact-working": CGSize(width: 282, height: 60)
                default: nil
                }
            let full = view.bounds.width == Theme.width && (130...650).contains(view.bounds.height)
            let matchesSize = expected.map { $0 == view.bounds.size } ?? full
            guard matchesSize, !panel.isVisible
            else { throw DiveError("Unexpected panel size or visibility for \(name).") }
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                throw DiveError("Could not render.")
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            if CommandLine.arguments.contains("--save-panels") {
                guard let data = rep.representation(using: .png, properties: [:]) else {
                    throw DiveError("Could not save practice image.")
                }
                try data.write(
                    to: URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                        name + ".png")
                )
            }
            print("Panel", name, view.bounds.size)
        }
        do {
            session.screenAccess = false
            session.inputAccess = false
            session.micAccess = false
            session.apiKey = ""
            try await capture("first-run")
            session.screenAccess = true
            try await capture("ready")
            guard NSImage(systemSymbolName: "arrow.down.right.and.arrow.up.left", accessibilityDescription: nil) != nil
            else { throw DiveError("Missing collapse symbol.") }
            session.togglePanelSize()
            try await capture("orb")
            session.togglePanelSize()
            session.prompt = "Circle the File menu"
            try await capture("typing")
            session.prompt = String(repeating: "Find the notes from this week and summarize each one. ", count: 6)
            try await capture("multiline")
            session.prompt = ""
            session.listening = true
            session.capture = true
            session.transcript = "Show me the Star"
            session.voice.meter.start()
            for (i, sample) in [
                0.002, 0.006, 0.012, 0.04, 0.026, 0.003, 0.012, 0.17, 0.08, 0.022, 0.063, 0.04, 0.02, 0.007, 0.003,
                0.005,
            ].enumerated() {
                session.voice.meter.record(Float(sample), at: Double(i))
            }
            try await capture("compact-listening")
            session.togglePanelSize()
            session.transcript = "Show me where to star this note"
            try await capture("listening")
            session.togglePanelSize()
            session.transcript = ""
            session.busy = true
            session.message = "Reading the screen"
            try await capture("compact-thinking")
            session.performingStep = true
            session.message = "Point to Star"
            try await capture("compact-working")
            session.capture = false
            session.stop(silent: true)
            session.message = ""
            session.panelMode = .automatic
            session.screenAccess = false
            session.drawer = .examples
            try await capture("examples")
            session.drawer = .none
            session.switchTarget()
            try await capture("practice")
            session.start(PracticeBoard.example)
            for _ in 0..<90 where session.busy { try await sleepMS(100) }
            guard session.board.title == "Sunday ideas", session.board.starred, !session.busy else {
                throw DiveError("Practice flow did not finish: \(session.message)")
            }
            try await capture("result")
            guard session.lastTiming?.steps.count == 3, session.lastTiming?.performed != nil else {
                throw DiveError("Practice timing was missing.")
            }
            session.drawer = .activity
            try await capture("timing")
            session.drawer = .none
            session.start("Circle Color")
            try await sleepMS(100)
            guard session.board.highlight?.start?.id == 3 else { throw DiveError("Practice annotation failed.") }
            try await capture("circle")
            session.start("Draw an arrow from Title to Star")
            for _ in 0..<90 where session.busy { try await sleepMS(30) }
            guard session.board.highlight?.action == .arrow, session.board.highlight?.end != nil else {
                throw DiveError("Practice arrow did not appear.")
            }
            try await capture("arrow")
            session.start("Wait then click Color")
            try await sleepMS(100)
            session.stop()
            try await sleepMS(1050)
            guard !session.board.blue else { throw DiveError("Cancelled action ran.") }
            if CommandLine.arguments.contains("--dexter-test") {
                guard Dexter.installed else { throw DiveError("Dexter not installed here.") }
                if CommandLine.arguments.contains("--qwen-test") {
                    session.tryLocalModels()
                } else {
                    session.useDexter = true
                    session.testDexter()
                }
                for _ in 0..<1500 where session.busy { try await sleepMS(100) }
                print("Dexter:", session.message)
                guard session.board.starred, !session.busy,
                    session.lastTiming?.steps.contains(where: { $0[.target] != nil }) == true,
                    session.lastTiming?.exactLabels == 0
                else { throw DiveError("Dexter did not hit Star.") }
                try await capture("dexter")
                session.useDexter = false
                session.engine = .device
            }
            session.switchTarget()
            session.drawer = .settings
            try await capture("settings")
            session.tab = .live
            try await capture("live")
            session.tab = .general
            try await capture("general")
            session.tab = .engine
            try await capture("model")
            for provider in Engine.allCases where provider.cloud {
                session.engine = provider
                guard !session.cloudOK, session.apiKey.isEmpty else { throw DiveError("Unexpected cloud settings.") }
                let previews: [Engine: String] = [
                    .openAI: "cloud", .trustedRouter: "trustedrouter", .openDesign: "opendesign",
                    .aiAPI: "aiapi-network",
                    .anthropic: "anthropic", .gemini: "gemini",
                ]
                guard let preview = previews[provider] else { throw DiveError("Missing cloud preview.") }
                try await capture(preview)
            }
            session.engine = .device
            session.drawer = .none
            session.busy = true
            session.pending = Approval(
                intent: Intent(
                    action: .type, text: "Sunday ideas", start: nil, end: nil, reason: "Enter the new heading."),
                app: "Practice note")
            session.togglePanelSize()
            guard !session.folded else { throw DiveError("Review was hidden.") }
            try await capture("approval")
            session.pending = Approval(
                intent: Intent(
                    action: .type, text: String(repeating: "Review this longer test sentence. ", count: 28),
                    start: nil, end: nil, reason: "Check the complete text."),
                app: "Practice note")
            try await capture("long-approval")
            print("Practice UI integration passed")
            exit(0)
        } catch {
            print(error.localizedDescription)
            exit(1)
        }
    }
}
