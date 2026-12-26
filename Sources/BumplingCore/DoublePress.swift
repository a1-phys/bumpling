import Foundation

/// Spots the same key being pressed twice quickly.
public struct DoublePress {
    public static let window: TimeInterval = 0.6
    private var last: TimeInterval?

    public init() {}

    public mutating func press(at time: TimeInterval) -> Bool {
        defer { last = time }
        guard let last else { return false }
        return time - last <= Self.window
    }
}
