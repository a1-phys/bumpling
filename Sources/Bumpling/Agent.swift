import AVFoundation
import AppKit
import BumplingCore
import Observation

/// Listens, plans and carries out one request at a time. The interface shows whatever phase this is in.
@MainActor @Observable
final class Agent {
    enum Phase: Equatable {
        case ready, listening, thinking, review, running
        case asking(Question)
        case done(String)
        case failed(String)
    }

    struct Question: Equatable {
        let reason: String
        let canAnswerByVoice: Bool
    }

    static let calculator = "com.apple.calculator"
    static let commandWords = [
        "open", "click", "press", "put", "type", "write", "enter", "scroll down", "search for", "select", "make a new note",
        "remind me to", "take away", "no wait",
    ]
    static let waveLength = 48
    static let findTimeLimit: TimeInterval = 4  // pages and windows can take a moment to appear

    private(set) var phase: Phase = .ready
    private(set) var steps: [Step] = []
    private(set) var current = 0
    private(set) var level: Float = 0
    private(set) var levels: [Float] = []  // the last few, for drawing a waveform
    private(set) var lastRequest = ""
    private(set) var isHearingAnswer = false
    private(set) var unclearAnswer: String?
    var request = ""
    var isResting = false  // shrunk to just its face, waiting on screen

    let settings = Settings()
    @ObservationIgnored var companion: Companion?
    @ObservationIgnored var willStart: () -> Void = {}
    @ObservationIgnored private let voice = AVSpeechSynthesizer()
    @ObservationIgnored private var openedBrowser: String?
    @ObservationIgnored private let driver = MacDriver()
    @ObservationIgnored private var listener: Listener?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var recording: Task<Void, Error>?
    @ObservationIgnored private var answer: CheckedContinuation<Bool, Never>?

    var isWorking: Bool {
        switch phase {
        case .running, .asking: true
        default: false
        }
    }

    // MARK: What the person can do

    func reset() {
        cancelEverything()
        request = ""
        steps = []
        phase = .ready
    }

    func stop(_ message: String = "Stopped. Nothing else was done.") {
        cancelEverything()
        phase = .failed(message)
    }

    /// Records as soon as the key goes down, before it's clear whether this is a tap or a hold.
    /// Nothing on screen changes yet, so typing a symbol with ⌥ doesn't lose anything.
    func beginRecording() {
        cancelRecording()
        level = 0
        levels = []
        voice.stopSpeaking(at: .immediate)
        let listener = Listener()
        self.listener = listener
        let isAnswer = if case .asking = phase { true } else { false }
        let front = TargetApp(NSWorkspace.shared.frontmostApplication)
        recording = Task {
            try await listener.start {
                isAnswer ? ["yes", "no", "allow", "stop"] : await self.hints(for: front)
            } onText: { text in
                Task { @MainActor in
                    if self.listener === listener, self.phase == .listening || self.phase == .thinking { self.request = text }
                }
            } onLevel: { level in
                Task { @MainActor in if self.listener === listener { self.hear(level) } }
            }
        }
    }

    private func hear(_ level: Float) {
        self.level = level
        levels = Array((levels + [level]).suffix(Self.waveLength))
    }

    func cancelRecording() {
        recording = nil
        isHearingAnswer = false
        guard let listener else { return }
        self.listener = nil
        Task { await listener.cancel() }
    }

    func startListening() {
        work?.cancel()
        if recording == nil { beginRecording() }
        guard let recording else { return }
        request = ""
        steps = []
        phase = .listening
        work = Task {
            do { try await recording.value } catch { fail(error) }
        }
    }

    func finishListening() {
        guard phase == .listening, let listener, let recording else { return }
        phase = .thinking
        work?.cancel()
        work = Task {
            do {
                try await recording.value
                let text = try await listener.finish()
                try Task.checkCancellation()
                self.listener = nil
                self.recording = nil
                guard !text.isEmpty else { throw Failure("I didn't hear anything. Hold the key while you speak.") }
                request = text
                try await makePlan()
            } catch {
                fail(error)
            }
        }
    }

    func submit() {
        guard !request.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        cancelEverything()
        phase = .thinking
        work = Task {
            do { try await makePlan() } catch { fail(error) }
        }
    }

