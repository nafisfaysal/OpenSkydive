import CoreGraphics
import Foundation

struct Chord: Equatable {
    let code: CGKeyCode
    let flags: CGEventFlags
    let name: String
    init(_ raw: String) throws {
        let parts = raw.lowercased().replacingOccurrences(of: "plus", with: "+")
            .split(whereSeparator: { $0 == "+" || $0 == " " }).map(String.init)
        var flags = CGEventFlags()
        for part in parts.dropLast() {
            switch part {
            case "cmd", "command", "⌘": flags.insert(.maskCommand)
            case "ctrl", "control", "⌃": flags.insert(.maskControl)
            case "option", "alt", "⌥": flags.insert(.maskAlternate)
            case "shift", "⇧": flags.insert(.maskShift)
            default: throw DiveError("Unknown modifier “\(part)”.")
            }
        }
        let keys: [String: CGKeyCode] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
            "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25,
            "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36,
            "enter": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46,
            ".": 47, "tab": 48, "space": 49, "delete": 51, "backspace": 51, "esc": 53, "escape": 53,
            "home": 115, "pageup": 116, "end": 119, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126,
        ]
        guard let last = parts.last, let key = keys[last] else {
            throw DiveError("Unsupported shortcut. Try “press command+f”.")
        }
        self.flags = flags
        self.code = key
        self.name = last
    }
}

enum Safety {
    static let blocked = [
        "terminal", "iterm", "iterm2", "warp", "ghostty", "kitty", "alacritty",
        "script editor", "automator", "keychain access", "passwords", "1password",
        "bitwarden", "keepassxc", "system settings", "system preferences",
        "securityagent", "loginwindow", "openskydive",
    ]
    static func restricted(_ identity: String) -> Bool {
        let clean = identity.searchKey
        return blocked.contains { clean == $0 || clean.hasPrefix($0 + " ") || clean.hasSuffix(" " + $0) }
    }
    static func validateApp(_ name: String) throws {
        guard !name.isEmpty, name.count <= 80,
            name.range(of: #"^[\p{L}\p{N} ()+_.-]+$"#, options: .regularExpression) != nil,
            !name.hasPrefix("."), !name.contains(".."), !restricted(name)
        else { throw DiveError("Use the name of a regular app, such as TextEdit. This target is unavailable.") }
    }
    static func check(_ scene: Scene) throws {
        guard !restricted(scene.app), !restricted(scene.bundle) else {
            throw DiveError("OpenSkydive pauses in \(scene.app). Switch to another app to continue.")
        }
    }

    /// Keep guide mode read-only even if the planner ignores its instructions.
    static func guide(_ intent: Intent) -> Intent {
        guard intent.action.input else { return intent }
        let marker: Action = intent.action == .drag ? .arrow : (intent.start == nil ? .note : .circle)
        return Intent(action: marker, text: intent.summary, start: intent.start, end: intent.end, reason: intent.reason)
    }

    static func needsReview(_ intent: Intent, mode: Mode, direct: Bool) -> Bool {
        guard intent.action.input else { return false }
        guard mode == .assist else { return true }
        switch intent.action {
        case .scroll, .move: return false
        case .open: return !direct
        case .key:
            guard let chord = try? Chord(intent.text) else { return true }
            if chord.flags == .maskCommand && ["f", "l", "t", "n", "a"].contains(chord.name) { return false }
            return !chord.flags.isEmpty
                || !["left", "right", "up", "down", "tab", "pageup", "pagedown"].contains(chord.name)
        default: return true
        }
    }
}
