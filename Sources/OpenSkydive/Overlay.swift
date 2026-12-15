import AppKit
import SwiftUI

struct Mark: Identifiable {
    let id = UUID()
    let intent: Intent
    let screen: CGRect
    let color: Color
    var review = false
}

struct MarkLayer: View {
    let marks: [Mark]
    var body: some View {
        GeometryReader { proxy in
            ForEach(Array(marks.enumerated()), id: \.element.id) { index, mark in
                let t = mark.intent
                let b = mark.screen
                let start = t.start?.bounds.offsetBy(dx: -b.minX, dy: -b.minY)
                let end = t.end?.bounds.offsetBy(dx: -b.minX, dy: -b.minY)
                let w = proxy.size.width
                let h = proxy.size.height
                let point = CGPoint(x: start?.midX ?? w / 2, y: start?.midY ?? h * 0.68 + CGFloat(index) * 38)
                let label =
                    mark.review
                    ? t.action.name + " here"
                    : (t.text.isEmpty ? (t.action == .point ? t.start?.label ?? "" : "") : t.text)
                if let start {
                    let width = max(start.width + 20, 36)
                    let height = max(start.height + 16, 32)
                    if let end {
                        Canvas { context, _ in
                            let p = CGPoint(x: end.midX, y: end.midY)
                            let angle = atan2(p.y - point.y, p.x - point.x)
                            var path = Path()
                            path.move(to: point)
                            path.addLine(to: p)
                            for a in [angle - 0.56, angle + 0.56] {
                                path.move(to: p)
                                path.addLine(to: CGPoint(x: p.x - 16 * cos(a), y: p.y - 16 * sin(a)))
                            }
                            context.stroke(
                                path, with: .color(mark.color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        }.shadow(color: .black.opacity(0.65), radius: 3, y: 1)
                    }
                    RoundedRectangle(cornerRadius: t.action == .box ? 6 : min(width, height) / 2)
                        .strokeBorder(mark.color, lineWidth: 3.5)
                        .background(
                            mark.color.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: t.action == .box ? 6 : min(width, height) / 2)
                        )
                        .frame(width: width, height: height)
                        .shadow(color: .black.opacity(0.72), radius: 2, y: 1).position(point)
                    if t.action == .point || mark.review {
                        Image(systemName: "cursorarrow").font(.system(size: 26, weight: .bold)).foregroundStyle(
                            mark.color
                        )
                        .shadow(color: .black, radius: 2).position(x: point.x + 12, y: point.y + 13)
                    }
                }
                if !label.isEmpty {
                    let dy = (start?.height ?? 0) / 2 + 38
                    Text(String(label.prefix(200))).font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(mark.color).lineLimit(4)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(mark.color.opacity(0.8), lineWidth: 1))
                        .shadow(color: .black.opacity(0.35), radius: 7, y: 3)
                        .frame(maxWidth: 290)
                        .position(
                            x: min(w - 150, max(150, point.x)),
                            y: min(h - 50, max(50, point.y + dy < h - 48 ? point.y + dy : point.y - dy)))
                }
            }
        }.allowsHitTesting(false)
    }
}

@MainActor
final class Overlay {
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
        let view = NSHostingView(rootView: MarkLayer(marks: entries.filter { $0.screen == last.screen }))
        view.sizingOptions = []
        window?.contentView = view
        window?.setFrame(rect, display: true)
        window?.orderFrontRegardless()
    }
}
