import CoreGraphics
import Foundation

struct DiveError: LocalizedError, Equatable {
    var errorDescription: String? { message }
    let message: String
    init(_ message: String) { self.message = message }
}

enum Engine: String, CaseIterable {
    case device = "Apple Intelligence"
    case qwen = "Qwen · MLX"
    case ollama = "Ollama"
    case openAI = "OpenAI"
    case trustedRouter = "TrustedRouter"
    case openDesign = "OpenDesign Go"
    case hopscotch = "Hopscotch"
    case anthropic = "Anthropic Claude"
    case gemini = "Google Gemini"

    var vision: Bool { self == .ollama || cloud }
    var cloud: Bool { keyVariable != nil }
    var keyVariable: String? {
        switch self {
        case .openAI: return "OPENAI_API_KEY"
        case .trustedRouter: return "TRUSTEDROUTER_API_KEY"
        case .openDesign: return "OPENDESIGN_API_KEY"
        case .hopscotch: return "HOPSCOTCH_API_KEY"
        case .anthropic: return "ANTHROPIC_API_KEY"
        case .gemini: return "GEMINI_API_KEY"
        case .device, .qwen, .ollama: return nil
        }
    }

    var modelSetting: (key: String, initial: String)? {
        switch self {
        case .ollama: return ("ollama", "qwen3-vl:4b")
        case .openAI: return ("openai", "gpt-5.4-mini")
        case .trustedRouter: return ("trustedRouterModel", "anthropic/claude-haiku-5.5")
        case .openDesign: return ("openDesignModel", "gpt-6-luna")
        case .hopscotch: return ("hopscotchModel", "google-aistudio/gemini-4-neon")
        case .anthropic: return ("anthropicModel", "claude-haiku-5-5")
        case .gemini: return ("geminiModel", "gemini-3.5-flash-lite")
        case .device, .qwen: return nil
        }
    }
}
enum Mode: String, CaseIterable {
    case guide = "Guide"
    case review = "Review"
    case assist = "Assist"
}
enum Pace: String, CaseIterable {
    case slow = "Deliberate"
    case normal = "Balanced"
    case fast = "Fast"
    var motion: Int {
        switch self {
        case .slow: return 520
        case .normal: return 230
        case .fast: return 60
        }
    }
    var settle: Int {
        switch self {
        case .slow: return 720
        case .normal: return 360
        case .fast: return 195
        }
    }
}
enum Ink: String, CaseIterable {
    case mint = "Mint"
    case violet = "Violet"
    case orange = "Orange"
}
enum Action: String, Codable, CaseIterable {
    case open, click, doubleClick, rightClick, move, drag, scroll, type, key
    case point, circle, box, arrow, note, clear, wait, ask, done
    var marker: Bool { [.point, .circle, .box, .arrow, .note, .clear].contains(self) }
    var terminal: Bool { self == .ask || self == .done }
    var input: Bool { !terminal && !marker && self != .wait }
    var targeted: Bool {
        [.click, .doubleClick, .rightClick, .move, .drag, .point, .circle, .box, .arrow].contains(self)
    }
    var name: String {
        switch self {
        case .doubleClick: return "Double-click"
        case .rightClick: return "Right-click"
        case .point: return "Point to"
        case .box: return "Outline"
        case .move: return "Move to"
        case .key: return "Press"
        case .type: return "Type"
        default: return rawValue.capitalized
        }
    }
}

/// Pixel locations use 0...1000 from top-left, independent of display scale.
/// A nonzero target ID resolves against exactly one observation.
struct Step: Codable, Equatable {
    var action: Action
    var text = ""
    var target = 0
    var x = -1
    var y = -1
    var endX = -1
    var endY = -1
    var reason = ""
    static func finish(_ message: String) -> Self { .init(action: .done, text: message) }
    func resolved(on scene: Scene) throws -> Intent {
        let useLocation = action.targeted || action == .scroll || action == .note
        let start = useLocation ? try scene.resolve(id: target, x: x, y: y, required: action.targeted) : nil
        let end = action == .drag || action == .arrow ? try scene.resolve(id: 0, x: endX, y: endY, required: true) : nil
        guard text.utf16.count <= 4000, reason.count <= 500 else {
            throw DiveError("The proposed action was too long. Try a shorter request.")
        }
        let value: String
        switch action {
        case .type: value = text
        case .click, .doubleClick, .rightClick, .drag, .move, .wait, .clear: value = ""
        default: value = text.trimmed
        }
        if [.type, .key, .open, .scroll, .note].contains(action) && value.isEmpty {
            throw DiveError("The planner returned an empty \(action.rawValue) action.")
        }
        if action == .type
            && value.unicodeScalars.contains(where: {
                CharacterSet.controlCharacters.contains($0) && $0.value != 10
            })
        {
            throw DiveError("Unexpected control characters in text.")
        }
        if action == .scroll && !["up", "down", "left", "right"].contains(value.lowercased()) {
            throw DiveError("Choose up, down, left or right to scroll.")
        }
        if action == .key { _ = try Chord(value) }
        if action == .open { try Safety.validateApp(value) }
        return Intent(
            action: action, text: value, start: start, end: end,
            reason: reason.isEmpty && value.isEmpty ? String(text.prefix(220)) : reason)
    }
}

