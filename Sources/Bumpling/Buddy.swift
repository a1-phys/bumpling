import SwiftUI

/// Bumpling's character: a soft blob of light with eyes.
struct Buddy: View {
    let mood: Mood
    var level: Float = 0
    var looking: CGVector = .zero  // from -1 to 1
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        TimelineView(.animation(minimumInterval: isBusy ? nil : 1 / 15, paused: isStill)) { timeline in
            BuddyFrame(mood: mood, level: level, looking: looking, time: timeline.date.timeIntervalSinceReferenceDate)
        }
        .accessibilityHidden(true)
    }

    /// It can sit on screen all day, so it only moves at full speed when something is happening.
    private var isBusy: Bool { ![.calm, .happy, .sad].contains(mood) }
}

/// The character at one moment. Everything depends only on `time`, so it can also be drawn frame by frame.
struct BuddyFrame: View {
    let mood: Mood
    var level: Float = 0
    var looking: CGVector = .zero
    let time: TimeInterval

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) * 0.31  // leaves room for the glow
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let body = blob(center: center, radius: radius)

            // Gradients rather than blurs, which are far too much work for something that's always on screen.
            let halo = radius * 1.6
            let light = mood.colors[1].opacity(0.6 + Double(level) * 0.35)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo, width: halo * 2, height: halo * 2)),
                with: .radialGradient(
                    Gradient(colors: [light, light.opacity(0.3), .clear]), center: center, startRadius: radius * 0.85, endRadius: halo))

            context.fill(
                body,
                with: .linearGradient(
                    Gradient(colors: mood.colors), startPoint: CGPoint(x: center.x - radius, y: center.y - radius),
                    endPoint: CGPoint(x: center.x + radius, y: center.y + radius)))
            shine(in: context, body: body, center: center, radius: radius)
            eyes(in: context, center: center, radius: radius)
        }
    }

    /// A circle that wobbles gently, and more when it hears you.
    private func blob(center: CGPoint, radius: CGFloat) -> Path {
        let wobble = (mood == .thinking ? 0.06 : 0.025) + Double(level) * 0.15
        let points = 72
        return Path { path in
            for index in 0...points {
                let angle = Double(index % points) / Double(points) * 2 * .pi
                let wave = sin(angle * 3 + time * 2.1) * 0.6 + sin(angle * 2 - time * 3.3) * 0.4
                let distance = radius * (1 + wobble * wave)
                let point = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
            path.closeSubpath()
        }
    }

    private func shine(in context: GraphicsContext, body: Path, center: CGPoint, radius: CGFloat) {
        var light = context
        light.clip(to: body)
        let spot = CGPoint(x: center.x - radius * 0.3, y: center.y - radius * 0.72)
        light.fill(
            body,
            with: .radialGradient(
                Gradient(colors: [.white.opacity(0.6), .white.opacity(0)]), center: spot, startRadius: 0, endRadius: radius * 0.85))
    }

    private func eyes(in context: GraphicsContext, center: CGPoint, radius: CGFloat) {
        let gaze = mood == .thinking ? CGVector(dx: sin(time * 2.4) * 0.8, dy: -0.6) : looking
        let middle = CGPoint(x: center.x + gaze.dx * radius * 0.2, y: center.y + gaze.dy * radius * 0.2)
        for side in [-1.0, 1.0] {
            let eye = CGPoint(x: middle.x + side * radius * 0.3, y: middle.y)
            switch mood {
            case .happy: arc(in: context, at: eye, width: radius * 0.34, height: -radius * 0.24)
            case .sad: worried(in: context, at: eye, side: side, width: radius * 0.3)
            default:
                let height = radius * (mood == .listening || mood == .asking ? 0.62 : 0.5) * openness
                let shape = CGRect(x: eye.x - radius * 0.11, y: eye.y - height / 2, width: radius * 0.22, height: height)
                context.fill(Path(roundedRect: shape, cornerRadius: radius * 0.11), with: .color(.night))
            }
        }
    }

    private func arc(in context: GraphicsContext, at eye: CGPoint, width: CGFloat, height: CGFloat) {
        let line = Path { path in
            path.move(to: CGPoint(x: eye.x - width / 2, y: eye.y))
            path.addQuadCurve(to: CGPoint(x: eye.x + width / 2, y: eye.y), control: CGPoint(x: eye.x, y: eye.y + height * 2))
        }
        context.stroke(line, with: .color(.night), style: StrokeStyle(lineWidth: max(1.5, width * 0.32), lineCap: .round))
    }

    /// A slanted line, higher in the middle of the face.
    private func worried(in context: GraphicsContext, at eye: CGPoint, side: Double, width: CGFloat) {
        let line = Path { path in
            path.move(to: CGPoint(x: eye.x - side * width / 2, y: eye.y - width * 0.3))
            path.addLine(to: CGPoint(x: eye.x + side * width / 2, y: eye.y + width * 0.3))
        }
        context.stroke(line, with: .color(.night), style: StrokeStyle(lineWidth: max(1.5, width * 0.36), lineCap: .round))
    }

    /// Blinks every few seconds.
    private var openness: Double {
        let moment = time.truncatingRemainder(dividingBy: 3.7)
        return moment < 0.16 ? max(0.12, abs(moment - 0.08) / 0.08) : 1
    }
}
