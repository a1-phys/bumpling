import SwiftUI

extension Color {
    static let night = Color(red: 0.07, green: 0.065, blue: 0.12)
    static let violet = Color(red: 0.56, green: 0.36, blue: 1.0)
    static let sky = Color(red: 0.28, green: 0.60, blue: 1.0)
    static let mint = Color(red: 0.32, green: 0.94, blue: 0.86)
    static let rose = Color(red: 1.0, green: 0.42, blue: 0.72)
}

/// What Bumpling is feeling, which sets its colour and face.
enum Mood: Equatable {
    case calm, listening, thinking, working, asking, happy, sad

    init(_ phase: Agent.Phase) {
        self =
            switch phase {
            case .ready, .review: .calm
            case .listening: .listening
            case .thinking: .thinking
            case .running: .working
            case .asking: .asking
            case .done: .happy
            case .failed: .sad
            }
    }

    var colors: [Color] {
        switch self {
        case .asking: [.yellow, .orange, .rose]
        case .happy: [.mint, .green, .sky]
        case .sad: [.rose, .red, .violet]
        default: [.mint, .sky, .violet]
        }
    }
}
