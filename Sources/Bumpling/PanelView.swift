import BumplingCore
import SwiftUI

struct PanelView: View {
    static let margin: CGFloat = 36
    @Bindable var agent: Agent
    let close: () -> Void
    var open: () -> Void = {}
    var turnOff: () -> Void = {}
    @FocusState private var isTyping: Bool
    @State private var selection: TextSelection?

    var body: some View {
        Group {
            if agent.isResting { restingFace } else if agent.phase == .running { runningPill } else { card }
        }
        .background(.ultraThinMaterial, in: shape)
        .background(Color.night.opacity(0.82), in: shape)
        .overlay(GlowingEdge(shape: shape, mood: mood, isBright: isBusy))
        .shadow(color: .black.opacity(0.4), radius: agent.isResting ? 10 : 24, y: agent.isResting ? 4 : 10)
        .overlay(alignment: .topTrailing) { if agent.isResting { turnOffButton } }
        .padding(Self.margin)
        .frame(maxHeight: .infinity, alignment: agent.settings.place == .top ? .top : .bottom)
        .environment(\.colorScheme, .dark)
        .animation(.spring(duration: 0.4, bounce: 0.22), value: agent.phase)
        .animation(.spring(duration: 0.4, bounce: 0.22), value: agent.isResting)
        .onChange(of: agent.phase, initial: true) { focusField() }
        .onChange(of: agent.isResting) { focusField() }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: agent.isResting || agent.phase == .running ? 30 : 28, style: .continuous) }
    private var mood: Mood { agent.isHearingAnswer ? .listening : Mood(agent.phase) }

    private var isBusy: Bool {
        switch mood {
        case .listening, .thinking, .working, .asking: true
        default: false
        }
    }

    private func focusField() { isTyping = !agent.isResting && (agent.phase == .ready || agent.phase == .review) }

    // MARK: Between requests

    private var restingFace: some View {
        Button(action: open) {
            Buddy(mood: .calm).frame(width: 60, height: 60).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Click to type, or hold \(key) to talk")
        .accessibilityLabel("Ask Bumpling")
    }

    private var turnOffButton: some View {
        Button("Hide Bumpling", systemImage: "xmark", action: turnOff)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 8, weight: .heavy))
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: 19, height: 19)
            .background(Color.night, in: .circle)
            .overlay(Circle().strokeBorder(.white.opacity(0.3)))
            .contentShape(.circle)
            .offset(x: 4, y: -4)
            .help("Stop keeping Bumpling on screen")
    }

    // MARK: While it works

    private var runningPill: some View {
        HStack(spacing: 13) {
            ProgressRing(done: agent.current, total: agent.steps.count)
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.request).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                Text(agent.steps.indices.contains(agent.current) ? agent.steps[agent.current].summary : "Finishing")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .id(agent.current)
                    .transition(.push(from: .bottom).combined(with: .opacity))
            }
            .animation(.snappy(duration: 0.25), value: agent.current)
            Spacer(minLength: 4)
            PanelButton("Stop") { agent.stop() }
        }
        .padding(.leading, 13)
        .padding(.trailing, 14)
        .frame(width: 380, height: 60)
        .clipped()
    }

    // MARK: The rest of the time

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if agent.phase == .listening || agent.isHearingAnswer { Waveform(levels: agent.levels).frame(height: 40) }
            if !agent.steps.isEmpty && showsSteps { StepList(steps: agent.steps, current: agent.current, phase: agent.phase) }
            if case .asking(let question) = agent.phase { warning(question.reason) }
            footer
        }
        .padding(16)
        .frame(width: 440)
    }

    private var showsSteps: Bool {
        switch agent.phase {
        case .review, .asking, .failed: true
        default: false
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Buddy(mood: mood, level: agent.level).frame(width: 68, height: 68).padding(-10)
            Group {
                switch agent.phase {
                case .ready, .review: requestField
                case .listening: Text(agent.request.isEmpty ? "I'm listening…" : agent.request)
                    .foregroundStyle(.white.opacity(agent.request.isEmpty ? 0.5 : 1))
                case .thinking: Text(agent.request.isEmpty ? "Thinking…" : agent.request).foregroundStyle(.white.opacity(0.7))
                case .running, .asking: Text(agent.request)
                case .done(let message): Text(message).textSelection(.enabled)
                case .failed(let message): Text(message)
                }
            }
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .lineLimit(1...4)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(agent.settings.staysOpen ? "Stop keeping on screen" : "Keep on screen", systemImage: agent.settings.staysOpen ? "pin.fill" : "pin") {
                agent.settings.staysOpen.toggle()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(agent.settings.staysOpen ? AnyShapeStyle(Color.mint) : AnyShapeStyle(.white.opacity(0.6)))
            .frame(width: 26, height: 26)
            .background(.white.opacity(0.08), in: .circle)
            .contentShape(.circle)
            .help(agent.settings.staysOpen ? "Bumpling stays on screen" : "Keep Bumpling on screen")
            Button("Close", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.08), in: .circle)
                .contentShape(.circle)
        }
    }

    private var requestField: some View {
        TextField("What should I do?", text: $agent.request, selection: $selection, axis: .vertical)
            .textFieldStyle(.plain)
            .tint(.mint)
            .focused($isTyping)
            .onAppear { Task { focusField() } }  // it can't take the cursor until it exists
            .onChange(of: isTyping) {
                // macOS selects everything when a field gets the cursor, so one stray letter would wipe the request.
                if isTyping { Task { selection = TextSelection(insertionPoint: agent.request.endIndex) } }
            }
            .onSubmit { agent.phase == .review ? agent.start() : agent.submit() }
            .onKeyPress(.upArrow) {
                guard agent.request.isEmpty, !agent.lastRequest.isEmpty else { return .ignored }
                agent.request = agent.lastRequest
                return .handled
            }
    }

    private func warning(_ reason: String) -> some View {
        Label(reason, systemImage: "exclamationmark.triangle.fill")
            .font(.callout.weight(.medium))
            .foregroundStyle(.orange)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.15), in: .rect(cornerRadius: 12))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(hint).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55))
            Spacer()
            switch agent.phase {
            case .ready:
                if !agent.request.isEmpty { PanelButton("Go", isMain: true, action: agent.submit) }
            case .review:
                PanelButton("Cancel", action: close)
                PanelButton(isEdited ? "Update plan" : "Start", isMain: true, action: agent.start)
            case .thinking:
                PanelButton("Stop") { agent.stop() }
            case .asking:
                PanelButton("Stop") { agent.allow(false) }
                PanelButton("Allow", isMain: true) { agent.allow(true) }
            case .failed:
                PanelButton("Edit request") {
                    let request = agent.request
                    agent.reset()
                    agent.request = request
                }
            case .listening, .running, .done:
                EmptyView()
            }
        }
        .frame(minHeight: 28)
        .padding(.leading, 4)
    }

    private var isEdited: Bool { agent.request != agent.lastRequest }
    private var key: String { agent.settings.talkKey.name }

    private var answerHint: String {
        if agent.isHearingAnswer { return "Say yes or no, then let go" }
        guard let unclear = agent.unclearAnswer else { return "Hold \(key) and say yes or no" }
        return unclear.isEmpty ? "I didn't hear that. Try again" : "I heard “\(unclear)”. Say yes or no"
    }

    private var hint: String {
        switch agent.phase {
        case .ready: "Hold \(key) to talk · Esc to close · Esc Esc to quit"
        case .listening: "Let go of \(key) when you're done"
        case .thinking: "Working out the steps"
        case .review: isEdited ? "Press Return to update the plan" : "Tap \(key) or press Return to start"
        case .running: ""
        case .asking(let question): question.canAnswerByVoice ? answerHint : "Click a button to answer"
        case .done: "Hold \(key) to ask for something else"
        case .failed: ""
        }
    }
}

