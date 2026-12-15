import Foundation

/// A shortcut can select an existing ID in the current observation. It never
/// generates coordinates, changes review policy or carries a target across frames.
enum ExactLabel {
    private static let actions: Set<Action> = [.click, .doubleClick, .rightClick, .point, .circle, .box]
    private static let descriptors: Set<String> = ["button", "field", "tab", "link", "checkbox", "menu"]

    private static func spelling(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Parse only a whole, single English request. Other goals stay intact for
    /// the planner, including instructions with negation or multiple clauses.
    static func polite(_ goal: String) -> Command? {
        var text = goal.trimmed
        guard text.count <= 160, !text.contains(where: \.isNewline),
            let prefix = text.range(of: #"(?i)^(?:can|could|would|will)\s+you\s+"#, options: .regularExpression)
        else { return nil }
        text.removeSubrange(prefix)
        if let last = text.last, ".?!".contains(last) { text.removeLast() }
        guard let commands = Command.parse(text), commands.count == 1, let command = commands.first,
            actions.contains(command.step.action), let name = command.name,
            name.range(of: #"^[\p{L}\p{M}\p{N}]+(?:[ -][\p{L}\p{M}\p{N}]+){0,7}$"#, options: .regularExpression) != nil,
            name.range(
                of: #"(?i)\b(?:and|or|then|not|never|unless|if|except|instead|but|without|before|after|when|while)\b"#,
                options: .regularExpression) == nil
        else { return nil }
        return command
    }

    /// Consider literal wording as well as common spoken UI descriptions.
    /// If both “Save” and “Save button” are visible, asking for “Save button”
    /// is ambiguous. Explicit quotation always requests the literal label.
    private static func variants(_ name: String, literal: Bool) -> Set<String> {
        var value = spelling(name)
        var names: Set<String> = [value]
        guard !literal else { return names }
        // SpeechTranscriber can add sentence punctuation after the label.
        if let last = value.last, ".?!".contains(last) {
            value.removeLast()
            names.insert(value)
        }
        let bare = value.hasPrefix("the ") ? String(value.dropFirst(4)) : value
        guard !descriptors.contains(bare) else { return names }
        names.insert(bare)
        if let last = value.split(separator: " ").last, descriptors.contains(String(last)) {
            for candidate in [value, bare] where candidate.count > last.count {
                names.insert(String(candidate.dropLast(last.count + 1)))
            }
        }
        return names
    }

    /// Loose keys only detect competing spellings. Accepting a target requires
    /// the original punctuation and accents too, unlike general label search.
    static func match(_ name: String, on scene: Scene, literal: Bool = true) throws -> Target? {
        guard scene.targets.count < Pixels.maxTargets else { return nil }
        let names = variants(name, literal: literal)
        let keys = Set(names.map(\.searchKey)).subtracting([""])
        let matches = scene.targets.filter { keys.contains($0.label.searchKey) }
        guard let match = matches.first else { return nil }
        guard matches.count == 1, names.contains(spelling(match.label)) else {
            throw DiveError("The label “\(name)” is ambiguous. Specify a location or quote its exact text.")
        }
        guard match.label.count < Pixels.maxLabelLength, match.id > 0,
            scene.targets.filter({ $0.id == match.id }).count == 1,
            !match.bounds.isEmpty, scene.bounds.contains(match.center)
        else { throw DiveError("That screen label is incomplete. Check the screen and try again.") }
        return match
    }

    static func resolve(_ command: Command, on scene: Scene) throws -> Step? {
        guard actions.contains(command.step.action), let name = command.name, command.destination == nil,
            let match = try match(name, on: scene, literal: command.literal)
        else { return nil }
        var step = command.step
        step.target = match.id
        return step
    }

    /// A planner ID alone is insufficient. Require a named control in the
    /// original goal, an unambiguous ID and no competing coordinate proposal.
    static func confirms(_ step: Step, goal: String, on scene: Scene) throws -> Bool {
        guard actions.contains(step.action), step.target > 0, step.x == -1, step.y == -1,
            step.endX == -1, step.endY == -1,
            let target = scene.targets.first(where: { $0.id == step.target })
        else { return false }
        let label = spelling(target.label)
        let escaped = NSRegularExpression.escapedPattern(for: label)
        let controls = descriptors.sorted().joined(separator: "|")
        let phrase = #"(?:^|\bthe )"# + escaped + " (?:" + controls + #")\b"#
        let request = spelling(goal)
        guard let range = request.range(of: phrase, options: .regularExpression) else { return false }
        // Local planners sometimes put a rationale in the text of a click.
        // If present, it must independently name the same control.
        let explanation = spelling(step.text)
        guard
            explanation.isEmpty || explanation == label
                || explanation.range(of: phrase, options: .regularExpression) != nil
        else { return false }
        return try match(String(request[range]), on: scene, literal: false)?.id == step.target
    }
}
