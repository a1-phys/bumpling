import Foundation

/// Finds the control someone means when they say its name.
public enum Matcher {
    public enum Result: Equatable {
        case sure(Int)
        case unsure([Int])  // best first
    }

    static let fillers: Set = [
        "the", "a", "an", "button", "field", "box", "menu", "item", "tab", "link", "icon", "option", "on", "in", "to",
    ]
    static let sureScore = 0.85
    static let possibleScore = 0.3
    static let maxCandidates = 12

    public static func find(_ target: String, in labels: [String]) -> Result {
        let wanted = normalise(target)
        let scored = labels.enumerated()
            .map { (index: $0.offset, score: score(wanted, normalise($0.element))) }
            .filter { $0.score >= possibleScore }
            .sorted { ($0.score, -$0.index) > ($1.score, -$1.index) }
        guard let best = scored.first else { return .unsure([]) }
        let rivals = scored.dropFirst().filter { $0.score == best.score && labels[$0.index] != labels[best.index] }
        if best.score >= sureScore && rivals.isEmpty { return .sure(best.index) }
        return .unsure(scored.prefix(maxCandidates).map(\.index))
    }

    static func normalise(_ text: String) -> String {
        let words = text.lowercased()
            .replacingOccurrences(of: "…", with: "")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
        let meaningful = words.filter { !fillers.contains($0) }
        let kept = meaningful.isEmpty ? words : meaningful
        return kept.isEmpty ? text.trimmingCharacters(in: .whitespaces) : kept.joined(separator: " ")
    }

    /// 1 for the same name, 0 for nothing in common.
    static func score(_ wanted: String, _ label: String) -> Double {
        guard !wanted.isEmpty, !label.isEmpty else { return 0 }
        if wanted == label { return 1 }
        let a = Set(wanted.split(separator: " ")), b = Set(label.split(separator: " "))
        let shared = Double(a.intersection(b).count)
        let overlap = 0.9 * shared / Double(max(a.count, b.count))
        let contained = a.isSubset(of: b) || b.isSubset(of: a) ? 0.5 + 0.3 * shared / Double(max(a.count, b.count)) : 0
        return max(overlap, contained, similarity(wanted, label))
    }

    /// How alike two names are letter by letter, which catches words that were misheard.
    static func similarity(_ a: String, _ b: String) -> Double {
        let a = Array(a), b = Array(b)
        guard min(a.count, b.count) >= 3 else { return 0 }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...b.count {
                let next = min(row[j] + 1, row[j - 1] + 1, diagonal + (a[i - 1] == b[j - 1] ? 0 : 1))
                diagonal = row[j]
                row[j] = next
            }
        }
        let alike = 1 - Double(row[b.count]) / Double(max(a.count, b.count))
        return alike >= 0.6 ? alike : 0
    }
}
