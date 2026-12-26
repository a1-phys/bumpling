import AppKit
import BumplingCore
import Observation
import SwiftUI

/// Where the character is on screen and what it's doing there.
@MainActor @Observable
final class CompanionState {
    var flight = Flight(from: .zero, to: .zero)
    var flightStart = Date.distantPast
    var target: CGRect?  // the control it's about to use
    var keys: String?  // a shortcut to show beside it
    var mood = Mood.working
    var isOut = false
}

/// Flies the character over other apps, so you can see what Bumpling is about to press. Clicks pass straight through it.
@MainActor
final class Companion {
    static let size: CGFloat = 84
    private static let bumpTime: TimeInterval = 0.16

    private let state = CompanionState()
    private let window: NSPanel
    private var screen: NSScreen?

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: CompanionView(state: state))
        host.sizingOptions = []
        window.contentView = host
    }

    /// Starts from the panel's own character. `home` is in AppKit's screen coordinates.
    func leave(from home: CGPoint, on screen: NSScreen) {
        self.screen = screen
        window.setFrame(screen.frame, display: true)
        let start = CGPoint(x: home.x - screen.frame.minX, y: screen.frame.maxY - home.y)
        state.flight = Flight(from: start, to: start)
        state.target = nil
        state.keys = nil
        state.isOut = true
        window.orderFrontRegardless()
    }

    /// Flies to a control and waits until it gets there. `frame` is in Accessibility's coordinates.
    func bump(_ frame: CGRect?, keys: String? = nil) async {
        guard state.isOut, let screen else { return }
        withAnimation(.snappy(duration: 0.2)) {
            state.keys = keys
            state.target = nil
        }
        guard let target = frame.flatMap({ local($0, on: screen) }) else { return await pause(keys == nil ? 0 : 0.35) }
        let landing = CGPoint(x: min(target.maxX + Self.size * 0.24, screen.frame.width - Self.size / 2), y: target.midY)
        state.flight = Flight(from: position, to: landing)
        state.flightStart = .now
        withAnimation(.snappy(duration: 0.25).delay(state.flight.duration * 0.6)) { state.target = target }
        await pause(state.flight.duration + Self.bumpTime)
    }

    func feel(_ mood: Mood) { state.mood = mood }

    func goHome() {
        guard state.isOut else { return }
        withAnimation(.easeIn(duration: 0.2)) {
            state.isOut = false
            state.target = nil
            state.keys = nil
        }
        Task {
            await pause(0.3)
            if !state.isOut { window.orderOut(nil) }
        }
    }

    private var position: CGPoint { state.flight.point(at: Date.now.timeIntervalSince(state.flightStart)) }

    private func pause(_ seconds: TimeInterval) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// Accessibility measures from the top left of the main screen. Returns nil for anything hidden or on another screen.
    private func local(_ frame: CGRect, on screen: NSScreen) -> CGRect? {
        guard let main = NSScreen.screens.first, frame.width > 2, frame.height > 2 else { return nil }
        let result = frame.offsetBy(dx: -screen.frame.minX, dy: -(main.frame.maxY - screen.frame.maxY))
        let area = CGRect(origin: .zero, size: screen.frame.size)
        return area.contains(CGPoint(x: result.midX, y: result.midY)) ? result : nil
    }
}

private struct CompanionView: View {
    let state: CompanionState

    var body: some View {
        TimelineView(.animation(paused: !state.isOut)) { timeline in
            CompanionFrame(
                flight: state.flight, sinceStart: timeline.date.timeIntervalSince(state.flightStart), target: state.target,
                keys: state.keys, mood: state.mood, time: timeline.date.timeIntervalSinceReferenceDate)
        }
        .opacity(state.isOut ? 1 : 0)
        .scaleEffect(state.isOut ? 1 : 0.96)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The flying character at one moment, so it can also be drawn frame by frame.
struct CompanionFrame: View {
    let flight: Flight
    let sinceStart: TimeInterval
    let target: CGRect?
    let keys: String?
    let mood: Mood
    let time: TimeInterval

    var body: some View {
        ZStack(alignment: .topLeading) {
            trail
            if let target { outline(target) }
            character
            if let keys { keyCap(keys) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var point: CGPoint { flight.point(at: sinceStart) }

    private var character: some View {
        let velocity = flight.velocity(at: sinceStart)
        let speed = hypot(velocity.dx, velocity.dy)
        let stretch = min(speed / 5200, 0.38)
        let angle = Angle(radians: speed > 40 ? atan2(velocity.dy, velocity.dx) : 0)
        let looking = target.map { _ in CGVector(dx: -0.9, dy: 0) } ?? CGVector(dx: velocity.dx / 1800, dy: velocity.dy / 1800)
        return BuddyFrame(mood: mood, looking: looking, time: time)
            .frame(width: Companion.size, height: Companion.size)
            .rotationEffect(-angle)
            .scaleEffect(x: 1 + stretch - bump * 0.18, y: 1 - stretch * 0.55 + bump * 0.12)
            .rotationEffect(angle)
            .offset(x: -bump * 11, y: sin(time * 3) * 1.5)
            .position(point)
    }

    /// From 0 to 1 and back, just after landing: the bump itself.
    private var bump: Double {
        let moment = (sinceStart - flight.duration) / 0.26
        return flight.duration > 0 && (0...1).contains(moment) ? sin(moment * .pi) : 0
    }

    /// A ribbon of light behind it.
    private var trail: some View {
        Canvas { context, _ in
            guard sinceStart < flight.duration + 0.25 else { return }
            context.addFilter(.blur(radius: 3))
            for step in 1...18 {
                let older = sinceStart - Double(step) * 0.012, newer = older + 0.012
                let fade = 1 - Double(step) / 19
                let piece = Path { path in
                    path.move(to: flight.point(at: older))
                    path.addLine(to: flight.point(at: newer))
                }
                let color = step < 7 ? Color.mint : step < 13 ? .sky : .violet
                context.stroke(piece, with: .color(color.opacity(fade * 0.75)), style: StrokeStyle(lineWidth: 24 * fade, lineCap: .round))
            }
        }
    }

    private func outline(_ target: CGRect) -> some View {
        let frame = target.insetBy(dx: -4, dy: -4)
        let shape = RoundedRectangle(cornerRadius: min(12, frame.height / 2), style: .continuous)
        let gradient = AngularGradient(colors: mood.colors + [mood.colors[0]], center: .center, angle: .radians(time * 3))
        let ripple = min(max((sinceStart - flight.duration - 0.1) / 0.5, 0), 1)
        return ZStack {
            shape.stroke(gradient, lineWidth: 5).blur(radius: 7)
            shape.stroke(gradient, lineWidth: 2.5)
            shape.stroke(mood.colors[1].opacity((1 - ripple) * (ripple > 0 ? 0.8 : 0)), lineWidth: 2)
                .scaleEffect(x: 1 + ripple * 24 / frame.width, y: 1 + ripple * 24 / frame.height)
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
        .transition(.opacity.combined(with: .scale(scale: 1.15)))
    }

    private func keyCap(_ keys: String) -> some View {
        Text(keys)
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.night.opacity(0.92), in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.22)))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
            .position(x: point.x, y: point.y - Companion.size * 0.78)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
    }
}
