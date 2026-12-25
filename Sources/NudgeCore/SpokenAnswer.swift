import Foundation

/// Understands a spoken yes or no. Strict about yes, generous about no.
public enum SpokenAnswer {
    case yes, no

    private static let refusals: Set = ["no", "nope", "nah", "not", "dont", "stop", "cancel", "wait", "never"]
    private static let approvals: Set = ["yes", "yeah", "yep", "allow", "do it", "go ahead"]
    private static let extras: Set = ["please", "it", "that", "do", "go", "ahead"]

    /// Returns nil when it isn't clearly either, so the question stays on screen.
    public init?(_ speech: String) {
        let words = speech.lowercased().filter { $0 != "'" && $0 != "’" }.split { !$0.isLetter }.map(String.init)
        if !Self.refusals.isDisjoint(with: words) {
            self = .no
            return
        }
        let hasApproval = !Self.approvals.isDisjoint(with: words) || Self.approvals.contains(words.joined(separator: " "))
        // Every word has to fit, so "yesterday" or "yes and delete the rest" don't count.
        guard hasApproval, words.allSatisfy({ Self.approvals.contains($0) || Self.extras.contains($0) }) else { return nil }
        self = .yes
    }
}
