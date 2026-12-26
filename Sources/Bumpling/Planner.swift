import Foundation
import FoundationModels
import BumplingCore

struct Failure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Turns a request into steps, using the AI model built into macOS for anything complicated.
enum Planner {
    static let maxSteps = 12

    static let planInstructions = """
        You turn a spoken request into instructions for a Mac, in order. Do only what is asked and never add anything.
        If the speaker corrects themselves, keep only the correction.

        Write each instruction in one of these forms:
        open APP
        click NAME
        type: TEXT
        type into FIELD: TEXT
        press KEY
        search: WORDS
        calculate: SUM

        click is for buttons, links, tabs and menu items. A new note, document or message is click New.
        Use type into only when the speaker names a field.
        press is for keys: return, tab, escape, page down, page up, command s to save, command z to undo.
        search is for looking something up on the web.
        calculate is for any sum or number question. Write the sum with digits and + - * / only. Never answer it.

        Examples:
        open Notes and make a new note saying buy milk = open Notes, click New Note, type: Buy milk
        remind me to ring the bank = open Reminders, click New Reminder, type: Ring the bank
        text Sam that I'm outside = open Messages, click New Message, type: Sam, press return, type: I'm outside, press return
        what's 20 take away 6.5 = calculate: 20-6.5
        take 15 off 60 = calculate: 60-15
        four packs of 12 pens is how many pens = calculate: 4*12
        put Sam in the name box no sorry Alex then hit greet = type into name: Alex, click Greet
        make it bold = click Bold
        look up cheap flights to Rome = search: cheap flights to Rome
        go down the page = press page down
        """

    static let chooseInstructions = """
        Someone is using a Mac app and asked for one control. Choose the control they mean from the list. \
        Choose none if nothing on the list is clearly what they asked for.
        """
    static let none = "none"

    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.appleIntelligenceNotEnabled): "Turn on Apple Intelligence in System Settings."
        case .unavailable(.modelNotReady): "macOS is still downloading its AI model. Try again later."
        case .unavailable: "This Mac doesn't support Apple Intelligence."
        }
    }

    static func plan(_ request: String) async throws -> [Step] {
        let request = PlanReader.withoutFillers(request)
        if let steps = QuickPlanner.plan(request) { return steps }
        let steps = InventionGuard.check(try PlanReader.steps(from: try await instructions(for: request)), against: request)
        guard !steps.isEmpty else { throw Failure("I'm not sure what you meant. Try saying it another way.") }
        return steps
    }

    /// The model's plan as it wrote it.
    static func instructions(for request: String) async throws -> [String] {
        let plan = DynamicGenerationSchema(
            name: "Plan",
            properties: [
                .init(
                    name: "instructions",
                    schema: .init(arrayOf: .init(type: String.self), minimumElements: 1, maximumElements: maxSteps))
            ])
        struct Plan: Decodable { let instructions: [String] }
        let reply: Plan = try await ask(
            request, instructions: planInstructions, schema: plan)
        return reply.instructions
    }

    /// Picks from likely matches when the name alone doesn't settle it. Returns nil if none of them fit.
    static func choose(_ target: String, from labels: [String]) async throws -> Int? {
        let names = labels.enumerated().map { "\($0.offset + 1). \($0.element)" }
        let schema = DynamicGenerationSchema(
            name: "Choice",
            properties: [.init(name: "control", schema: .init(name: "Control", anyOf: names + [none]))])

        struct Choice: Decodable { let control: String }
        let reply: Choice = try await ask("They asked for: \"\(target)\"", instructions: chooseInstructions, schema: schema)
        return names.firstIndex(of: reply.control)
    }

    private static func ask<Reply: Decodable>(
        _ prompt: String, instructions: String, schema: DynamicGenerationSchema
    ) async throws -> Reply {
        let session = LanguageModelSession(instructions: instructions)
        do {
            let response = try await session.respond(
                to: prompt, schema: GenerationSchema(root: schema, dependencies: []),
                options: GenerationOptions(sampling: .greedy))
            return try JSONDecoder().decode(Reply.self, from: Data(response.content.jsonString.utf8))
        } catch let error as LanguageModelSession.GenerationError {
            if case .guardrailViolation = error { throw Failure("macOS's AI model won't help with that request.") }
            throw Failure("I couldn't work that out. Try saying it another way.")
        }
    }
}
