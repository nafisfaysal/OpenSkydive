import AppKit
import Combine
import SwiftUI

struct Mark: Identifiable {
    let id = UUID()
    let intent: Intent
    let screen: CGRect
    let color: Color
    var review = false

    var caption: String {
        // The confirmation card is the only place for a proposed action’s
        // details. Never echo dictation, label text or reasons in a preview.
        if review { return intent.action.name + " here" }
        if !intent.text.trimmed.isEmpty { return String(intent.text.trimmed.prefix(200)) }
        let start = intent.start?.label.trimmed ?? ""
        if let end = intent.end { return "\(start.prefix(42)) → \(end.label.prefix(42))" }
        return start.isEmpty ? intent.action.name : String(start.prefix(84))
    }

    var symbol: String {
        if review { return "checkmark.shield" }
        switch intent.action {
        case .arrow: return "arrow.up.right"
        case .circle: return "circle"
        case .box: return "rectangle.dashed"
        case .point: return "cursorarrow"
        default: return "text.bubble"
        }
    }
}

struct MarkLayer: View {
    let marks: [Mark]
    var reserved: [CGRect] = []
    var visible: CGRect?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        Canvas { context, _ in
            var occupied = reserved
            for mark in marks {
                let layout = AnnotationLayout(screen: mark.screen)
                if let start = mark.intent.start { occupied.append(layout.ring(for: start)) }
                if let end = mark.intent.end { occupied.append(layout.ring(for: end)) }
                drawTarget(mark, layout: layout, in: &context)
            }

            // Give the current approval first choice of space, then newer
            // annotations. Paint the approval last if space is limited.
            var labels = [(GraphicsContext.ResolvedSymbol, CGRect)]()
            for mark in marks.reversed() {
                guard let badge = context.resolveSymbol(id: mark.id) else { continue }
                let layout = AnnotationLayout(screen: mark.screen)
                let ring = mark.intent.start.map { layout.ring(for: $0) }
                let box = layout.callout(size: badge.size, anchor: ring, avoiding: occupied, visible: visible)
                occupied.append(box)
                labels.append((badge, box))
                if let ring, !ring.intersects(box) {
                    var path = Path()
                    path.move(to: AnnotationLayout.edge(of: ring, toward: box))
                    path.addLine(to: AnnotationLayout.edge(of: box, toward: ring))
                    stroke(path, color: mark.color, width: 1.5, in: &context)
                }
            }
            for (badge, box) in labels.reversed() { context.draw(badge, in: box) }
        } symbols: {
            ForEach(marks) { mark in
                let compact = AnnotationLayout(screen: mark.screen).compact
                HStack(spacing: 7) {
                    Image(systemName: mark.symbol).foregroundStyle(mark.color)
                    Text(mark.caption).lineLimit(compact ? 2 : 4).foregroundStyle(.white)
                }
                .font(.system(size: compact ? 12 : 14, weight: .semibold))
                .padding(.horizontal, compact ? 10 : 13)
                .padding(.vertical, compact ? 6 : 9)
                .frame(maxWidth: compact ? 184 : 290)
                .fixedSize()
                .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(mark.color, lineWidth: contrast == .increased ? 2 : 1)
                }
                .tag(mark.id)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(marks.map(\.caption).joined(separator: ". "))
    }

    private func stroke(_ path: Path, color: Color, width: CGFloat, in context: inout GraphicsContext) {
        let border: CGFloat = contrast == .increased ? 3 : 1.75
        context.stroke(path, with: .color(Theme.ink), style: StrokeStyle(lineWidth: width + border, lineCap: .round))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func drawTarget(_ mark: Mark, layout: AnnotationLayout, in context: inout GraphicsContext) {
        guard let start = mark.intent.start else { return }
        let ring = layout.ring(for: start)
        let width: CGFloat = layout.compact ? 2 : 3
        // Long fields often have text flush with the left edge.
        let radius =
            mark.intent.action == .box ? 6 : (ring.width > 3 * ring.height ? 10 : min(ring.width, ring.height) / 2)
        let outline = Path(roundedRect: ring, cornerRadius: radius)
        if !solid { context.fill(outline, with: .color(mark.color.opacity(0.10))) }
        stroke(outline, color: mark.color, width: width, in: &context)
        // An edge-clipped ring can be asymmetric. Keep the indicated pixel
        // and the arrow tip at their exact action coordinates.
        if start.id == 0 {
            let point = layout.point(for: start)
            let dot = Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6))
            context.fill(dot, with: .color(mark.color))
            context.stroke(dot, with: .color(Theme.ink), lineWidth: 1)
        }
        if let end = mark.intent.end {
            let to = layout.point(for: end)
            let from =
                ring.contains(to)
                ? layout.point(for: start) : AnnotationLayout.edge(of: ring, toward: CGRect(origin: to, size: .zero))
            let angle = atan2(to.y - from.y, to.x - from.x)
            let head: CGFloat = layout.compact ? 8 : 13
            var arrow = Path()
            arrow.move(to: from)
            arrow.addLine(to: to)
            for a in [angle - 0.56, angle + 0.56] {
                arrow.move(to: to)
                arrow.addLine(to: CGPoint(x: to.x - head * cos(a), y: to.y - head * sin(a)))
            }
            stroke(arrow, color: mark.color, width: width, in: &context)
        }
    }
}

@MainActor
final class Overlay {
    weak var panel: NSPanel?
    private var tracking: AnyCancellable?
    private var window: NSPanel?
    private var retained: [Mark] = []
    private var transient: Mark?
    static func cocoa(_ rect: CGRect) -> CGRect {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
    }
    func add(_ intent: Intent, _ scene: Scene, _ ink: Ink) {
        if intent.action == .clear {
            clear()
            return
        }
        retained = Array(retained.filter { $0.screen == scene.bounds }.suffix(7))
        retained.append(Mark(intent: intent, screen: scene.bounds, color: ink.color))
        redraw()
    }
    func preview(_ intent: Intent?, _ scene: Scene?) {
        if let intent, let scene, intent.start != nil {
            transient = Mark(intent: intent, screen: scene.bounds, color: .yellow, review: true)
        } else {
            transient = nil
        }
        redraw()
    }
    func clear() {
        retained = []
        transient = nil
        redraw()
    }
    private func redraw() {
        tracking = nil
        let entries = retained + [transient].compactMap { $0 }
        guard let last = entries.last else {
            window?.orderOut(nil)
            window = nil
            return
        }
        let rect = Self.cocoa(last.screen)
        if window == nil {
            let w = NSPanel(
                contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.hidesOnDeactivate = false
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
            window = w
        }
        let visible = NSScreen.screens.first { $0.frame == rect }?.visibleFrame
        let view = NSHostingView(
            rootView: MarkLayer(
                marks: entries.filter { $0.screen == last.screen },
                visible: visible.map { AnnotationLayout.localFrame($0, on: rect) }))
        view.sizingOptions = []
        if let panel {
            // The compact panel can expand for review after the first preview.
            // Track it only while visible marks need space on the desktop.
            let center = NotificationCenter.default
            view.rootView.reserved = [AnnotationLayout.localFrame(panel.frame, on: rect)]
            tracking = center.publisher(for: NSWindow.didMoveNotification, object: panel)
                .merge(with: center.publisher(for: NSWindow.didResizeNotification, object: panel))
                .sink { [weak view, weak panel] _ in
                    guard let panel else { return }
                    view?.rootView.reserved = [AnnotationLayout.localFrame(panel.frame, on: rect)]
                }
        }
        window?.contentView = view
        window?.setFrame(rect, display: true)
        window?.orderFrontRegardless()
    }
}