struct Target: Equatable {
    let id: Int
    let label: String
    let bounds: CGRect
    var role: ControlRole? = nil
    var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    func contains(_ point: CGPoint) -> Bool { bounds.insetBy(dx: -3, dy: -3).contains(point) }
}
struct Scene {
    var app: String
    var bundle: String
    var pid: Int32
    var bounds: CGRect
    var targets: [Target]
    var jpeg: Data?
    var serial: UInt64 = 0
    var previous: Data?
    var cursor: CGPoint?
    var allowsRoleLookup = false

    func resolve(id: Int, x: Int, y: Int, required: Bool) throws -> Target? {
        guard id >= 0 else { throw DiveError("Invalid screen label.") }
        if id > 0 {
            guard let found = targets.first(where: { $0.id == id }), bounds.contains(found.center)
            else { throw DiveError("That screen label has changed. Please try again.") }
            return found
        }
        if !required && x == -1 && y == -1 { return nil }
        guard (0...1000).contains(x), (0...1000).contains(y), bounds.width >= 1, bounds.height >= 1 else {
            throw DiveError("The requested point is outside this display.")
        }
        let p = CGPoint(
            x: bounds.minX + CGFloat(x) / 1000 * (bounds.width - 1),
            y: bounds.minY + CGFloat(y) / 1000 * (bounds.height - 1))
        let label = targets.first { $0.contains(p) }?.label
        return Target(
            id: 0, label: label ?? "(\(x), \(y))", bounds: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2))
    }

    func find(_ name: String) throws -> Target {
        let query = name.searchKey
        guard !query.isEmpty else { throw DiveError("Name a visible label.") }
        let matches = targets.filter { $0.label.searchKey == query }
        let candidates = matches.isEmpty ? targets.filter { $0.label.searchKey.contains(query) } : matches
        if candidates.isEmpty {
            throw DiveError("I couldn’t see “\(name)”. Try its exact label, or scroll it into view.")
        }
        if candidates.count > 1 {
            throw DiveError("I found \(candidates.count) matches for “\(name)”. Use a longer label or a location.")
        }
        return candidates[0]
    }

    var descriptionForModel: String {
        let lines = targets.prefix(85).map { t in
            let x = Int(1000 * (t.center.x - bounds.minX) / max(1, bounds.width))
            let y = Int(1000 * (t.center.y - bounds.minY) / max(1, bounds.height))
            return "\(t.id) @\(x),\(y) \(String(t.label.prefix(84)))"
        }
        return String((["Foreground: \(app)"] + lines).joined(separator: "\n").prefix(3600))
    }
}
struct Intent: Equatable {
    let action: Action
    let text: String
    let start: Target?
    let end: Target?
    let reason: String

    var summary: String {
        if action.terminal { return text }
        var detail = start.map { "“\($0.label)”" } ?? ""
        if let end { detail += " → \(end.label)" }
        if !text.isEmpty { detail += (detail.isEmpty ? "" : " · ") + text }
        return "\(action.name) \(detail)".trimmed
    }
    var focus: CGPoint? { start?.center }
    func repeats(_ other: Intent) -> Bool {
        guard action == other.action else { return false }
        if let a = start, let b = other.start, action.targeted {
            return a.label == b.label || hypot(a.center.x - b.center.x, a.center.y - b.center.y) < 40
        }
        return text == other.text
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var searchKey: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .components(separatedBy: .punctuationCharacters.union(.whitespacesAndNewlines))
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
}
func sleepMS(_ milliseconds: Int) async throws {
    try await Task.sleep(nanoseconds: UInt64(max(0, milliseconds)) * 1_000_000)
}
