import SwiftUI

struct Preferences: View {
    @ObservedObject var s: Session
    @State private var pageHeight: CGFloat = 300

    // Keep the tabs and action buttons reachable even on a short display.
    private var pageLimit: CGFloat {
        let display = NSScreen.screens.first {
            $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == s.display()
        }
        let available = (display ?? NSScreen.main)?.visibleFrame.height ?? 700
        return min(476, max(160, available - 210))
    }

    var body: some View {
        VStack(spacing: 12) {
            Picker("Settings", selection: $s.tab) {
                ForEach(Preference.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    switch s.tab {
                    case .access: access
                    case .engine: model
                    case .live: live
                    case .general: general
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                .onGeometryChange(for: CGFloat.self) {
                    ceil($0.size.height)
                } action: {
                    pageHeight = $0
                }
            }
            .id(s.tab)
            .frame(height: min(pageHeight, pageLimit))
            .scrollBounceBehavior(.basedOnSize)
            .textFieldStyle(.roundedBorder)
            .toggleStyle(.switch)

            HStack {
                Button("Quit OpenSkydive") { NSApp.terminate(nil) }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim).font(Theme.control)
                Spacer()
                Button("Done") {
                    s.drawer = .none
                    s.refresh()
                }.buttonStyle(Pill(primary: true))
            }
            .padding(.leading, 5)
        }
        .foregroundStyle(.primary)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.accent)
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Theme.detail)
            .foregroundStyle(Theme.dim)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row<Control: View>(
        _ symbol: String, _ title: String, detail: String? = nil, @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 10) {
            icon(symbol)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.body).fontWeight(.medium)
                if let detail { caption(detail) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
    }

    private func permission(
        _ icon: String, _ name: String, _ detail: String, _ granted: Bool, _ button: String,
        _ action: @escaping () -> Void
    ) -> some View {
        row(icon, name, detail: detail) {
            if granted {
                Label("Ready", systemImage: "checkmark.circle.fill")
                    .font(Theme.control).foregroundStyle(Theme.accent)
                    .accessibilityLabel("\(name) enabled")
            } else {
                Button(button, action: action).buttonStyle(Pill())
                    .accessibilityLabel("\(button) \(name)")
            }
        }
    }

    @ViewBuilder private var access: some View {
        group {
            permission(
                "display", "Screen Recording", "Read the display under this panel to find controls.",
                s.screenAccess, "Enable"
            ) { s.requestScreen() }
            Divider().padding(.leading, 30)
            permission(
                "cursorarrow.motionlines", "Accessibility",
                "Click, scroll and type. Detect when you take over in another app.", s.inputAccess, "Enable"
            ) { s.requestInput() }
            Divider().padding(.leading, 30)
            permission(
                "mic", "Voice input",
                "Dictate on this device. macOS will ask for microphone and speech recognition access.",
                s.micAccess, "Try voice"
            ) { s.toggleVoice() }
        }
        HStack(spacing: 12) {
            caption("If macOS asks, quit and reopen after granting access.")
            Spacer(minLength: 0)
            Button("Refresh") { s.refresh() }.buttonStyle(Pill())
        }.padding(.horizontal, 5)

        Button {
            if !s.practice { s.switchTarget() }
            s.drawer = .none
        } label: {
            Label("Try the practice note without permissions", systemImage: "graduationcap")
        }
        .buttonStyle(.plain).foregroundStyle(Theme.accent).font(Theme.control)
        .padding(.horizontal, 5).padding(.bottom, 3)
    }

