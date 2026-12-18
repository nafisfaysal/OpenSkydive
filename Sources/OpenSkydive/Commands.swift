import Foundation

/// A fast local path for explicit commands. Either the entire sequence parses,
/// or none of it executes. Quoted dictation can contain the word “then”.
struct Command: Equatable {
    var step: Step
    var name: String?
    var destination: String?
    var literal = false

    func resolve(_ scene: Scene) throws -> Step {
        var result = step
        if let name { result.target = try scene.find(name).id }
        if let destination {
            let end = try scene.find(destination).center
            result.endX = Int(1000 * (end.x - scene.bounds.minX) / scene.bounds.width)
            result.endY = Int(1000 * (end.y - scene.bounds.minY) / scene.bounds.height)
        }
        return result
    }
    var needsLabels: Bool { name != nil || destination != nil }

    static func parse(_ raw: String) -> [Command]? {
        let value = raw.trimmed.replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"")
        guard !value.isEmpty else { return nil }
        var segments = [String]()
        var start = value.startIndex
        let regex = try! NSRegularExpression(pattern: #"(?i),?\s+(?:and\s+)?then\s+|;\s+"#)
        for match in regex.matches(in: value, range: NSRange(value.startIndex..., in: value)) {
            guard let range = Range(match.range, in: value),
                value[start..<range.lowerBound].filter({ $0 == "\"" }).count % 2 == 0
            else { continue }
            segments.append(String(value[start..<range.lowerBound]))
            start = range.upperBound
        }
        segments.append(String(value[start...]))
        guard segments.count <= 16 else { return nil }
        let commands = segments.compactMap(one)
        return commands.count == segments.count ? commands : nil
    }

    private static func one(_ source: String) -> Command? {
        var raw = source.trimmed
        if raw.lowercased().hasPrefix("please ") { raw = String(raw.dropFirst(7)) }
        let lower = raw.lowercased()
        if ["clear", "clear marks", "clear annotations", "clear drawings"].contains(lower) {
            return Command(step: .init(action: .clear))
        }
        if lower == "wait" { return Command(step: .init(action: .wait)) }
        if ["scroll down", "scroll up", "scroll left", "scroll right"].contains(lower) {
            return Command(step: .init(action: .scroll, text: String(lower.dropFirst(7))))
        }
        // A punctuated RU transcript can take the same local path as "scroll down".
        var phrase = lower
        if let last = phrase.last, ".!".contains(last) { phrase.removeLast() }
        let words = phrase.split(separator: " ")
        if words.count == 2, ["прокрути", "листай", "пролистай"].contains(String(words[0])),
            let direction = ["вниз": "down", "вверх": "up", "влево": "left", "вправо": "right"][String(words[1])]
        {
            return Command(step: .init(action: .scroll, text: direction))
        }
        let phrases: [(String, Action)] = [
            ("type ", .type), ("press ", .key), ("note ", .note), ("open ", .open), ("launch ", .open),
            ("double click ", .doubleClick), ("double-click ", .doubleClick), ("right click ", .rightClick),
            ("right-click ", .rightClick), ("click on ", .click), ("click ", .click), ("circle ", .circle),
            ("point to ", .point), ("highlight ", .box), ("outline ", .box), ("move to ", .move),
            ("draw an arrow from ", .arrow), ("drag ", .drag),
        ]
        for (prefix, action) in phrases where lower.hasPrefix(prefix) {
            var tail = String(raw.dropFirst(prefix.count)).trimmed
            let quoted = tail.hasPrefix("\"") && tail.hasSuffix("\"") && tail.count >= 2
            if quoted { tail = String(tail.dropFirst().dropLast()) }
            guard !tail.isEmpty else { return nil }
            if !quoted && action != .type && action != .note
                && tail.range(of: #"(?i)\s+(?:and|in|with|for|from|on|into|using)\s+"#, options: .regularExpression)
                    != nil
            {
                return nil
            }
            switch action {
            case .type, .note:
                return Command(step: .init(action: action, text: tail))
            case .open:
                guard (try? Safety.validateApp(tail)) != nil else { return nil }
                return Command(step: .init(action: action, text: tail))
            case .key:
                guard (try? Chord(tail)) != nil else { return nil }
                return Command(step: .init(action: action, text: tail))
            case .drag, .arrow:
                guard let r = tail.range(of: " to ", options: .caseInsensitive) else { return nil }
                return Command(
                    step: .init(action: action), name: String(tail[..<r.lowerBound]),
                    destination: String(tail[r.upperBound...]))
            default:
                return Command(step: .init(action: action), name: tail, literal: quoted)
            }
        }
        return nil
    }
}
