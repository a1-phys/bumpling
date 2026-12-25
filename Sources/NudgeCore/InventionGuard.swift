import Foundation

/// Cuts anything the model made up, by checking its steps against the words the person said.
public enum InventionGuard {
    static let neededShare = 0.6
    static let sendingWords: Set = [
        "return", "enter", "send", "text", "message", "tell", "reply", "email", "search", "go", "submit", "line",
    ]

    /// Keeps the plan up to the first invented text, then drops any made-up clicks left at the end.
    public static func check(_ steps: [Step], against request: String) -> [Step] {
        let said = Set(words(request))
        if steps.contains(where: { $0.action == .open && !isExpected($0.target, given: said) }) { return [] }
        // Sums are rewritten as symbols, so only their digits could be compared, and "twelve" isn't "12".
        let end = steps.firstIndex { $0.action == .type && !isMostly(words($0.text), in: said) } ?? steps.count
        var kept = Array(steps[..<end])
        // Return is only a sensible last step when they asked to send, enter or go to something.
        while said.isDisjoint(with: sendingWords), kept.count > 1, kept.last.map(isReturn) == true {
            kept.removeLast()
        }
        while end < steps.count, let last = kept.last, last.action != .open, !isMostly(words(last.target), in: said) {
            kept.removeLast()
        }
        return kept
    }

    private static func isReturn(_ step: Step) -> Bool { step.action == .key && KeyPress(step.target)?.key == "return" }

    /// Whether they named this app, or asked for something it's obviously for.
    private static func isExpected(_ app: String, given said: Set<String>) -> Bool {
        !said.isDisjoint(with: words(app)) || !said.isDisjoint(with: purposes[app.lowercased()] ?? [])
    }

    private static func isMostly(_ words: [String], in said: Set<String>) -> Bool {
        words.isEmpty || Double(words.filter(said.contains).count) / Double(words.count) >= neededShare
    }

    private static let purposes: [String: Set<String>] = [
        "calculator": said("what much many work take add plus minus times divide divided split multiply percent sum half quarter off"),
        "reminders": said("remind reminder"),
        "messages": said("text message tell"),
        "notes": said("note"),
        "mail": said("email"),
        "calendar": said("event appointment meeting schedule"),
        "music": said("song play"),
    ]

    private static func said(_ words: String) -> Set<String> { Set(words.split(separator: " ").map(String.init)) }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init)
    }
}
