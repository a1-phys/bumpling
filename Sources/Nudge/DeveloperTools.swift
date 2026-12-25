import AVFoundation
import NudgeCore
import SwiftUI

/// Command line tools for testing Nudge without its interface.
@MainActor
enum DeveloperTools {
    static func run(_ arguments: [String]) async {
        do {
            switch arguments[0] {
            case "--plan": for request in arguments.dropFirst() { await printPlan(request) }
            case "--raw-plan": for request in arguments.dropFirst() { print(try await Planner.instructions(for: request)) }
            case "--score": try await score(arguments[1])
            case "--hear": for path in arguments.dropFirst() { print(try await hear(path)) }
            case "--hear-and-plan": for path in arguments.dropFirst() { await printPlan(try await hear(path)) }
            case "--hear-and-do": for path in arguments.dropFirst() { await perform(try await hear(path)) }
            case "--hear-answer": for path in arguments.dropFirst() { let speech = try await hear(path); print(speech, "=>", SpokenAnswer(speech).map { "\($0)" } ?? "unclear") }
            case "--do": for request in arguments.dropFirst() { await perform(request) }
            case "--snapshots": try snapshots(to: URL(filePath: arguments[1]))
            case "--icon": try save(AppIcon().frame(width: 824, height: 824).padding(100), to: URL(filePath: arguments[1]))
            default: print("Unknown option \(arguments[0])")
            }
        } catch {
            print("Failed: \(error.localizedDescription)")
        }
    }

    private static func printPlan(_ request: String) async {
        let result: String
        do {
            result = try await Planner.plan(request).map(\.summary).joined(separator: " | ")
        } catch {
            result = "FAILED: \(error.localizedDescription)"
        }
        print("\(request)\n    \(result)")
        fflush(stdout)
    }

    /// Scores the planner on a file of `request => step | step` lines. `||` separates plans that are equally right.
    private static func score(_ path: String) async throws {
        var passed = 0, total = 0
        for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
            let parts = line.components(separatedBy: " => ")
            let plan = (try? await Planner.plan(parts[0]).map(\.summary).joined(separator: " | ")) ?? "no plan"
            let isRight = parts[1].components(separatedBy: " || ").contains { $0.lowercased() == plan.lowercased() }
            passed += isRight ? 1 : 0
            total += 1
            print(isRight ? "pass  \(parts[0])" : "FAIL  \(parts[0])\n      got \(plan)")
            fflush(stdout)
        }
        print("\(passed)/\(total)")
    }

    /// Plays a recording through the same path as the microphone.
    private static func hear(_ path: String) async throws -> String {
        let file = try AVAudioFile(forReading: URL(filePath: path))
        let transcriber = try await Transcriber(hints: Agent().hints(for: TargetApp(NSWorkspace.shared.frontmostApplication))) { _ in }
        while file.framePosition < file.length {
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2048)!
            try file.read(into: buffer)
            try transcriber.add(buffer)
        }
        return try await transcriber.finish()
    }

    /// Carries out a request, turning down anything risky.
    private static func perform(_ request: String) async {
        let agent = Agent()
        agent.request = request
        agent.submit()
        while true {
            try? await Task.sleep(for: .milliseconds(100))
            switch agent.phase {
            case .review: agent.start()
            case .asking(let question):
                print("    asked first: \(agent.steps[agent.current].summary) (\(question.reason))")
                agent.allow(false)
                try? await Task.sleep(for: .milliseconds(300))
            case .done(let message), .failed(let message):
                let plan = agent.steps.map(\.summary).joined(separator: " | ")
                print("\(request)\n    \(plan)\n    \(agent.current)/\(agent.steps.count) steps: \(message)")
                fflush(stdout)
                return
            default: break
            }
        }
    }

    /// Saves a picture of the panel in every state, in light and dark mode.
    private static func snapshots(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let request = "Open Notes and make a new note saying pick up the parcel at 4:30"
        let steps = [
            Step(action: .open, target: "Notes", text: ""), Step(action: .click, target: "New Note", text: ""),
            Step(action: .type, target: "", text: "Pick up the parcel at 4:30"),
        ]
        let message = [Step(action: .open, target: "Messages", text: ""), Step(action: .click, target: "Send", text: "")]
        let states: [(String, (Agent) -> Void)] = [
            ("1-ready", { $0.show(.ready) }),
            ("2-listening", { $0.show(.listening, request: "Open Notes and make a new note", level: 0.7) }),
            ("3-thinking", { $0.show(.thinking, request: request) }),
            ("4-review", { $0.show(.review, request: request, steps: steps) }),
            ("5-running", { $0.show(.running, request: request, steps: steps, current: 1) }),
            ("6-asking", { $0.show(.asking(.init(reason: "This might be hard to undo.", canAnswerByVoice: true)), request: "Send my message", steps: message, current: 1) }),
            ("7-done", { $0.show(.done("The answer is 84")) }),
            ("8-failed", { $0.show(.failed("I can't find “New Note” in Notes."), request: request, steps: steps, current: 1) }),
        ]
        for scheme in [ColorScheme.light, .dark] {
            for (name, prepare) in states {
                let agent = Agent()
                prepare(agent)
                let view = PanelView(agent: agent, close: {})
                try snapshot(view, scheme, to: folder.appending(path: "\(name)-\(scheme).png"))
            }
            try snapshot(SetupView(onAccessibilityAllowed: {}, done: {}), scheme, to: folder.appending(path: "9-setup-\(scheme).png"))
        }
    }

    /// Draws a real window rather than using ImageRenderer, which can't draw text fields.
    private static func snapshot(_ view: some View, _ scheme: ColorScheme, to file: URL) throws {
        let backdrop = scheme == .dark ? Color(white: 0.16) : Color(white: 0.9)
        let host = NSHostingView(rootView: view.fixedSize(horizontal: false, vertical: true).background(backdrop))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.4)
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw Failure("Couldn't draw \(file.lastPathComponent)") }
        host.cacheDisplay(in: host.bounds, to: image)
        try image.representation(using: .png, properties: [:])?.write(to: file)
    }

    private static func save(_ view: some View, to file: URL) throws {
        guard let image = ImageRenderer(content: view).cgImage else { throw Failure("Couldn't draw the icon") }
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
    }
}
