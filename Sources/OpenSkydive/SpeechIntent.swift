import Foundation

/// A local text heuristic for continuous listening. It cannot identify the
/// speaker, so even a clear request still goes through the normal review policy.
enum SpeechIntent: Equatable {
    case ignore
    case stop
    case request(String)

    static func classify(
        _ text: String, locale: String, holding: Bool, requireCanopy: Bool, hasHistory: Bool
    ) -> Self {
        let raw = text.trimmed
        guard !raw.isEmpty else { return .ignore }
        if SpeechBoundary.stops(raw) { return .stop }
        if holding { return .request(raw) }

        let english = locale.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first == "en"
        guard english || requireCanopy else { return .request(raw) }

        let addressed = afterAddress(raw)
        guard addressed != nil || !requireCanopy else { return .ignore }
        let request = addressed ?? raw
        guard !request.isEmpty else { return .ignore }
        if addressed != nil && SpeechBoundary.stops(request) { return .stop }
        if english && !looksLikeRequest(request, hasHistory: hasHistory) { return .ignore }
        return .request(request)
    }

    // Endpointing and dispatch must parse the same instruction. Match a
    // whole leading word and preserve capitalization and quoted text.
    static func afterAddress(_ raw: String) -> String? {
        let name = "canopy"
        guard raw.prefix(name.count).lowercased() == name else { return nil }
        let suffix = raw.dropFirst(name.count)
        if let first = suffix.first, !isSeparator(first) { return nil }
        return String(suffix.drop(while: isSeparator))
    }

    private static func isSeparator(_ character: Character) -> Bool {
        character.isWhitespace || ",.:!?，。！？、".contains(character)
    }

    private static let verbs: Set<Substring> = [
        "add", "align", "apply", "archive", "arrange", "change", "check", "choose", "circle", "clear", "click",
        "close", "compare", "continue", "copy", "create", "cut", "delete", "describe", "disable", "download", "draft",
        "drag",
        "draw", "edit", "enable", "explain", "export", "fill", "filter", "find", "fix", "focus", "format", "get",
        "give", "go", "help", "highlight", "insert", "launch", "list", "look", "make", "mark", "move", "navigate",
        "note", "open", "outline", "paste", "pause", "play", "point", "press", "put", "read", "redo", "refresh",
        "remove",
        "rename",
        "replace", "resize", "review", "run", "save", "scroll", "search", "select", "send", "set", "show", "sort",
        "star", "summarize", "switch", "take", "tell", "toggle", "translate", "turn", "type", "underline", "use",
        "undo", "wait", "write", "zoom",
    ]

    private static func looksLikeRequest(_ request: String, hasHistory: Bool) -> Bool {
        // Only inspect the start. In particular, never extract actions from
        // phrases such as “she said click Star” or remove a negation.
        guard request.first?.isLetter == true else { return false }
        let key = request.searchKey
        if hasHistory
            && [
                "again", "bigger", "smaller", "the other one", "the first one", "the second one",
                "the last one", "the one on the left", "the one on the right",
            ].contains(key)
        {
            return true
        }
        var words = key.split(separator: " ")[...]
        if words.first == "and" { words = words.dropFirst() }
        if let first = words.first, ["ok", "okay", "yes", "yeah"].contains(first) { words = words.dropFirst() }
        if let first = words.first, ["then", "now", "instead", "actually"].contains(first) {
            words = words.dropFirst()
        }
        if let first = words.first, ["can", "could", "would", "will"].contains(first),
            words.dropFirst().first == "you"
        {
            words = words.dropFirst(2)
        } else if words.starts(with: ["i", "want", "you", "to"]) || words.starts(with: ["i", "need", "you", "to"]) {
            words = words.dropFirst(4)
        }
        if words.first == "please" { words = words.dropFirst() }
        guard let first = words.first else { return false }
        if words.count == 1 { return ["clear", "wait", "undo", "redo", "continue", "refresh"].contains(first) }
        let second = words[words.startIndex + 1]
        if ["double", "right"].contains(first) { return second == "click" && words.count >= 3 }
        if ["what", "where", "which", "how", "why"].contains(first) {
            return words.count >= 3
                && ["is", "s", "are", "do", "does", "can", "should", "would", "button", "menu", "tab"]
                    .contains(second)
        }
        return verbs.contains(first)
    }
}
