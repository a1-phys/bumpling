import BumplingCore
import SwiftUI

/// The animation in the README, drawn frame by frame from the app's real views over a made-up notes app.
struct Demo: View {
    static let size = CGSize(width: 800, height: 540)
    static let length: TimeInterval = 8.6
    private static let request = "Make a new note saying pick up the parcel at 4:30"
    private static let note = "Pick up the parcel at 4:30"
    private static let button = CGRect(x: 588, y: 64, width: 96, height: 30)
    private static let page = CGRect(x: 292, y: 112, width: 400, height: 40)
    private static let steps = [
        Step(action: .open, target: "Notes", text: ""), Step(action: .click, target: "New Note", text: ""),
        Step(action: .type, target: "", text: note),
    ]

    let time: TimeInterval

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.13, blue: 0.36), Color(red: 0.36, green: 0.27, blue: 0.62), Color(red: 0.86, green: 0.5, blue: 0.62)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            notesApp.opacity(min(max((time - 3.2) / 0.25, 0), 1))
            if (3.7..<7.4).contains(time) { companion }
            PanelView(agent: agent, close: {})
                .frame(width: 512, height: Self.size.height)
                .offset(x: (Self.size.width - 512) / 2)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }

    @MainActor private var agent: Agent {
        let agent = Agent()
        switch time {
        case ..<2.5:
            let words = Self.request.split(separator: " ")
            let heard = words.prefix(max(0, Int((time - 0.3) / 1.9 * Double(words.count + 1)))).joined(separator: " ")
            let levels = (0..<Agent.waveLength).map { index in
                let moment = time * 14 + Double(index)
                return Float(abs(sin(moment * 0.55) * sin(moment * 0.17)) * (time > 0.2 && time < 2.3 ? 0.95 : 0.05))
            }
            agent.show(.listening, request: heard, levels: levels)
        case ..<3.0: agent.show(.thinking, request: Self.request)
        case ..<3.8: agent.show(.running, request: Self.request, steps: Self.steps, current: 0)
        case ..<4.9: agent.show(.running, request: Self.request, steps: Self.steps, current: 1)
        case ..<7.0: agent.show(.running, request: Self.request, steps: Self.steps, current: 2)
        default: agent.show(.done("Done"), request: Self.request, steps: Self.steps, current: 3)
        }
        return agent
    }

    private var companion: some View {
        let home = CGPoint(x: Self.size.width / 2, y: Self.size.height - 66)
        func beside(_ target: CGRect) -> CGPoint { CGPoint(x: target.maxX + Companion.size * 0.24, y: target.midY) }
        let isWriting = time >= 4.95
        let flight = isWriting
            ? Flight(from: beside(Self.button), to: beside(Self.page)) : Flight(from: home, to: beside(Self.button))
        let since = time - (isWriting ? 4.95 : 3.85)
        let target = isWriting ? Self.page : Self.button
        return CompanionFrame(
            flight: flight, sinceStart: since, target: since > flight.duration * 0.6 && time < 7 ? target : nil, keys: nil,
            mood: time < 7 ? .working : .happy, time: time)
    }

    private var notesApp: some View {
        let isNew = time > 4.65
        let typed = String(Self.note.prefix(max(0, Int((time - 5.65) * 24))))
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) { ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0.opacity(0.85)).frame(width: 11) } }
                    .frame(height: 11).padding(.bottom, 12)
                if isNew { row(typed.isEmpty ? "New note" : typed, isChosen: true) }
                row("Packing list", isChosen: !isNew)
                row("Book ideas", isChosen: false)
                Spacer()
            }
            .padding(14)
            .frame(width: 168)
            .background(Color(white: 0.93))
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Text("New Note").font(.system(size: 13, weight: .medium)).frame(width: 96, height: 30)
                        .background(Color(white: 0.92), in: .rect(cornerRadius: 8))
                }
                .padding(.top, 14).padding(.trailing, 16)
                Text(isNew ? typed + (Int(time * 2.5).isMultiple(of: 2) || time < 7 ? "|" : "") : "Packing list")
                    .font(.system(size: 19, weight: .semibold))
                    .padding(.top, 24).padding(.leading, 28)
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .background(.white)
        }
        .foregroundStyle(Color(white: 0.15))
        .frame(width: 600, height: 330)
        .clipShape(.rect(cornerRadius: 14))
        .shadow(color: .black.opacity(0.35), radius: 26, y: 12)
        .offset(x: 100, y: 50)
        .environment(\.colorScheme, .light)
    }

    private func row(_ title: String, isChosen: Bool) -> some View {
        Text(title).font(.system(size: 12.5)).lineLimit(1).padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .background(isChosen ? Color.violet.opacity(0.22) : .clear, in: .rect(cornerRadius: 7))
    }
}
