import SwiftUI

struct Preferences: View {
    @ObservedObject var s: Session
    var body: some View {
        VStack(spacing: 16) {
            Picker("Settings", selection: $s.tab) {
                ForEach(Preference.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            switch s.tab {
            case .access: access
            case .engine: model
            case .live: live
            case .general: general
            }
            Divider()
            HStack {
                Button("Quit OpenSkydive") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(Theme.dim)
                Spacer()
                Button("Done") {
                    s.drawer = .none
                    s.refresh()
                }.buttonStyle(Pill(primary: true))
            }
        }.padding(.top, 2)
    }
    private func permission(
        _ icon: String, _ name: String, _ detail: String, _ granted: Bool, _ button: String,
        _ action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 17)).frame(width: 24).foregroundStyle(Theme.mint)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).fontWeight(.semibold)
                Text(detail).font(Theme.detail).foregroundStyle(Theme.dim).fixedSize(
                    horizontal: false, vertical: true)
            }
            Spacer()
            if granted {
                Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.mint).font(Theme.detail)
            } else {
                Button(button, action: action).buttonStyle(Pill())
            }
        }
    }
    private var access: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text("Choose what OpenSkydive can do").font(Theme.heading)
            permission(
                "rectangle.dashed.badge.record", "Screen Recording",
                "Find labels and see the display under this panel during a task.", s.screenAccess, "Enable"
            ) { s.requestScreen() }
            permission(
                "cursorarrow.motionlines", "Accessibility", "Click, scroll and type. Allows global takeover detection.",
                s.inputAccess, "Enable"
            ) { s.requestInput() }
            permission(
                "mic", "Voice input", "Optional on-device dictation. macOS will ask for microphone and speech access.",
                s.micAccess, "Try voice"
            ) {
                s.toggleVoice()
            }
            HStack {
                Text("If macOS asks, quit and reopen after granting access.").foregroundStyle(Theme.dim)
                    .font(Theme.detail).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Refresh") { s.refresh() }.buttonStyle(Pill())
            }
            Button {
                if !s.practice { s.switchTarget() }
                s.drawer = .none
            } label: {
                Label("Try the practice note without permissions", systemImage: "graduationcap")
            }.buttonStyle(.plain).foregroundStyle(Theme.mint)
        }
    }
    private var model: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Planner", selection: $s.engine) {
                ForEach(Engine.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu)
            switch s.engine {
            case .device:
                Label(
                    Planner.deviceAvailable ? "Apple Intelligence is available" : "Quick commands only",
                    systemImage: Planner.deviceAvailable ? "checkmark.circle" : "info.circle"
                ).foregroundStyle(Theme.mint)
                Text(
                    Planner.deviceAvailable
                        ? "The planner reads labels extracted by Apple Vision. Screenshots stay on this Mac."
                        : "Local commands still work. For free-form requests, enable Apple Intelligence on macOS 26 or choose a vision model."
                )
            case .qwen:
                Label(
                    ModelProcess.qwen.installed ? "Qwen3 4B is installed" : "Qwen is not installed", systemImage: "cpu"
                )
                .foregroundStyle(Theme.mint)
                Text(
                    ModelProcess.qwen.installed
                        ? "A local MLX process reads screen labels and plans one action at a time. Use only a trusted project runtime."
                        : "Run scripts/setup-qwen.command from the source folder on Apple silicon first.")
            case .ollama:
                TextField("Local vision model", text: $s.ollama)
                Text(
                    "Sends a screenshot, labels, your request and recent steps to Ollama on 127.0.0.1:11434. Use an installed local model. Check your server’s privacy settings."
                )
                Text("ollama pull qwen3-vl:4b").font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    .foregroundStyle(Theme.mint)
            case .openAI:
                TextField("Model", text: $s.openAI)
                SecureField("API key · held in memory", text: $s.apiKey)
                Text(
                    "Each planning step sends the entire selected display, visible labels, your request, preferences and recent steps to the OpenAI API. API charges and provider data policies apply. Hide private content first."
                )
                Toggle("Allow sharing for this session", isOn: $s.cloudOK).toggleStyle(.switch).controlSize(.small)
                if !s.apiKey.isEmpty {
                    Button("Forget key") {
                        s.apiKey = ""
                        s.cloudOK = false
                    }.buttonStyle(Pill())
                }
            }
            Divider()
            HStack {
                Toggle("Dexter-1 · visual targeting", isOn: $s.useDexter).toggleStyle(.switch).controlSize(.small)
                    .disabled(!Dexter.installed)
                Spacer()
                if s.useDexter {
                    Button("Test on note") {
                        if !s.practice { s.switchTarget() }
                        s.board.reset()
                        s.mode = .review
                        s.start("Click the Star button")
                    }.buttonStyle(Pill(primary: true))
                }
            }
            Text(
                Dexter.installed
                    ? "Runs a local Python and MLX model from the project’s .runtime folder to locate named controls. Enable only if you trust this installation."
                    : "Run scripts/setup-dexter.command from the source folder on Apple silicon to add the local mouse model."
            )
            .font(Theme.detail)
            Divider()
            Text("Custom instructions").foregroundStyle(.white).fontWeight(.semibold)
            TextField("For example, use Safari for links", text: $s.instructions)
            Text("Saved on this Mac. Do not include secrets. Changing providers clears the conversation.").font(
                .system(size: 12))
        }.foregroundStyle(Theme.dim).textFieldStyle(.roundedBorder).fixedSize(horizontal: false, vertical: true)
    }
    private var live: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Speak an instruction", systemImage: "waveform").font(Theme.heading)
            Text(
                "With this panel focused, hold ⌃⌥V and release to finish. For continuous listening, press ⌘D. Start speaking again to interrupt a task."
            )
            .foregroundStyle(Theme.dim)
            Divider()
            Toggle("Prepare the screen while I speak", isOn: $s.prepareWhileSpeaking)
            Text(
                "While the mic is on, OpenSkydive can read this display and draft a step with a local model. Screen Recording access is required outside Practice. This option resets on launch."
            )
            .foregroundStyle(Theme.dim)
            Toggle("Warm up selected MLX models", isOn: $s.warmModels)
            Text(
                "Loads installed Qwen or Dexter with sample data when listening starts. This uses memory and power. Only use a trusted installation."
            )
            .foregroundStyle(Theme.dim)
            Divider()
            Label("See timing in Activity after you stop listening.", systemImage: "timer")
                .font(Theme.detail).foregroundStyle(Theme.mint)
        }.toggleStyle(.switch).controlSize(.small).fixedSize(horizontal: false, vertical: true)
    }
    private var general: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Show or hide", selection: $s.shortcut) {
                ForEach(Shortcut.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if !s.shortcutWorks { Text("Shortcut unavailable. Pick another combination.").foregroundStyle(Theme.red) }
            Picker("Voice language", selection: $s.locale) {
                ForEach(
                    [
                        "en-US", "en-GB", "pl-PL", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR", "ja-JP", "zh-CN",
                        "ko-KR", "hi-IN", "bn-IN",
                    ], id: \.self
                ) { id in
                    Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                }
            }
            Picker("Action speed", selection: $s.pace) {
                ForEach(Pace.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Picker("Annotation color", selection: $s.ink) {
                ForEach(Ink.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Stepper("Up to \(s.limit) steps per task", value: $s.limit, in: 1...24)
            Text(
                "The keyboard shortcut hides the panel and stops capture. Move the pointer or type to pause. Press Escape twice to stop."
            ).foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
