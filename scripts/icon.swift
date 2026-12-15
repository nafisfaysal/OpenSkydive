import AppKit

// Reuse the repository mark at each icon size. Leave room for the shadow.
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let url = URL(fileURLWithPath: "Resources/Canopy.svg")
guard let icon = NSImage(contentsOf: url) else { fatalError("Couldn't open Resources/Canopy.svg") }

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let k = CGFloat(n) / 1024
        context.cgContext.setShadow(
            offset: CGSize(width: 0, height: -10 * k), blur: 20 * k,
            color: NSColor.black.withAlphaComponent(0.26).cgColor)
        let inset = (86 * k).rounded()
        let rect = CGRect(x: 0, y: 0, width: n, height: n).insetBy(dx: inset, dy: inset)
        icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}
