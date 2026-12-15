import AppKit
import SwiftUI

/// The panel is one floating sheet. Its controls use simple foreground fills
/// so the backing material only has to sample the desktop once.
struct PanelSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var appearance
    var snapshot: Bool = false
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous) }

    @ViewBuilder private func material(_ content: Content) -> some View {
        if solid || snapshot {
            // AppKit's cached drawing excludes compositor effects. The isolated
            // layout test uses the same opaque backing as Reduce Transparency.
            content.background(Theme.base, in: shape)
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background { FrostedPanel().clipShape(shape) }
        }
    }

    func body(content: Content) -> some View {
        material(content)
            .overlay {
                shape.strokeBorder(
                    contrast == .increased
                        ? AnyShapeStyle(Color.primary.opacity(0.55))
                        : AnyShapeStyle(
                            LinearGradient(
                                colors: [
                                    .white.opacity(appearance == .dark ? 0.32 : 0.8), Theme.line, .white.opacity(0.23),
                                ],
                                startPoint: .topLeading, endPoint: .bottomTrailing)),
                    lineWidth: 1
                ).allowsHitTesting(false)
            }
    }
}

private struct FrostedPanel: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct GlyphButton: View {
    let icon: String
    let label: String
    var action: () -> Void
    @State private var hovered = false

    init(_ icon: String, _ label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(hovered ? Color.primary : Theme.dim)
                .frame(width: 32, height: 32)
                .background(Color.primary.opacity(hovered ? 0.09 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

struct RoundControl: View {
    let primary: Bool
    var recording = false
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Circle()
            .fill(primary ? Theme.key.gradient : (recording ? Theme.red.opacity(0.15) : Theme.well).gradient)
            .overlay {
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(primary ? 0.48 : 0.16),
                            contrast == .increased ? Color.primary : Theme.line,
                        ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .shadow(color: primary ? Theme.key.opacity(0.18) : .clear, radius: 5, y: 2)
    }
}

struct Pill: ButtonStyle {
    var primary = false
    var danger = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .foregroundStyle(primary ? Theme.onKey : (danger ? Theme.red : Color.primary))
            .background(
                primary ? Theme.key : (danger ? Theme.red.opacity(0.12) : Color.primary.opacity(0.08)), in: Capsule()
            )
            .overlay(Capsule().strokeBorder(contrast == .increased ? Color.primary : Theme.line, lineWidth: 0.75))
            .contentShape(Capsule())
            .opacity(!enabled ? 0.45 : (configuration.isPressed ? 0.65 : 1))
    }
}

/// A single selected shape glides with the mode. Switching modes does not
/// submit the current instruction or change an outstanding approval.
struct ModeControl: View {
    @Binding var selection: Mode
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Mode.allCases, id: \.self) { mode in
                let current = mode == selection
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { selection = mode }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode.symbol).font(.system(size: 12, weight: .medium))
                        Text(mode.rawValue).font(.system(size: 12, weight: current ? .semibold : .medium))
                    }
                    .foregroundStyle(current ? Theme.accent : Theme.dim)
                    .padding(.horizontal, 11)
                    .frame(height: 29)
                    .background {
                        if current {
                            Capsule()
                                .fill(Theme.selected.gradient)
                                .overlay(
                                    Capsule().strokeBorder(
                                        contrast == .increased ? Theme.accent : Theme.line, lineWidth: 0.75)
                                )
                                .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "selection", in: highlight)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.rawValue)
                .accessibilityAddTraits(current ? .isSelected : [])
                .accessibilityHint(mode.hint)
                .help(mode.hint)
            }
        }
        .fixedSize()
        .padding(3)
        .background(Theme.well, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Control mode")
    }
}

extension Mode {
    var symbol: String {
        switch self {
        case .guide: return "lightbulb"
        case .review: return "checkmark.shield"
        case .assist: return "cursorarrow.rays"
        }
    }

    var hint: String {
        switch self {
        case .guide: return "Explain and mark the screen without sending input."
        case .review: return "Ask before every desktop action."
        case .assist: return "Navigate automatically. Clicks, drags and typing still need approval."
        }
    }
}
