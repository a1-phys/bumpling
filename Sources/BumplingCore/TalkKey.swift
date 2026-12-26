import Foundation

/// The key held to talk: one modifier, a function key, or a shortcut such as ⌃Space.
public struct TalkKey: Codable, Equatable {
    public let keyCode: UInt16
    public let modifiers: Set<KeyPress.Modifier>
    public let name: String

    /// Modifier keys that work alone. `mask` tells left from right in an event's flags.
    public static let modifierKeys: [UInt16: (name: String, mask: UInt)] = [
        61: ("right ⌥", 0x40), 54: ("right ⌘", 0x10), 60: ("right ⇧", 0x04), 62: ("right ⌃", 0x2000),
        59: ("left ⌃", 0x01), 63: ("fn", 0x800000),
    ]
    private static let leftModifiers: Set<UInt16> = [55, 56, 58]
    public static let functionKeys: [UInt16: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    public static let standard = TalkKey(keyCode: 61, modifiers: [], name: "right ⌥")

    public var isModifier: Bool { Self.modifierKeys[keyCode] != nil }

    public enum Choice: Equatable {
        case key(TalkKey)
        case unsuitable(String)  // why not
    }

    /// `character` is what the key types on this keyboard, such as "k".
    public static func choose(keyCode: UInt16, modifiers: Set<KeyPress.Modifier>, character: String) -> Choice {
        if let key = modifierKeys[keyCode] { return .key(TalkKey(keyCode: keyCode, modifiers: [], name: key.name)) }
        if leftModifiers.contains(keyCode) {
            return .unsuitable("Use the one on the right, so normal typing doesn't set it off.")
        }
        let label = functionKeys[keyCode] ?? (keyCode == 49 ? "Space" : character.uppercased())
        if functionKeys[keyCode] == nil && modifiers.subtracting([.shift]).isEmpty {
            return .unsuitable("Add ⌃, ⌥ or ⌘, or \(label) would stop working in other apps.")
        }
        if modifiers == [.command] || modifiers == [.command, .shift] {
            return .unsuitable("Other apps already use ⌘ shortcuts like that. Try ⌃ or ⌥.")
        }
        let symbols = KeyPress.Modifier.allCases.filter(modifiers.contains).map(\.symbol).joined()
        return .key(TalkKey(keyCode: keyCode, modifiers: modifiers, name: symbols + label))
    }
}
