import SwiftUI

enum PanelMode { case automatic, compact, expanded }

enum CanopyPhase: String {
    case idle = "Canopy"
    case starting = "Starting mic"
    case listening = "Listening"
    case thinking = "Thinking"
    case working = "Working"
}

extension Session {
    var canFold: Bool {
        drawer == .none && !practice && pending == nil && !canResume && !error
    }

    var folded: Bool {
        guard canFold else { return false }
        switch panelMode {
        case .automatic: return busy || (listening && !holding && prompt.isEmpty)
        case .compact: return true
        case .expanded: return false
        }
    }

    var phase: CanopyPhase {
        if startingVoice { return .starting }
        if busy { return performingStep ? .working : .thinking }
        return listening ? .listening : .idle
    }

    var sensors: String {
        let mic = listening || startingVoice
        if capture || liveScreen { return mic ? "Mic + screen" : "Screen" }
        return mic ? "Mic" : ""
    }

    var compactDetail: String {
        if holding { return "Release V to finish" }
        if !transcript.isEmpty { return transcript }
        if !message.isEmpty { return message }
        if listening && requireCanopy { return "Say “Canopy…”" }
        return mode.rawValue + " mode"
    }

    func togglePanelSize() {
        guard canFold else { return }
        if folded {
            panelMode = active ? .expanded : .automatic
            if !active { focusToken += 1 }
        } else {
            panelMode = .compact
        }
    }
}

/// Keep the same top center when the real window shrinks. Transparent margins
/// around a 500 point panel would otherwise intercept clicks on other apps.
enum PanelFrame {
    static func resized(_ frame: CGRect, to size: CGSize, in area: CGRect?) -> CGRect {
        var result = CGRect(
            x: (frame.midX - size.width / 2).rounded(), y: frame.maxY - size.height,
            width: size.width, height: size.height)
        if let area {
            result.origin.x = max(area.minX, min(result.minX, area.maxX - size.width))
            result.origin.y = max(area.minY, min(result.minY, area.maxY - size.height))
        }
        return result
    }
}

struct CanopyControl: View {
    @ObservedObject var s: Session
    var snapshot: Bool

    var body: some View {
        if s.active {
            HStack(spacing: 5) {
                Button(action: s.togglePanelSize) {
                    HStack(spacing: 10) {
                        CanopyOrb(meter: s.voice.meter, phase: s.phase)
                            .frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(s.phase.rawValue).font(.system(size: 14, weight: .semibold))
                                if !s.sensors.isEmpty {
                                    HStack(spacing: 3) {
                                        if s.listening || s.startingVoice { Image(systemName: "mic.fill") }
                                        if s.capture || s.liveScreen { Image(systemName: "display") }
                                    }.font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Theme.red)
                                        .help(s.sensors)
                                }
                            }
                            Text(s.compactDetail).font(Theme.detail).foregroundStyle(Theme.dim)
                                .lineLimit(1).truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }.contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Expand OpenSkydive")
                .accessibilityValue(
                    [s.phase.rawValue, s.sensors, s.compactDetail].filter { !$0.isEmpty }.joined(separator: ", ")
                )
                .help("Expand panel · ⇧⌘M")
                if s.listening || s.startingVoice {
                    GlyphButton("mic.slash.fill", "Mute microphone · ⌘D") { s.mute() }
                }
                Button {
                    s.stop()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 36, height: 36)
                        .foregroundStyle(Theme.red)
                        .background { RoundControl(primary: false, recording: true) }
                        .contentShape(Circle())
                }.buttonStyle(.plain)
                    .help("Stop the task and microphone · Esc twice")
                    .accessibilityLabel("Stop the task and microphone")
            }
            .padding(.leading, 7).padding(.trailing, 12)
            .frame(width: 282, height: 60)
            .modifier(PanelSurface(snapshot: snapshot))
        } else {
            Button(action: s.togglePanelSize) {
                CanopyOrb(meter: s.voice.meter, phase: .idle)
                    .frame(width: 48, height: 48)
                    .padding(4).contentShape(Circle())
            }.buttonStyle(.plain)
                .modifier(PanelSurface(snapshot: snapshot))
                .accessibilityLabel("Expand OpenSkydive")
                .help("Expand panel · ⇧⌘M")
        }
    }
}