    /// Starts the plan on screen, or makes a new one if the request has been edited since.
    func start() {
        guard phase == .review else { return }
        guard request == lastRequest else { return submit() }
        work = Task {
            do { try await runPlan() } catch { fail(error) }
        }
    }

    func allow(_ allowed: Bool) {
        if isHearingAnswer { cancelRecording() }
        unclearAnswer = nil
        let answer = self.answer
        self.answer = nil
        answer?.resume(returning: allowed)
    }

    // MARK: Answering by voice

    var canAnswerByVoice: Bool {
        if case .asking(let question) = phase { question.canAnswerByVoice } else { false }
    }

    func startHearingAnswer() {
        guard canAnswerByVoice else { return }
        if recording == nil { beginRecording() }
        unclearAnswer = nil
        isHearingAnswer = true
    }

    func finishHearingAnswer() {
        guard isHearingAnswer, let listener, let recording else { return }
        Task {
            let speech: String
            do {
                try await recording.value
                speech = try await listener.finish()
            } catch {
                speech = ""
            }
            // If they clicked a button meanwhile, this answer belongs to a question that's gone.
            guard self.listener === listener else { return }
            switch SpokenAnswer(speech) {
            case .yes: allow(true)
            case .no: allow(false)
            case nil:
                cancelRecording()
                unclearAnswer = speech
            }
        }
    }

    // MARK: Planning

    private func makePlan() async throws {
        lastRequest = request
        if let reason = Planner.unavailableReason { throw Failure(reason) }
        steps = []
        let plan = try await Planner.plan(request)
        try Task.checkCancellation()
        steps = plan
        current = 0
        if settings.showsPlanFirst { phase = .review } else { try await runPlan() }
    }

    /// Words on screen that speech recognition should expect.
    func hints(for app: TargetApp?) async -> [String] {
        let usual = Self.commandWords + Apps.names
        guard let app, Safety.blockedApp(app.bundleID) == nil else { return usual }
        let labels = (try? await driver.controls(of: app).map(\.label)) ?? []
        return usual + Set(labels.filter { (2...30).contains($0.count) }).prefix(200)
    }

    // MARK: Doing

    private func runPlan() async throws {
        guard AXIsProcessTrusted() else { throw Failure("Bumpling needs Accessibility access. Choose Setup in its menu.") }
        guard var app = TargetApp(NSWorkspace.shared.frontmostApplication) else { throw Failure("No app is open.") }
        phase = .running
        willStart()
        companion?.feel(.working)
        openedBrowser = nil
        for index in steps.indices {
            current = index
            app = try await perform(steps[index], in: app)
            try await Task.sleep(for: .milliseconds(350))  // lets the app react before the next step
        }
        current = steps.count
        let result = app.bundleID == Self.calculator ? await driver.texts(of: app).last : nil
        try Task.checkCancellation()
        phase = .done(result.map { "The answer is \($0)" } ?? "Done")
        if let result, settings.saysAnswers { voice.speak(AVSpeechUtterance(string: result)) }
    }

    /// Does one step and returns the app that the next step should use.
    private func perform(_ step: Step, in app: TargetApp) async throws -> TargetApp {
        if step.action == .open {
            let url = try Apps.find(step.target)
            try await askIfNeeded(step, label: Apps.name(url))
            let opened = try await ready(Apps.open(url))
            if Apps.isBrowser(opened) { openedBrowser = opened.bundleID }
            return opened
        }
        if step.action == .search {
            try await askIfNeeded(step, label: "")
            // "Open Safari and search for…" means in Safari, whatever the usual browser is.
            let page = settings.searchEngine.url(for: step.text)
            return try await ready(Apps.openPage(page, in: openedBrowser ?? settings.browser))
        }
        try checkAllowed(app)
        switch step.action {
        case .click:
            let control = try await find(step.target, in: app, toType: false)
            await companion?.bump(driver.frame(of: control))
            try await askIfNeeded(step, label: control.label)
            try await driver.click(control)
        case .type:
            if !step.target.isEmpty {
                try await driver.focus(find(step.target, in: app, toType: true))
            }
            try await waitForCursor(in: app)
            if let field = await driver.focusedField(of: app) { await companion?.bump(driver.frame(of: field)) }
            try await askIfNeeded(step, label: "")
            try await driver.type(step.text, in: app)
        case .key:
            guard let press = KeyPress(step.target) else { throw Failure("I don't know the key \(step.target).") }
            let field = await driver.focusedField(of: app)
            await companion?.bump(nil, keys: press.name)
            try await askIfNeeded(step, label: "", inSearch: field.map { Safety.isSearch($0.label) } ?? false)
            try await driver.press(press, in: app)
        case .open, .search:
            break
        }
        return app
    }

