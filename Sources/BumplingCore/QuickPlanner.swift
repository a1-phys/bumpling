import Foundation

/// Understands simple commands without the AI model, which makes them instant and exact.
public enum QuickPlanner {
    /// Returns nil unless it understands every part of the request.
    public static func plan(_ request: String) -> [Step]? {
        let request = tidy(request)
        if let corrected = correction(in: request) { return plan(corrected) }
        if request.contains(#/\b(no|not|sorry|wait|actually|instead)\b/#.ignoresCase()) { return nil }

        var steps: [Step] = [], isFilling = false
        for part in parts(of: request) {
            // In "put Ali in first name and Khan in last name", the second part means "put" too.
            guard let step = read(part) ?? (isFilling ? read("put " + part) : nil) else { return nil }
            isFilling = step.action == .type && !step.target.isEmpty
            steps.append(step)
        }
        return steps.isEmpty ? nil : steps
    }

    private static func tidy(_ request: String) -> String {
        request
            .replacing(#/^\s*(hey |ok |okay )?(bumpling[, ]+)?((can|could|would) you |please |i want you to )*/#.ignoresCase(), with: "")
            .replacing(#/[\s,]*(please|for me|thanks)?[.!?\s]*$/#.ignoresCase(), with: "")
    }

    /// For "not Mail, open Photos" only the last part counts, as long as it makes sense alone.
    private static func correction(in request: String) -> String? {
        guard !request.contains(#/\b(and|then)\b/#.ignoresCase()),
            request.contains(#/\b(no|not|sorry|wait|actually)\b/#.ignoresCase()),
            let last = request.split(separator: ",").last.map({ $0.trimmingCharacters(in: .whitespaces) }),
            last != request, read(last) != nil
        else { return nil }
        return last
    }

    private static func parts(of request: String) -> [String] {
        request.replacing(#/,?\s+(and then|and|then)\s+|,\s+/#.ignoresCase(), with: "\n")
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func read(_ part: String) -> Step? {
        if let shortcut = shortcuts.first(where: { part.wholeMatch(of: $0.pattern) != nil }) {
            return Step(action: .key, target: shortcut.key, text: "")
        }
        if part.wholeMatch(of: #/(open|make|start|click)( a| the)? new tab/#.ignoresCase()) != nil {
            return Step(action: .click, target: "New Tab", text: "")
        }
        if let match = part.wholeMatch(of: #/(?:open|launch|switch to)(?: up)?(?: the)? ([\w.+-]+(?: [\w.+-]+){0,2}?)(?: app)?/#.ignoresCase()) {
            let name = String(match.1)
            let isAnApp = name.wholeMatch(of: #/(a|an|my|new|it|this|that)\b.*/#.ignoresCase()) == nil
            return isAnApp ? Step(action: .open, target: name, text: "") : nil
        }
        if let match = part.wholeMatch(of: #/(?:click|press|hit|tap|choose|select)(?: on)?(?: the)? (.+?)(?: button| link| tab| key)?/#.ignoresCase()) {
            let name = String(match.1)
            return Step(action: KeyPress(name) == nil ? .click : .key, target: name, text: "")
        }
        if let match = part.wholeMatch(of: #/(?:search|search for|search the web for|search google for|google|look up) (.+)/#.ignoresCase()) {
            let words = String(match.1).replacing(#/^for /#.ignoresCase(), with: "")
            return Step(action: .search, target: "", text: words)
        }
        if let match = part.wholeMatch(of: #/(?:put|enter|type|write) (.+) (?:in|into)(?: the)? (.+?)( field| box| bar)?/#.ignoresCase()) {
            let isField = match.3 != nil || part.lowercased().hasPrefix("put ") || part.lowercased().hasPrefix("enter ")
            if isField { return Step(action: .type, target: String(match.2), text: String(match.1)) }
        }
        if let match = part.wholeMatch(of: #/(?:type|write)(?: in| out)? (.+)/#.ignoresCase()) {
            let text = String(match.1)
            // "Write a letter" asks for something to be composed, not for those words.
            let isLiteral = text.wholeMatch(of: #/(a|an|me|my|about|some|something)\b.*/#.ignoresCase()) == nil
            return isLiteral ? Step(action: .type, target: "", text: capitalised(text)) : nil
        }
        return nil
    }

    /// Leaves web addresses alone.
    private static func capitalised(_ text: String) -> String {
        text.contains(" ") || !text.contains(".") ? text.prefix(1).uppercased() + text.dropFirst() : text
    }

    private static let shortcuts: [(pattern: Regex<AnyRegexOutput>, key: String)] = [
        ("(scroll|go|page)( back)? down( a bit| a little| the page)?", "page down"),
        ("(scroll|go|page)( back)? up( a bit| a little| the page)?", "page up"),
        ("(scroll|go)( back)? (up )?to the top( of .+)?", "command up"),
        ("(scroll|go) (down )?to the bottom( of .+)?", "command down"),
        ("undo( that| it)?", "command z"),
        ("redo( that| it)?", "command shift z"),
        ("save( this| that| it)?", "command s"),
        ("copy( this| that| it)?", "command c"),
        ("paste( this| that| it)?", "command v"),
        ("select (all|everything)", "command a"),
        ("close( this| the)? (window|tab)", "command w"),
        ("make (it|this|that) bold", "command b"),
        ("make (it|this|that) italics?", "command i"),
        ("make (it|this|that) underlined?|underline (it|this|that)", "command u"),
    ].map { (try! Regex($0.0).ignoresCase(), $0.1) }
}
