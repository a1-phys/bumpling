import Foundation

public enum Action {
    case open, click, type, key
    case search  // the web
}

/// One thing to do, as the model planned it.
public struct Step: Equatable {
    public let action: Action
    public let target: String
    public let text: String

    public init(action: Action, target: String, text: String) {
        self.action = action
        self.target = target.trimmingCharacters(in: .whitespacesAndNewlines)
        // A line break can send a message, so typed text never contains one. Pressing Return is its own step.
        self.text = text.components(separatedBy: .newlines).joined(separator: " ")
    }

    public var summary: String {
        switch action {
        case .open: "Open \(target)"
        case .click: "Click \(target)"
        case .type: target.isEmpty ? "Type “\(text)”" : "Type “\(text)” in \(target)"
        case .key: "Press \(KeyPress(target)?.name ?? target)"
        case .search: "Search the web for “\(text)”"
        }
    }

    /// Why this step can't be done at all, or nil if it makes sense.
    public var problem: String? {
        switch action {
        case .open where target.isEmpty: "The plan didn't say which app to open."
        case .click where target.isEmpty: "The plan didn't say what to click."
        case .type where text.isEmpty: "The plan didn't say what to type."
        case .search where text.isEmpty: "The plan didn't say what to search for."
        case .key where KeyPress(target) == nil: "I don't know the key “\(target)”."
        default: nil
        }
    }
}