/// A line of light around the panel that moves while Bumpling is busy.
private struct GlowingEdge: View {
    let shape: RoundedRectangle
    let mood: Mood
    let isBright: Bool
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill || !isBright)) { timeline in
            let angle = Angle(radians: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000) * 1.8)
            let light = AngularGradient(colors: mood.colors + [mood.colors[0].opacity(0.2), mood.colors[0]], center: .center, angle: angle)
            ZStack {
                shape.strokeBorder(.white.opacity(0.14))
                shape.strokeBorder(light, lineWidth: 6).blur(radius: 9).opacity(isBright ? 0.8 : 0)
                shape.strokeBorder(light, lineWidth: 1.5).opacity(isBright ? 1 : 0.45)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct Waveform: View {
    let levels: [Float]

    var body: some View {
        Canvas { context, size in
            let count = Agent.waveLength
            let gap = size.width / CGFloat(count)
            let shown = Array(repeating: Float(0), count: max(0, count - levels.count)) + levels
            for (index, level) in shown.enumerated() {
                let fade = sin(Double(index) / Double(count - 1) * .pi)  // softer at both ends
                let height = max(3, CGFloat(level) * size.height * (0.35 + 0.65 * fade))
                let bar = CGRect(x: CGFloat(index) * gap + gap * 0.25, y: (size.height - height) / 2, width: gap * 0.5, height: height)
                context.fill(
                    Path(roundedRect: bar, cornerRadius: gap * 0.25),
                    with: .linearGradient(
                        Gradient(colors: [.mint, .sky, .violet]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ProgressRing: View {
    let done: Int
    let total: Int

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: total == 0 ? 0 : (CGFloat(done) + 0.35) / CGFloat(total))
                .stroke(
                    AngularGradient(colors: [.violet, .sky, .mint], center: .center), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(min(done + 1, total))/\(total)").font(.system(size: 10.5, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .frame(width: 35, height: 35)
        .animation(.smooth(duration: 0.35), value: done)
    }
}

private struct StepList: View {
    let steps: [Step]
    let current: Int
    let phase: Agent.Phase

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(steps.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    icon(index).frame(width: 16)
                    Text(steps[index].summary)
                        .foregroundStyle(.white.opacity(phase != .review && index > current ? 0.45 : 0.92))
                        .lineLimit(2)
                }
                .font(.system(size: 13.5, weight: .medium))
            }
        }
        .padding(.leading, 6)
    }

    @ViewBuilder private func icon(_ index: Int) -> some View {
        if phase == .review {
            Text("\(index + 1)").foregroundStyle(.white.opacity(0.5)).monospacedDigit()
        } else if index < current {
            Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(Color.mint)
        } else if index == current {
            if case .failed = phase {
                Image(systemName: "xmark").fontWeight(.bold).foregroundStyle(Color.rose)
            } else {
                Image(systemName: "arrow.right").fontWeight(.bold).foregroundStyle(.orange)
            }
        } else {
            Image(systemName: "circle").foregroundStyle(.white.opacity(0.3))
        }
    }
}

struct PanelButton: View {
    let title: String
    let isMain: Bool
    let action: () -> Void
    @State private var isHovered = false

    init(_ title: String, isMain: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isMain = isMain
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 15)
                .frame(height: 29)
                .foregroundStyle(isMain ? Color.night : .white)
                .background(fill, in: .capsule)
                .brightness(isHovered ? 0.07 : 0)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var fill: AnyShapeStyle {
        isMain
            ? AnyShapeStyle(LinearGradient(colors: [.mint, .sky], startPoint: .topLeading, endPoint: .bottomTrailing))
            : AnyShapeStyle(.white.opacity(0.13))
    }
}
