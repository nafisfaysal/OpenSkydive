import CoreGraphics

/// Mark coordinates are global and top-left based. The same layout is used in
/// a display-sized overlay and inside the much smaller practice note.
struct AnnotationLayout {
    let screen: CGRect
    private var bounds: CGRect { CGRect(origin: .zero, size: screen.size) }
    var compact: Bool { screen.height < 210 }

    /// The panel and visible desktop use AppKit's bottom-left screen origin.
    static func localFrame(_ frame: CGRect, on display: CGRect) -> CGRect {
        CGRect(x: frame.minX - display.minX, y: display.maxY - frame.maxY, width: frame.width, height: frame.height)
    }

    func point(for target: Target) -> CGPoint {
        CGPoint(x: target.center.x - screen.minX, y: target.center.y - screen.minY)
    }

    func ring(for target: Target) -> CGRect {
        let local = target.bounds.offsetBy(dx: -screen.minX, dy: -screen.minY)
        let padding: CGFloat = compact ? 4 : 9
        let radius: CGFloat = compact ? 10 : 16
        let x = max(padding, radius - local.width / 2)
        let y = max(padding, radius - local.height / 2)
        return local.insetBy(dx: -x, dy: -y).intersection(bounds.insetBy(dx: 3, dy: 3))
    }

    /// Try the four sides before shifting along each side. Prefer a clear
    /// control over a clear label if a crowded surface leaves no perfect fit.
    func callout(size: CGSize, anchor: CGRect?, avoiding obstacles: [CGRect], visible: CGRect? = nil) -> CGRect {
        let inset: CGFloat = compact ? 5 : 12
        let gap: CGFloat = compact ? 10 : 18
        let area = (visible ?? bounds).insetBy(dx: inset, dy: inset)
        let width = min(area.width, size.width)
        let height = min(area.height, size.height)
        let origin = anchor ?? CGRect(x: area.midX, y: area.midY, width: 0, height: 0)
        var best = CGRect.zero
        var cost = CGFloat.infinity
        func consider(_ x: CGFloat, _ y: CGFloat) {
            let frame = CGRect(
                x: min(area.maxX - width, max(area.minX, x)),
                y: min(area.maxY - height, max(area.minY, y)), width: width, height: height)
            let padded = frame.insetBy(dx: -3, dy: -3)
            var score: CGFloat = 0
            if let anchor, anchor.intersects(padded) { score = area.width * area.height }
            for other in obstacles {
                let overlap = padded.intersection(other)
                if !overlap.isNull { score += overlap.width * overlap.height }
            }
            if score < cost {
                cost = score
                best = frame
            }
        }
        let x = origin.midX - width / 2
        let y = origin.midY - height / 2
        for offset in [0, 1, -1, 2, -2, 3, -3, 4, -4] as [CGFloat] {
            let row = y + offset * (height + 8)
            if anchor == nil { consider(x, row) }
            consider(origin.maxX + gap, row)
            consider(origin.minX - gap - width, row)
            let column = x + offset * (width + 8)
            consider(column, origin.maxY + gap)
            consider(column, origin.minY - gap - height)
            if cost == 0 { break }
        }
        return best
    }

    /// Connect shapes at their boundaries so a line never runs through the text.
    static func edge(of rect: CGRect, toward other: CGRect) -> CGPoint {
        let dx = other.midX - rect.midX
        let dy = other.midY - rect.midY
        let factor = max(abs(dx) / (rect.width / 2), abs(dy) / (rect.height / 2), 1)
        return CGPoint(x: rect.midX + dx / factor, y: rect.midY + dy / factor)
    }
}
