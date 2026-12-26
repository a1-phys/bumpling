import Foundation

/// Reads the model's plan, where each line is an instruction such as `type into Name: hello`.
public enum PlanReader {
    public struct Problem: LocalizedError {
        public let errorDescription: String?
    }

    public static func steps(from lines: [String]) throws -> [Step] {
        // The model sometimes gets stuck repeating empty lines after the real plan.
        let isEmpty = { (line: String) in line.trimmingCharacters(in: .whitespaces).lowercased() == "type:" }
        var steps = try lines.prefix { !isEmpty($0) }.flatMap(read)
        // "Open the calculator and work out…" would otherwise open it twice.
        steps = steps.enumerated().filter { $0.offset == 0 || $0.element != steps[$0.offset - 1] || $0.element.action != .open }.map(\.element)
        if let problem = steps.lazy.compactMap(\.problem).first { throw Problem(errorDescription: problem) }
        return steps
    }

    public static func withoutFillers(_ request: String) -> String {
        request.replacing(#/\b(um+|uh+|erm*|hmm+)\b[,.]? ?/#.ignoresCase(), with: "")
    }

    static func read(_ line: String) throws -> [Step] {
        let line = line.trimmingCharacters(in: .whitespaces)
        let verb = line.prefix { $0.isLetter }.lowercased()
        let rest = line.dropFirst(verb.count).trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        switch verb {
        case "open": return [Step(action: .open, target: tidy(rest), text: "")]
        case "click": return [Step(action: .click, target: tidy(rest), text: "")]
        case "press":  // people also say "press" for buttons
            let name = tidy(rest)
            return [Step(action: KeyPress(name) == nil ? .click : .key, target: name, text: "")]
        case "search": return [Step(action: .search, target: "", text: tidy(rest))]
        case "calculate": return try calculate(rest)
        case "type":
            guard rest.lowercased().hasPrefix("into "), let colon = rest.firstIndex(of: ":") else {
                return [Step(action: .type, target: "", text: rest)]
            }
            let field = rest[..<colon].dropFirst(5)
            let text = rest[rest.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            return [Step(action: .type, target: tidy(String(field)), text: text)]
        default: throw Problem(errorDescription: "I couldn't work that out. Try saying it another way.")
        }
    }

    private static func calculate(_ sum: String) throws -> [Step] {
        let symbols = ["×": "*", "x": "*", "÷": "/", "−": "-", "=": "", ",": "", " ": ""]
        let keys = symbols.reduce(sum.lowercased()) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
        guard keys.contains(where: \.isNumber), keys.allSatisfy({ $0.isNumber || "+-*/.()%".contains($0) }) else {
            throw Problem(errorDescription: "I couldn't turn that into a sum.")
        }
        return [
            Step(action: .open, target: "Calculator", text: ""),
            Step(action: .key, target: "escape", text: ""),  // clears the last sum
            Step(action: .type, target: "", text: keys + "="),
        ]
    }

    private static func tidy(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”. "))
    }
}
