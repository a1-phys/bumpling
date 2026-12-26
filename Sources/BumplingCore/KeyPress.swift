import Foundation

/// A key or shortcut such as "return" or "command shift n".
public struct KeyPress: Equatable {
    public enum Modifier: String, CaseIterable, Codable {
        case control, option, shift, command

        public var symbol: String {
            switch self {
            case .control: "⌃"
            case .option: "⌥"
            case .shift: "⇧"
            case .command: "⌘"
            }
        }
    }

    public let key: String
    public let modifiers: Set<Modifier>

    public static let namedKeys: [String: UInt16] = [
        "return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "page up": 116, "page down": 121, "home": 115, "end": 119,
    ]
    static let otherNames = [
        "enter": "return", "esc": "escape", "backspace": "delete", "spacebar": "space",
        "cmd": "command", "ctrl": "control", "alt": "option",
        "pageup": "page up", "pagedown": "page down",
    ]

    public init?(_ description: String) {
        let ignored: Set = ["key", "arrow", "the", "press", "and"]
        let words = description.lowercased()
            .replacingOccurrences(of: "⌘", with: "command ")
            .replacingOccurrences(of: "⇧", with: "shift ")
            .split { $0 == " " || $0 == "+" || $0 == "-" }
            .map { Self.otherNames[String($0)] ?? String($0) }
            .filter { !ignored.contains($0) }
        modifiers = Set(words.compactMap(Modifier.init))
        key = words.filter { Modifier(rawValue: $0) == nil }.joined(separator: " ")
        guard Self.namedKeys[key] != nil || (key.count == 1 && !modifiers.isEmpty) else { return nil }
    }

    public var name: String {
        Modifier.allCases.filter(modifiers.contains).map(\.symbol).joined() + key.capitalized
    }
}