/// A fixed silhouette keeps the hit area stable. Only this small view reads
/// the level history, and idle or reduced-motion orbs have no animation clock.
struct CanopyOrb: View {
    @ObservedObject var meter: VoiceMeter
    let phase: CanopyPhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion || phase == .idle || phase == .starting {
                sphere(time: 0, level: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1 / 24)) { tick in
                    let level = meter.samples.suffix(3).max() ?? 0
                    sphere(time: tick.date.timeIntervalSinceReferenceDate, level: level)
                }
            }
        }.accessibilityHidden(true)
    }

    private func sphere(time: Double, level: CGFloat) -> some View {
        let speed = phase == .thinking ? 1.9 : (phase == .working ? 2.8 : 0.9)
        let angle = time * speed
        let lift = CGFloat(sin(angle)) * 0.07 + 0.21 * level
        let shift = CGFloat(cos(angle)) * 0.17
        let ocean = Color(red: 0.04, green: 0.55, blue: 0.58)
        let sky = Color(red: 0.35, green: 0.78, blue: 1)
        let deep = Color(red: 0.015, green: 0.11, blue: 0.22)
        let highlight = phase == .thinking ? Color(red: 0.74, green: 0.65, blue: 1) : Theme.mint
        return GeometryReader { proxy in
            let d = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().fill(
                    RadialGradient(
                        colors: [highlight, ocean, deep], center: UnitPoint(x: 0.29 + shift, y: 0.05 - lift),
                        startRadius: 0, endRadius: d * 0.88))
                Canvas { context, size in
                    context.scaleBy(x: size.width, y: size.height)
                    var ribbon = Path()
                    ribbon.move(to: CGPoint(x: -0.02, y: 0.36 - lift))
                    ribbon.addCurve(
                        to: CGPoint(x: 1.06, y: 0.12 + lift), control1: CGPoint(x: 0.21 + shift, y: 0.95),
                        control2: CGPoint(x: 0.79 + shift, y: 0.85 - lift))
                    ribbon.addLine(to: CGPoint(x: 1.04, y: 1.06))
                    ribbon.addLine(to: CGPoint(x: -0.02, y: 1.06))
                    ribbon.closeSubpath()
                    context.fill(
                        ribbon,
                        with: .linearGradient(
                            Gradient(colors: [deep.opacity(0.1), deep, sky]),
                            startPoint: CGPoint(x: 0.1, y: 0.45), endPoint: CGPoint(x: 0.92, y: 0.96)))
                    var crest = Path()
                    crest.move(to: CGPoint(x: 0.05, y: 0.88))
                    crest.addCurve(
                        to: CGPoint(x: 1.03, y: 0.26 + lift), control1: CGPoint(x: 0.4, y: 0.55 - lift),
                        control2: CGPoint(x: 0.8 - shift, y: 1.20))
                    crest.addLine(to: CGPoint(x: 1.0, y: 1.0))
                    crest.addLine(to: CGPoint(x: 0.0, y: 1.0))
                    context.fill(
                        crest,
                        with: .linearGradient(
                            Gradient(colors: [ocean, highlight, sky.opacity(0.25)]),
                            startPoint: CGPoint(x: 0.1, y: 0.9), endPoint: CGPoint(x: 0.95, y: 0.57)))
                }.clipShape(Circle())
                Circle().fill(
                    RadialGradient(
                        colors: [.clear, .white.opacity(0.25)], center: .center,
                        startRadius: d * 0.39, endRadius: d * 0.50))
                Image(nsImage: Theme.mark).renderingMode(.template).resizable()
                    .foregroundStyle(.white).frame(width: d * 0.51, height: d * 0.51)
                    .shadow(color: deep.opacity(0.75), radius: 2, y: 1)
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.92), .white.opacity(0.1), highlight.opacity(0.64)],
                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
        }
    }
}
