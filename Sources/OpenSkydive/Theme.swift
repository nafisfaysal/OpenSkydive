import AppKit
import SwiftUI

enum Theme {
    static let width: CGFloat = 500
    static let radius: CGFloat = 28
    static let ink = Color(red: 0.035, green: 0.117, blue: 0.14)
    static let mint = Color(red: 0.49, green: 0.96, blue: 0.81)
    static let accent = adaptive(light: 0x006555, dark: 0x85F6D0)
    static let red = adaptive(light: 0xAB2534, dark: 0xFFA6A1)
    static let dim = Color.primary.opacity(0.7)
    static let line = Color.primary.opacity(0.125)
    static let well = Color.primary.opacity(0.055)
    static let key = adaptive(light: 0x017462, dark: 0x84EFC9)
    static let onKey = adaptive(light: 0xFFFFFF, dark: 0x092525)
    static let base = adaptive(light: 0xF2F5F6, dark: 0x1D2225)
    static let inset = adaptive(light: 0xFFFFFF, dark: 0x070D14)
    static let selected = adaptive(light: 0xFFFFFF, dark: 0x576164)
    static let wordmark = Font.system(size: 16, weight: .semibold)
    static let heading = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13)
    static let detail = Font.system(size: 12)
    static let control = Font.system(size: 12, weight: .medium)
    static let shortcut = Font.system(size: 11, weight: .medium, design: .rounded)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
            })
    }

    @MainActor static let canopy: NSImage = {
        guard let url = Bundle.main.url(forResource: "Canopy", withExtension: "svg"),
            let image = NSImage(contentsOf: url)
        else { return mark }
        return image
    }()

    /// A separate, simpler silhouette keeps the pointer clear at menu bar sizes.
    @MainActor static let mark: NSImage = {
        let image =
            Bundle.main.url(forResource: "MenuBar", withExtension: "svg")
            .flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "OpenSkydive")
            ?? NSImage(size: NSSize(width: 18, height: 18))
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        image.accessibilityDescription = "OpenSkydive"
        return image
    }()
}

extension Ink {
    var color: Color {
        switch self {
        case .mint: return Theme.mint
        case .violet: return Color(red: 0.74, green: 0.66, blue: 1)
        case .orange: return Color(red: 1, green: 0.68, blue: 0.4)
        }
    }
}
