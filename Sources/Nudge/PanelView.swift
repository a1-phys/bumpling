import NudgeCore
import SwiftUI

extension Color {
    static let nudge = Color(red: 1.0, green: 0.42, blue: 0.32)
}

struct PanelView: View {
    @Bindable var agent: Agent
    let close: () -> Void
    @FocusState private var isTyping: Bool
    @State private var selection: TextSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if !agent.steps.isEmpty && showsSteps { StepList(steps: agent.steps, current: agent.current, phase: agent.phase) }
            if case .asking(let question) = agent.phase { warning(question.reason) }
            footer
        }
        .padding(18)
        .frame(width: 440)
        .background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.22), radius: 22, y: 8)
        .padding(36)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .animation(.snappy(duration: 0.25), value: agent.phase)
        .onChange(of: agent.phase, initial: true) { isTyping = agent.phase == .ready || agent.phase == .review }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 24, style: .continuous) }

    private var showsSteps: Bool {
        switch agent.phase {
        case .review, .running, .asking, .failed: true
        default: false
        }
    }

    // MARK: Top

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Orb(phase: agent.phase, level: agent.level, isHearingAnswer: agent.isHearingAnswer)
            Group {
                switch agent.phase {
                case .ready, .review: requestField
                case .listening: Text(agent.request.isEmpty ? "Listening…" : agent.request)
                    .foregroundStyle(agent.request.isEmpty ? .secondary : .primary)
                case .thinking: Text(agent.request.isEmpty ? "Thinking…" : agent.request).foregroundStyle(.secondary)
                case .running, .asking: Text(agent.request)
                case .done(let message): Text(message).textSelection(.enabled)
                case .failed(let message): Text(message)
                }
            }
            .font(.system(size: 16, weight: .medium))
            .lineLimit(1...4)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            Button("Close", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(.circle)
        }
    }

    private var requestField: some View {
        TextField("What should I do?", text: $agent.request, selection: $selection, axis: .vertical)
            .textFieldStyle(.plain)
            .focused($isTyping)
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
            .font(.callout)
            .symbolRenderingMode(.multicolor)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.orange.opacity(0.14), in: .rect(cornerRadius: 12))
    }

    // MARK: Bottom

    private var footer: some View {
        HStack(spacing: 8) {
            Text(hint).font(.footnote).foregroundStyle(.secondary)
            Spacer()
            switch agent.phase {
            case .ready:
                if !agent.request.isEmpty { PanelButton("Go", isMain: true, action: agent.submit) }
            case .review:
                PanelButton("Cancel", action: close)
                PanelButton(isEdited ? "Update plan" : "Start", isMain: true, action: agent.start)
            case .running, .thinking:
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
            case .listening, .done:
                EmptyView()
            }
        }
        .frame(minHeight: 28)
    }

    private var isEdited: Bool { agent.request != agent.lastRequest }

    private var answerHint: String {
        if agent.isHearingAnswer { return "Say yes or no, then let go" }
        guard let unclear = agent.unclearAnswer else { return "Hold right ⌥ and say yes or no" }
        return unclear.isEmpty ? "I didn't hear that. Try again" : "I heard “\(unclear)”. Say yes or no"
    }

    private var hint: String {
        switch agent.phase {
        case .ready: "Hold right ⌥ to talk · Esc to close · Esc Esc to quit"
        case .listening: "Let go of ⌥ when you're done"
        case .thinking: "Working out the steps"
        case .review: isEdited ? "Press Return to update the plan" : "Tap right ⌥ or press Return to start"
        case .running: "Click or type anywhere to stop"
        case .asking(let question): question.canAnswerByVoice ? answerHint : "Click a button to answer"
        case .done: "Hold right ⌥ to ask for something else"
        case .failed: ""
        }
    }
}

struct StepList: View {
    let steps: [Step]
    let current: Int
    let phase: Agent.Phase

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(steps.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    icon(index).frame(width: 16)
                    Text(steps[index].summary)
                        .foregroundStyle(isWaiting(index) ? .secondary : .primary)
                        .lineLimit(2)
                }
                .font(.callout)
            }
        }
        .padding(.leading, 6)
    }

    private func isWaiting(_ index: Int) -> Bool { phase != .review && index > current }

    @ViewBuilder private func icon(_ index: Int) -> some View {
        if phase == .review {
            Text("\(index + 1)").foregroundStyle(.secondary).monospacedDigit()
        } else if index < current {
            Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.green)
        } else if index == current {
            if case .failed = phase {
                Image(systemName: "xmark").fontWeight(.bold).foregroundStyle(.red)
            } else {
                Image(systemName: "arrow.right").fontWeight(.bold).foregroundStyle(Color.nudge)
            }
        } else {
            Image(systemName: "circle").foregroundStyle(.tertiary)
        }
    }
}

/// The round light that shows what Nudge is doing.
struct Orb: View {
    let phase: Agent.Phase
    let level: Float
    let isHearingAnswer: Bool

    var body: some View {
        ZStack {
            Circle().fill(color.gradient)
            switch phase {
            case .listening: bars
            case .thinking: Image(systemName: "ellipsis").symbolEffect(.variableColor.iterative)
            case .running: Image(systemName: "cursorarrow").symbolEffect(.pulse)
            case .asking where isHearingAnswer: bars
            case .asking: Image(systemName: "questionmark")
            case .done: Image(systemName: "checkmark")
            case .failed: Image(systemName: "exclamationmark")
            case .ready, .review: Image(systemName: "hand.point.up.left.fill")
            }
        }
        .font(.system(size: 13, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }

    private var color: Color {
        switch phase {
        case .done: .green
        case .failed: .red
        case .asking: .orange
        default: .nudge
        }
    }

    private var bars: some View {
        HStack(spacing: 2) {
            ForEach([0.55, 1, 0.75], id: \.self) { height in
                Capsule().frame(width: 3, height: 4 + CGFloat(level) * 13 * height)
            }
        }
        .animation(.linear(duration: 0.08), value: level)
    }
}

struct PanelButton: View {
    let title: String
    let isMain: Bool
    let action: () -> Void

    init(_ title: String, isMain: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isMain = isMain
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(height: 28)
                .foregroundStyle(isMain ? .white : .primary)
                .background(isMain ? AnyShapeStyle(Color.nudge) : AnyShapeStyle(.primary.opacity(0.09)), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}
