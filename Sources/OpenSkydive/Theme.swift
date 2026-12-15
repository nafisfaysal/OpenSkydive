import AppKit
import SwiftUI

enum Theme {
    static let ink = Color(red: 12 / 255, green: 22 / 255, blue: 31 / 255)
    static let slate = Color(red: 29 / 255, green: 46 / 255, blue: 56 / 255)
    static let mint = Color(red: 121 / 255, green: 243 / 255, blue: 204 / 255)
    static let dim = Color(red: 181 / 255, green: 199 / 255, blue: 205 / 255)
    static let red = Color(red: 255 / 255, green: 153 / 255, blue: 138 / 255)
    static let line = Color.white.opacity(0.13)
    static let well = Color.white.opacity(0.065)

    static let wordmark = Font.system(size: 16, weight: .semibold, design: .rounded)
    static let heading = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13)
    static let detail = Font.system(size: 12)
    static let control = Font.system(size: 12, weight: .medium)
    static let shortcut = Font.system(size: 12, weight: .medium, design: .monospaced)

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