    @ViewBuilder private var model: some View {
        group {
            row("cpu", "Planner") {
                Picker("Planner", selection: $s.engine) {
                    ForEach(Engine.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu).labelsHidden().frame(width: 220, alignment: .trailing)
            }
            Divider()
            provider.id(s.engine)
        }
        group {
            row(
                "bolt", "Prefer exact labels",
                detail:
                    "Skip model calls for simple requests when one visible label matches. Clicks still need approval on your Mac."
            ) {
                Toggle("Prefer exact labels", isOn: $s.preferExactLabels).labelsHidden().controlSize(.small)
            }
            Divider()
            row(
                "scope", "Dexter-1 visual targeting",
                detail: Dexter.installed
                    ? "Uses Python and MLX from .runtime to locate controls. Enable only if you trust this installation."
                    : "On Apple silicon, run scripts/setup-dexter.command from the source folder."
            ) {
                Toggle("Use Dexter-1", isOn: $s.useDexter).labelsHidden().controlSize(.small)
                    .disabled(!Dexter.installed)
            }
            if s.useDexter {
                Button("Test on note", action: s.testDexter).buttonStyle(Pill()).padding(.leading, 30)
            }
        }
        group {
            row("text.alignleft", "Custom instructions") { EmptyView() }
            TextField("For example, use Safari for links", text: $s.instructions)
                .accessibilityLabel("Custom instructions")
            caption("Saved on this Mac. Keep secrets out. Switching providers clears the conversation.")
        }
    }

    @ViewBuilder private var provider: some View {
        switch s.engine {
        case .device:
            if Planner.deviceAvailable {
                Label("Apple Intelligence is available", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent).font(Theme.control)
                caption("Apple Vision reads screen labels. Screenshots stay on this Mac.")
            } else {
                caption(
                    "Quick commands still work. For other requests, enable Apple Intelligence on macOS 26 or choose another planner."
                )
            }
        case .qwen:
            if ModelProcess.qwen.installed {
                Label("Qwen3 4B is installed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent).font(Theme.control)
                caption(
                    "Local MLX reads screen labels and plans each step. Only use a trusted installation."
                )
            } else {
                caption("Qwen is missing. On Apple silicon, run scripts/setup-qwen.command from the source folder.")
            }
        case .ollama:
            TextField("Local vision model", text: $s.modelName)
            caption(
                "Sends a screenshot, labels, your request and recent steps to Ollama at 127.0.0.1:11434. Choose an installed local model and check your server’s privacy settings."
            )
            Text("ollama pull qwen3-vl:4b").font(Theme.shortcut).textSelection(.enabled).foregroundStyle(Theme.accent)
        case .openAI, .trustedRouter, .openDesign, .hopscotch, .anthropic, .gemini:
            TextField("Vision model ID", text: $s.modelName)
                .accessibilityLabel("\(s.engine.rawValue) model ID")
            HStack {
                SecureField("\(s.engine.rawValue) API key", text: $s.apiKey)
                    .help("Held in memory until you forget it or quit. You can also set \(s.engine.keyVariable ?? "").")
                if !s.apiKey.isEmpty {
                    Button("Forget key") { s.apiKey = "" }.buttonStyle(Pill())
                }
            }
            caption(
                "Each planning request sends the selected display, labels, task, instructions and recent steps to \(s.engine.rawValue). Hide private content first. API charges may apply."
            )
            Toggle("Share with \(s.engine.rawValue) for this session", isOn: $s.cloudOK)
                .disabled(s.apiKey.trimmed.isEmpty || s.modelName.trimmed.isEmpty)
                .controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var live: some View {
        group {
            row("mic", "Hold to talk", detail: "Release to submit any request.") {
                Text("⌃⌥V").font(Theme.shortcut).accessibilityLabel("Control Option V")
            }
            Divider().padding(.leading, 30)
            row("waveform", "Continuous listening", detail: "Any speech can interrupt a task.") {
                Text("⌘D").font(Theme.shortcut).accessibilityLabel("Command D")
            }
            Divider().padding(.leading, 30)
            row(
                "person.wave.2", "Require “Canopy”",
                detail: "While listening, say “Canopy, click Star”. No prefix needed for “stop” or “cancel”."
            ) {
                Toggle("Require Canopy for continuous listening", isOn: $s.requireCanopy)
                    .labelsHidden().controlSize(.small)
            }
            caption("English speech filtering can miss requests. Hold to talk bypasses both filters.")
                .padding(.leading, 30)
        }
        group {
            row(
                "display", "Prepare the screen while I speak",
                detail:
                    "Read this display while listening and draft steps locally. Requires Screen Recording outside Practice. Resets on launch."
            ) {
                Toggle("Prepare the screen while I speak", isOn: $s.prepareWhileSpeaking)
                    .labelsHidden().controlSize(.small)
            }
            Divider().padding(.leading, 30)
            row(
                "bolt", "Warm up selected MLX models",
                detail:
                    "Load Qwen or Dexter when listening starts. Uses memory and power. Only use a trusted installation."
            ) {
                Toggle("Warm up selected MLX models", isOn: $s.warmModels)
                    .labelsHidden().controlSize(.small)
            }
        }
        Label("Voice shortcuts work while the panel has focus.", systemImage: "keyboard")
            .font(Theme.detail).foregroundStyle(Theme.dim).padding(.horizontal, 5)
    }

    @ViewBuilder private var general: some View {
        group {
            row("keyboard", "Show or hide") {
                Picker("Show or hide", selection: $s.shortcut) {
                    ForEach(Shortcut.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu).labelsHidden().frame(width: 235, alignment: .trailing)
            }
            if !s.shortcutWorks {
                Text("Shortcut unavailable. Pick another combination.").foregroundStyle(Theme.red).font(Theme.detail)
            }
            Divider().padding(.leading, 30)
            row("globe", "Voice language") {
                Picker("Voice language", selection: $s.locale) {
                    ForEach(
                        [
                            "en-US", "en-GB", "pl-PL", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR", "ja-JP", "zh-CN",
                            "ko-KR", "hi-IN", "bn-IN",
                        ], id: \.self
                    ) { id in
                        Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                    }
                }.pickerStyle(.menu).labelsHidden().frame(width: 235, alignment: .trailing)
            }
        }
        group {
            row("speedometer", "Action speed") {
                Picker("Action speed", selection: $s.pace) {
                    ForEach(Pace.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 235, alignment: .trailing)
            }
            Divider().padding(.leading, 30)
            row("paintpalette", "Annotation color") {
                Picker("Annotation color", selection: $s.ink) {
                    ForEach(Ink.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 235, alignment: .trailing)
            }
            Divider().padding(.leading, 30)
            row("list.number", "Steps per task") {
                Stepper("Up to \(s.limit)", value: $s.limit, in: 1...24)
                    .monospacedDigit().accessibilityLabel("Maximum steps per task")
            }
        }
        caption(
            "Hiding the panel stops capture. Move the pointer or type to pause. Press Escape twice to stop."
        ).padding(.horizontal, 5)
    }
}
