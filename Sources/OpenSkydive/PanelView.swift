import SwiftUI

struct PanelView: View {
    @ObservedObject var s: Session
    var snapshot = false
    var resize: (CGSize) -> Void = { _ in }
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var appearance
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if s.folded {
                CanopyControl(s: s, snapshot: snapshot)
            } else {
                fullPanel
            }
        }
        .font(Theme.body)
        .tint(Theme.accent)
        .fixedSize(horizontal: true, vertical: true)
        .onGeometryChange(for: CGSize.self) {
            $0.size
        } action: {
            resize($0)
        }
        .onChange(of: s.focusToken) { _, _ in focused = s.drawer == .none && !s.folded }
        .onChange(of: s.busy) { _, busy in if busy { focused = false } }
        .onChange(of: s.drawer) { _, drawer in focused = drawer == .none && !s.active }
    }

    private var fullPanel: some View {
        VStack(spacing: 14) {
            header
            switch s.drawer {
            case .settings: Preferences(s: s)
            case .activity: SessionHistory(s: s)
            case .examples: Examples(s: s)
            case .none: workspace
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(width: Theme.width)
        .background {
            // A hint of the Canopy color follows the mark in both appearances.
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [Theme.mint.opacity(appearance == .dark ? 0.095 : 0.16), .clear],
                        center: .topLeading, startRadius: 0, endRadius: 230))
        }
        .modifier(PanelSurface(snapshot: snapshot))
    }

    private var title: String {
        switch s.drawer {
        case .none: return "OpenSkydive"
        case .settings: return "Settings"
        case .activity: return "Activity"
        case .examples: return "Examples & shortcuts"
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            if s.drawer == .none {
                if s.active {
                    CanopyOrb(meter: s.voice.meter, phase: s.phase).frame(width: 32, height: 32)
                } else {
                    Image(nsImage: Theme.canopy)
                        .resizable().interpolation(.high).scaledToFit()
                        .frame(width: 32, height: 32)
                        .overlay {
                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [.white.opacity(0.16), .clear, .clear],
                                        startPoint: .top, endPoint: .bottom))
                        }
                        .shadow(color: .black.opacity(0.13), radius: 2, y: 1)
                        .accessibilityHidden(true)
                }
            } else {
                GlyphButton("chevron.left", "Back to OpenSkydive") { s.drawer = .none }
            }
            Text(title).font(Theme.wordmark).tracking(-0.25).padding(.leading, 9)
            if s.drawer == .none && (s.pending == nil || s.listening || s.capture || s.liveScreen) {
                status.padding(.leading, 12)
            }
            Spacer(minLength: 4)
            if s.active {
                Button {
                    s.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(Pill(danger: true)).help("Stop the task and microphone · Esc twice")
                .padding(.trailing, 6)
            } else if s.drawer == .none {
                GlyphButton("clock.arrow.circlepath", "Activity") { s.show(.activity) }
                GlyphButton("slider.horizontal.3", "Settings · ⌘,") { s.show(.settings) }
                Divider().frame(height: 15).padding(.horizontal, 6)
            }
            if s.canFold {
                GlyphButton("arrow.down.right.and.arrow.up.left", "Collapse to Canopy · ⇧⌘M") {
                    focused = false
                    s.togglePanelSize()
                }
            }
            GlyphButton("xmark", "Hide OpenSkydive") { s.hidePanel() }
        }
        .frame(height: 32)
    }

    private var status: some View {
        let recording = s.listening || s.startingVoice || s.capture || s.liveScreen
        return HStack(spacing: 6) {
            if recording {
                Image(systemName: s.listening || s.startingVoice ? "mic.fill" : "display")
                    .font(.system(size: 12, weight: .medium))
            } else if s.busy && s.pending == nil {
                ProgressView().controlSize(.mini)
            } else {
                Circle().fill(Theme.accent).frame(width: 6, height: 6)
            }
            Text(s.status).font(Theme.control).lineLimit(1).minimumScaleFactor(0.9)
        }
        .foregroundStyle(recording ? Theme.red : Theme.dim)
        .accessibilityElement(children: .ignore).accessibilityLabel(s.status)
        .help(s.listening ? s.voice.backendName : s.status)
    }

    @ViewBuilder private var workspace: some View {
        if s.practice { practice }
        if let pending = s.pending {
            ReviewCard(s: s, approval: pending).id(pending.id)
        } else if !s.message.isEmpty || !s.transcript.isEmpty {
            result
        }
        composer
        controls
        if !s.practice && !s.screenAccess && !s.inputAccess && !s.active && s.message.isEmpty && s.prompt.isEmpty {
            Divider()
            HStack(spacing: 11) {
                Image(systemName: "desktopcomputer").font(.system(size: 20)).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Control apps on your Mac").font(.system(size: 13, weight: .semibold))
                    Text("Choose which permissions to grant.").font(Theme.detail).foregroundStyle(Theme.dim)
                }
                Spacer()
                Button("Set up Mac") {
                    s.tab = .access
                    s.show(.settings)
                }.buttonStyle(Pill())
            }.padding(.horizontal, 4)
        }
    }

    private var listeningPrompt: String {
        s.requireCanopy && !s.holding ? "Say “Canopy…”" : "Listening…"
    }

    private var composer: some View {
        let input = !s.prompt.trimmed.isEmpty
        let live = s.listening || s.startingVoice
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 10) {
            TextField(
                "", text: $s.prompt,
                prompt: Text(s.busy ? "Change direction…" : (live ? listeningPrompt : "What would you like to do?"))
                    .foregroundColor(contrast == .increased ? Color.primary : Theme.dim), axis: .vertical
            )
            .font(.system(size: 18)).lineLimit(1...4).textFieldStyle(.plain)
            .focused($focused)
            .onSubmit { send() }
            .onKeyPress(.return, phases: .down) { key in
                guard key.modifiers.isEmpty else { return .ignored }
                send()
                return .handled
            }
            .accessibilityLabel("Instruction")
            if s.listening && !input {
                VoiceWaveform(meter: s.voice.meter)
            } else if !input && !s.active {
                ShortcutKey("⌘D").accessibilityHidden(true)
            }
            Button {
                focused = false
                s.toggleVoice()
            } label: {
                Image(systemName: live ? "mic.slash.fill" : "waveform")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(live ? Theme.red : (input ? Theme.dim : Theme.onKey))
                    .frame(width: 40, height: 40)
                    .background { RoundControl(primary: !input && !live, recording: live) }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Toggle mic · ⌘D     Hold to talk · ⌃⌥V")
            .accessibilityLabel(live ? "Mute microphone" : "Start listening")
            .keyboardShortcut("d", modifiers: .command)
            if input {
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.onKey).frame(width: 40, height: 40)
                        .background { RoundControl(primary: true) }.contentShape(Circle())
                }.buttonStyle(.plain).accessibilityLabel("Send instruction")
                    .help("Send instruction · Return")
                    .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
            }
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 10)
        .background(Theme.inset.opacity(appearance == .dark ? 0.37 : 0.62), in: shape)
        .overlay {
            shape.strokeBorder(
                focused
                    ? Theme.accent.opacity(contrast == .increased ? 1 : 0.62)
                    : (contrast == .increased ? Theme.dim : Theme.line),
                lineWidth: contrast == .increased ? 1.5 : 1
            ).allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.20), value: input)
    }

    private func send() {
        guard !s.prompt.trimmed.isEmpty else { return }
        focused = false
        s.submit()
    }

    private var controls: some View {
        HStack(spacing: 6) {
            ModeControl(selection: $s.mode).disabled(s.busy)
            Spacer(minLength: 0)
            if s.marks {
                Button("Clear marks") { s.clear() }.buttonStyle(Pill())
            } else if s.active {
                Text(s.holding ? "Release V to finish" : "Esc twice to stop")
                    .font(Theme.detail).foregroundStyle(Theme.dim)
            } else {
                if !s.practice {
                    Button {
                        s.switchTarget()
                    } label: {
                        Label("Practice", systemImage: "graduationcap").font(Theme.control)
                    }.buttonStyle(.plain).help("Try a sample note without controlling your Mac")
                } else {
                    Text(s.shortcut.rawValue).font(Theme.shortcut).foregroundStyle(Theme.dim).help("Show or hide")
                }
                GlyphButton("questionmark.circle", "Examples and shortcuts") { s.show(.examples) }
            }
        }
    }

    private var practice: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Label("Practice note", systemImage: "graduationcap").fontWeight(.semibold)
                Text("No Mac input").foregroundStyle(Theme.dim)
                Spacer()
                Button("Reset") {
                    s.board.reset()
                    s.clear()
                    s.message = ""
                }.buttonStyle(.plain).foregroundStyle(Theme.accent).disabled(s.busy)
                Button("Use Mac") { s.switchTarget() }.buttonStyle(Pill()).disabled(s.busy)
            }.font(Theme.control)
            PracticeCanvas(board: s.board).disabled(s.busy)
            if !s.active && s.message.isEmpty {
                Button {
                    s.start(PracticeBoard.example)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "play.circle.fill").font(.system(size: 16))
                        Text(PracticeBoard.example).lineLimit(1)
                        Spacer()
                    }.foregroundStyle(Theme.accent).font(Theme.control)
                }.buttonStyle(.plain)
                if ModelProcess.qwen.installed && Dexter.installed {
                    HStack {
                        Text("Qwen + Dexter").fontWeight(.medium)
                        Text("Local MLX models").font(Theme.detail).foregroundStyle(Theme.dim)
                        Spacer()
                        Button("Try on note") { s.tryLocalModels() }
                            .buttonStyle(Pill()).help(
                                "Run the installed Python models. Only use a trusted installation.")
                    }
                }
            }
        }
    }

    private var result: some View {
        let talking = !s.transcript.isEmpty
        let value = talking ? s.transcript : s.message
        return HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(
                systemName: talking
                    ? "quote.opening"
                    : (s.error ? "exclamationmark.triangle.fill" : (s.busy ? "arrow.forward.circle" : "text.bubble"))
            )
            .foregroundStyle(s.error && !talking ? Theme.red : Theme.accent)
            .accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                Text(value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                ScrollView { Text(value).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(height: 116)
            }.frame(maxWidth: .infinity, alignment: .leading).frame(maxHeight: 120)
            if s.canResume {
                Button("Resume") { s.resume() }.buttonStyle(Pill(primary: true))
            } else if !s.busy && !talking {
                Button {
                    s.message = ""
                    s.error = false
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.dim)
                }.buttonStyle(.plain).accessibilityLabel("Dismiss message")
            }
        }.font(.system(size: 14)).padding(.horizontal, 4).padding(.vertical, 3)
    }
}

/// Only the bars observe audio. The underlying glass and the rest of the
/// workspace don't have to be laid out for each sample.
private struct VoiceWaveform: View {
    @ObservedObject var meter: VoiceMeter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        if !reduceMotion {
            let samples = meter.samples
            Canvas { context, size in
                let slot = size.width / CGFloat(max(samples.count, 1))
                for (i, sample) in samples.enumerated() {
                    let h = 3 + sample * (size.height - 3)
                    let bar = CGRect(x: CGFloat(i) * slot, y: (size.height - h) / 2, width: 3, height: h)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(Theme.accent))
                }
            }.frame(width: 78, height: 25).accessibilityHidden(true)
        }
    }
}