    private func checkAllowed(_ app: TargetApp) throws {
        if let blocked = Safety.blockedApp(app.bundleID) {
            throw Failure("Bumpling never controls \(blocked), to keep you safe.")
        }
        if app.pid == ProcessInfo.processInfo.processIdentifier {
            throw Failure("Click the app you want me to use, then try again.")
        }
    }

    private func ready(_ app: TargetApp) async throws -> TargetApp {
        await driver.wake(app)
        let deadline = Date.now.addingTimeInterval(Self.findTimeLimit)
        while NSWorkspace.shared.frontmostApplication?.processIdentifier != app.pid, Date.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .milliseconds(400))
        return app
    }

    /// Keeps looking for a few seconds, because a page or window may still be opening.
    private func find(_ target: String, in app: TargetApp, toType: Bool) async throws -> Control {
        let deadline = Date.now.addingTimeInterval(Self.findTimeLimit)
        repeat {
            try Task.checkCancellation()
            let controls = ((try? await driver.controls(of: app)) ?? []).filter { $0.canType == toType && !$0.label.isEmpty }
            switch Matcher.find(target, in: controls.map(\.label)) {
            case .sure(let index):
                return controls[index]
            case .unsure(let indexes) where !indexes.isEmpty:
                let candidates = indexes.map { controls[$0] }
                if let choice = try await Planner.choose(target, from: candidates.map(\.label)) { return candidates[choice] }
            case .unsure:
                break
            }
            try await Task.sleep(for: .milliseconds(300))
        } while Date.now < deadline
        throw Failure("I can't find “\(target)” in \(app.name).")
    }

    /// Letters typed outside a text field can trigger shortcuts, so this insists on a cursor.
    private func waitForCursor(in app: TargetApp) async throws {
        if app.bundleID == Self.calculator { return }
        let deadline = Date.now.addingTimeInterval(Self.findTimeLimit)
        while await driver.focusedField(of: app) == nil {
            guard Date.now < deadline else { throw Failure("There's nowhere to type in \(app.name). Click a text field first.") }
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    private func askIfNeeded(_ step: Step, label: String, inSearch: Bool = false) async throws {
        try Task.checkCancellation()
        let risk = Safety.reasonToAsk(step, label: label, afterSearch: inSearch)
        guard let reason = risk ?? (settings.asksEveryStep ? "You asked me to check every step." : nil) else { return }
        let canAnswerByVoice = settings.takesSpokenAnswers && !Safety.needsClick(step, label: label)
        phase = .asking(Question(reason: reason, canAnswerByVoice: canAnswerByVoice))
        companion?.feel(.asking)
        let allowed = await withCheckedContinuation { answer = $0 }
        try Task.checkCancellation()
        guard allowed else { throw Failure("Stopped. Nothing else was done.") }
        phase = .running
        companion?.feel(.working)
        try await Task.sleep(for: .milliseconds(150))
    }

    // MARK: Stopping

    private func fail(_ error: Error) {
        guard !Task.isCancelled, !(error is CancellationError) else { return }
        cancelRecording()
        phase = .failed(error.localizedDescription)
    }

    private func cancelEverything() {
        work?.cancel()
        work = nil
        allow(false)
        cancelRecording()
    }

    // MARK: Previews

    /// Puts the interface in a given state, for taking pictures of it.
    func show(_ phase: Phase, request: String = "", steps: [Step] = [], current: Int = 0, levels: [Float] = []) {
        self.phase = phase
        self.request = request
        lastRequest = request
        self.steps = steps
        self.current = current
        self.levels = levels
        level = levels.last ?? 0
    }
}
