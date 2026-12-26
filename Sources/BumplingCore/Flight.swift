import CoreGraphics
import Foundation

/// A curved path between two points on screen.
public struct Flight: Equatable {
    public let start: CGPoint
    public let end: CGPoint
    public let duration: TimeInterval

    public init(from start: CGPoint, to end: CGPoint) {
        self.start = start
        self.end = end
        let distance = hypot(end.x - start.x, end.y - start.y)
        duration = distance < 2 ? 0 : min(0.6, 0.28 + distance / 3000)
    }

    public func point(at time: TimeInterval) -> CGPoint {
        guard duration > 0 else { return end }
        let linear = min(max(time / duration, 0), 1)
        let t = linear * linear * (3 - 2 * linear)  // starts and lands gently
        let bend = CGPoint(x: (start.x + end.x) / 2, y: min(start.y, end.y) - abs(end.x - start.x) * 0.12 - 30)
        func along(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat) -> CGFloat { (1 - t) * (1 - t) * a + 2 * (1 - t) * t * b + t * t * c }
        return CGPoint(x: along(start.x, bend.x, end.x), y: along(start.y, bend.y, end.y))
    }

    /// Points a second, used to stretch whatever is flying.
    public func velocity(at time: TimeInterval) -> CGVector {
        let gap = 1.0 / 120
        let before = point(at: time - gap), after = point(at: time + gap)
        return CGVector(dx: (after.x - before.x) / (gap * 2), dy: (after.y - before.y) / (gap * 2))
    }
}
