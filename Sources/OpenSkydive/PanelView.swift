import SwiftUI

struct GlyphButton: View {
    let icon: String
    let label: String
    var active = false
    var action: () -> Void
    @State private var hovered = false
    init(_ icon: String, _ label: String, active: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.active = active
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium))
                .foregroundStyle(active ? Theme.mint : (hovered ? .white : Theme.dim))
                .frame(width: 28, height: 28)
                .background(active ? Theme.mint.opacity(0.12) : .white.opacity(hovered ? 0.1 : 0), in: Circle())
                .contentShape(Circle())
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(label).accessibilityLabel(label)
    }
}
struct Pill: ButtonStyle {
    var primary = false
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .foregroundStyle(primary ? Theme.ink : (danger ? Theme.red : .white))
            .background(primary ? Theme.mint : (danger ? Theme.red.opacity(0.12) : Theme.well), in: Capsule())
            .opacity(configuration.isPressed ? 0.62 : 1)
    }
}

struct PanelView: View {
    @ObservedObject var s: Session
    var resize: (CGFloat) -> Void = { _ in }
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 13) {
            header
            if s.drawer == .settings {
                Preferences(s: s)
            } else if s.drawer == .activity {
                history
            } else if s.drawer == .examples {
                examples
            } else {
                if s.practice { practice }
                if let pending = s.pending {
                    approval(pending)
                } else if !s.message.isEmpty || !s.transcript.isEmpty {
                    result
                } else if !s.practice && !s.screenAccess && !s.inputAccess && !s.active {
                    welcome
                }
                if !s.active && s.message.isEmpty && !s.practice && s.engine == .device && !s.useDexter
                    && ModelProcess.qwen.installed && Dexter.installed
                {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Qwen + Dexter").font(.system(size: 13, weight: .semibold))
                            Text("Use this project’s local Python models").font(Theme.detail).foregroundStyle(
                                Theme.dim)
                        }
                        Spacer()
                        Button("Try on note") { s.tryLocalModels() }.buttonStyle(Pill())
                            .help(
                                "Use the installed Qwen planner and Dexter to star a practice note. Only run a trusted project runtime."
                            )
                    }.padding(.horizontal, 5)
                }
                composer
                controls
            }
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 16)
        .frame(width: 500)
        .background(
            LinearGradient(
                colors: [Theme.slate, Theme.ink],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 23, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(.white.opacity(0.16)))
        .foregroundStyle(.white).font(Theme.body).tint(Theme.mint)
        .environment(\.colorScheme, .dark)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            GeometryReader { proxy in
                Color.clear.onAppear { resize(proxy.size.height) }
                    .onChange(of: proxy.size.height) { _, height in resize(height) }
            }
        )
        .onChange(of: s.focusToken) { _, _ in focused = true }
        .onChange(of: s.busy) { _, busy in if busy { focused = false } }
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(nsImage: Theme.mark).resizable().scaledToFit()
                .frame(width: 25, height: 25).foregroundStyle(Theme.mint).accessibilityHidden(true)
            Text("OpenSkydive").font(Theme.wordmark).tracking(-0.2)
            HStack(spacing: 5) {
                if s.busy && s.pending == nil && !s.listening && !s.capture {
                    ProgressView().controlSize(.mini)
                } else {
                    Circle().fill(s.listening || s.capture || s.liveScreen || s.startingVoice ? Theme.red : Theme.mint)
                        .frame(
                            width: 6, height: 6)
                }
                Text(s.status).font(Theme.detail).lineLimit(1).help(s.listening ? s.voice.backendName : s.status)
            }.foregroundStyle(Theme.dim).padding(.leading, 4)
            Spacer(minLength: 0)
            if s.active {
                Button {
                    s.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(Pill(danger: true)).help("Stop the task and microphone · Esc twice")
            } else {
                GlyphButton("clock.arrow.circlepath", "Activity", active: s.drawer == .activity) { s.show(.activity) }
                GlyphButton("slider.horizontal.3", "Settings", active: s.drawer == .settings) { s.show(.settings) }
            }
            GlyphButton("xmark", s.drawer == .none ? "Hide OpenSkydive" : "Back to command bar") {
                if s.drawer == .none { s.hidePanel() } else { s.drawer = .none }
            }
        }.frame(height: 30)
    }
    private var welcome: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Try a command").font(Theme.heading)
                Text("Practice safely on a sample note, or set up your Mac.")
                    .foregroundStyle(Theme.dim).font(Theme.detail).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Practice") { s.switchTarget() }.buttonStyle(Pill())
            Button("Set up Mac") {
                s.tab = .access
                s.show(.settings)
            }.buttonStyle(Pill(primary: true))
        }.padding(14).background(Theme.well, in: RoundedRectangle(cornerRadius: 14))
    }
    private var practice: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Practice note", systemImage: "graduationcap")
                Text("No Mac input").foregroundStyle(Theme.dim)
                Spacer()
                Button("Reset") {
                    s.board.reset()
                    s.clear()
                    s.message = ""
                }.buttonStyle(.plain).foregroundStyle(Theme.mint)
                    .disabled(s.busy)
                Button("Use Mac") { s.switchTarget() }.buttonStyle(Pill()).disabled(s.busy)
            }.font(Theme.control)
            PracticeCanvas(board: s.board).disabled(s.busy)
            if !s.busy && s.message.isEmpty {
                Button {
                    s.start(PracticeBoard.example)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.circle.fill")
                        Text(PracticeBoard.example).lineLimit(1)
                        Spacer()
                    }.foregroundStyle(Theme.mint).font(Theme.control)
                }.buttonStyle(.plain)
            }
        }
    }
    private func approval(_ approval: Approval) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Check this action", systemImage: "hand.raised.fill").fontWeight(.semibold)
                Spacer()
                Text(approval.app).foregroundStyle(Theme.dim).lineLimit(1)
            }
            ScrollView {
                Text(approval.intent.summary).font(.system(size: 14, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }.frame(maxHeight: 95).scrollBounceBehavior(.basedOnSize)
            if !approval.intent.reason.isEmpty {
                Text(approval.intent.reason).foregroundStyle(Theme.dim).lineLimit(3)
            }
            HStack {
                Text("Verify the target and effect.").foregroundStyle(Theme.dim).font(Theme.detail)
                Spacer()
                Button("Cancel") { s.stop() }.buttonStyle(Pill())
                Button("Allow once") { s.approve(approval.id) }.buttonStyle(Pill(primary: true))
            }
        }.padding(13).background(Theme.well, in: RoundedRectangle(cornerRadius: 14))
    }
    private var result: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(
                systemName: !s.transcript.isEmpty
                    ? "waveform"
                    : (s.error ? "exclamationmark.triangle" : (s.busy ? "arrow.forward.circle" : "text.bubble"))
            )
            .foregroundStyle(s.error ? Theme.red : Theme.mint)
            let value = s.transcript.isEmpty ? s.message : s.transcript
            ViewThatFits(in: .vertical) {
                Text(value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                ScrollView { Text(value).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(height: 116)
            }.frame(maxWidth: .infinity, alignment: .leading).frame(maxHeight: 120)
            if s.canResume {
                Button("Resume") { s.resume() }.buttonStyle(Pill(primary: true))
            } else if !s.busy && s.transcript.isEmpty {
                Button {
                    s.message = ""
                    s.error = false
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.dim)
                }
                .buttonStyle(.plain).accessibilityLabel("Dismiss message")
            }
        }.font(Theme.body).padding(.horizontal, 4)
    }
    private var composer: some View {
        HStack(spacing: 9) {
            TextField(
                s.busy ? "Change direction…" : (s.listening ? "Listening… or type here" : "What would you like to do?"),
                text: $s.prompt
            )
            .font(.system(size: 16)).textFieldStyle(.plain).focused($focused)
            .onSubmit {
                focused = false
                s.submit()
            }
            .accessibilityLabel("Instruction")
            GlyphButton(
                s.listening || s.startingVoice ? "waveform" : "mic.fill", "Toggle mic · ⌘D     Hold to talk · ⌃⌥V",
                active: s.listening || s.startingVoice
            ) {
                focused = false
                s.toggleVoice()
            }.keyboardShortcut("d", modifiers: .command)
            Button {
                focused = false
                s.submit()
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.ink).frame(width: 33, height: 33)
                    .background(Theme.mint, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Send instruction").disabled(s.prompt.trimmed.isEmpty)
                .opacity(s.prompt.trimmed.isEmpty ? 0.64 : 1)
        }.padding(.leading, 15).padding(.trailing, 9).frame(height: 53)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(focused ? Theme.mint.opacity(0.7) : Theme.line))
    }
    private var controls: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(Mode.allCases, id: \.self) { mode in
                    Button {
                        s.mode = mode
                    } label: {
                        Text(mode.rawValue).font(Theme.control)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .foregroundStyle(s.mode == mode ? Theme.mint : Theme.dim)
                            .background(s.mode == mode ? Theme.mint.opacity(0.13) : Color.clear, in: Capsule())
                            .contentShape(Capsule())
                    }.buttonStyle(.plain).disabled(s.busy).help(
                        mode == .guide
                            ? "Only explain and mark the screen"
                            : (mode == .review
                                ? "Approve each desktop action" : "Allow basic navigation. Review clicks and typing."))
                }
            }.padding(2).background(.black.opacity(0.15), in: Capsule())
            Spacer()
            if s.marks {
                Button("Clear marks") { s.clear() }.buttonStyle(.plain).foregroundStyle(Theme.mint)
            } else if s.active {
                Text("Esc twice to stop").foregroundStyle(Theme.dim)
            } else {
                if s.practice || (!s.screenAccess && !s.inputAccess && s.message.isEmpty) {
                    Text(s.shortcut.rawValue).font(Theme.shortcut).foregroundStyle(Theme.dim).help(
                        "Show or hide the command bar")
                } else {
                    Button {
                        s.switchTarget()
                    } label: {
                        Label("Practice", systemImage: "graduationcap").foregroundStyle(Theme.dim)
                    }.buttonStyle(.plain)
                }
                GlyphButton("questionmark.circle", "Examples and shortcuts") { s.show(.examples) }
            }
        }.font(Theme.detail).frame(height: 28)
    }
    private var history: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Session activity").fontWeight(.semibold)
                Spacer()
                Button("Clear session") {
                    s.resetConversation()
                    s.drawer = .none
                }.buttonStyle(Pill())
            }
            if s.activity.isEmpty {
                Text("Requests and steps will appear here.").foregroundStyle(Theme.dim).padding()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        if let timing = s.lastTiming {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(
                                    timing.practice ? "Latest timing · Practice" : "Latest timing · Mac",
                                    systemImage: "timer"
                                ).foregroundStyle(Theme.mint).font(Theme.control)
                                Text(timing.lines.joined(separator: "\n"))
                                    .monospacedDigit().textSelection(.enabled).lineSpacing(3)
                                if let interruption = s.lastInterruption {
                                    Text("Last interruption → cancelled   " + LatencyReport.ms(interruption))
                                        .monospacedDigit()
                                }
                                Text("Dispatch starts an action. The app may update later.").foregroundStyle(Theme.dim)
                            }.font(Theme.detail).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12).background(Theme.well, in: RoundedRectangle(cornerRadius: 12))
                        }
                        ForEach(s.activity.reversed()) { row in
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: row.symbol).foregroundStyle(Theme.mint).frame(width: 18)
                                Text(row.value).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }.padding(4)
                }.frame(height: 245)
            }
        }
    }
    private var examples: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose a starting point").font(Theme.heading)
            ForEach(
                s.practice
                    ? [PracticeBoard.example, "Circle Color", "Click Star", "Click Title then type \"New idea\""]
                    : [
                        "Circle File", "Open TextEdit then press command+n", "Press command+f then type \"budget\"",
                        "Explain what’s on my screen", "Scroll down",
                    ], id: \.self
            ) { value in
                Button {
                    s.example(value)
                } label: {
                    HStack {
                        Text(value)
                        Spacer()
                        Image(systemName: "arrow.up.left").foregroundStyle(Theme.mint)
                    }
                    .padding(10).background(Theme.well, in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
            }
            Text(
                "Guide draws or explains. Review asks before every input. Assist allows basic navigation. Use “then” to chain commands and quotes for literal text."
            )
            .fixedSize(horizontal: false, vertical: true).foregroundStyle(Theme.dim)
            Text("\(s.shortcut.rawValue)  Panel    ·    ⌘D  Mic    ·    ⌃⌥V  Hold to talk    ·    Esc twice  Stop")
                .font(
                    .system(size: 12, weight: .medium))
        }.padding(.vertical, 4)
    }
}
