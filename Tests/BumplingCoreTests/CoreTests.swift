import Foundation
import Testing

@testable import BumplingCore

func click(_ target: String) -> Step { Step(action: .click, target: target, text: "") }
func key(_ target: String) -> Step { Step(action: .key, target: target, text: "") }

@Suite struct MatcherTests {
    let labels = ["Save", "Save As…", "New Note", "Delete", "7", "Cancel"]

    @Test func findsTheExactName() { #expect(Matcher.find("save", in: labels) == .sure(0)) }
    @Test func ignoresFillerWords() { #expect(Matcher.find("the new note button", in: labels) == .sure(2)) }
    @Test func copesWithMishearing() { #expect(Matcher.find("new notes", in: labels) == .sure(2)) }
    @Test func matchesSingleDigits() { #expect(Matcher.find("7", in: labels) == .sure(4)) }
    @Test func findsNothingForUnrelatedNames() { #expect(Matcher.find("volume", in: labels) == .unsure([])) }
    @Test func isUnsureAboutPartOfAName() { #expect(Matcher.find("note", in: ["New Note", "Lock Note"]) == .unsure([0, 1])) }
    @Test func isUnsureBetweenLookalikes() {
        #expect(Matcher.find("Day 3", in: ["Day 1", "Day 2"]) != .sure(0))
    }
}

@Suite struct SafetyTests {
    @Test(arguments: ["Send", "Delete Note", "Buy Now", "Place order", "Sign out", "Don't Save", "Empty Bin", "Log Out…"])
    func asksBeforeRiskyClicks(label: String) {
        #expect(Safety.reasonToAsk(click("it"), label: label, afterSearch: false) != nil)
    }

    @Test(arguments: ["7", "New Note", "Bold", "Sender name", "Next", "Bookmarks"])
    func doesNotAskBeforeHarmlessClicks(label: String) {
        #expect(Safety.reasonToAsk(click(label), label: label, afterSearch: false) == nil)
    }

    @Test func asksBeforeReturnUnlessSearching() {
        #expect(Safety.reasonToAsk(key("return"), label: "", afterSearch: false) != nil)
        #expect(Safety.reasonToAsk(key("return"), label: "", afterSearch: true) == nil)
    }

    @Test func asksBeforeQuitting() {
        #expect(Safety.reasonToAsk(key("command q"), label: "", afterSearch: false) != nil)
        #expect(Safety.reasonToAsk(key("command n"), label: "", afterSearch: false) == nil)
    }

    @Test func asksBeforeTypingACardNumber() {
        let step = Step(action: .type, target: "", text: "4242 4242 4242 4242")
        #expect(Safety.reasonToAsk(step, label: "", afterSearch: false) != nil)
    }

    @Test func blocksPasswordManagersAndTerminal() {
        #expect(Safety.blockedApp("com.1password.1password") == "1Password")
        #expect(Safety.blockedApp("com.apple.Terminal") == "Terminal")
        #expect(Safety.blockedApp("com.apple.Notes") == nil)
    }

    @Test(arguments: ["net.kovidgoyal.kitty", "com.github.wez.wezterm", "org.alacritty", "com.apple.Automator"])
    func blocksOtherWaysToRunCommands(bundleID: String) {
        #expect(Safety.blockedApp(bundleID) != nil)
    }
}

@Suite struct StepTests {
    @Test func typedTextNeverContainsALineBreak() {
        #expect(Step(action: .type, target: "", text: "hi\nthere").text == "hi there")
    }

    @Test func spotsStepsThatMakeNoSense() {
        #expect(click("").problem != nil)
        #expect(key("banana").problem != nil)
        #expect(click("Save").problem == nil)
    }

    @Test func readsShortcuts() {
        #expect(KeyPress("cmd+shift+n")?.name == "⇧⌘N")
        #expect(KeyPress("Command N")?.name == "⌘N")
        #expect(KeyPress("the enter key")?.name == "Return")
        #expect(KeyPress("page down")?.key == "page down")
        #expect(KeyPress("n") == nil)
    }

    @Test func doublePressNeedsToBeQuick() {
        var escape = DoublePress()
        let results = [10, 10.4, 12].map { escape.press(at: $0) }
        #expect(results == [false, true, false])
    }
}

@Suite struct PlanReaderTests {
    func summaries(_ lines: String...) throws -> [String] { try PlanReader.steps(from: lines).map(\.summary) }

    @Test func readsEveryKindOfInstruction() throws {
        #expect(try summaries("open Notes", "click New Note", "type: Hi", "press command s", "search: cats") == [
            "Open Notes", "Click New Note", "Type “Hi”", "Press ⌘S", "Search the web for “cats”",
        ])
    }

    @Test func readsTheFieldAfterTheText() throws {
        #expect(try summaries("type into Name: Go: into town") == ["Type “Go: into town” in Name"])
    }

    @Test func pressingSomethingThatIsNotAKeyMeansClickingIt() throws {
        #expect(try summaries("press Greet", "press return") == ["Click Greet", "Press Return"])
    }

    @Test func turnsASumIntoCalculatorKeys() throws {
        #expect(try PlanReader.steps(from: ["calculate: 1,000 × 2 ="]).last?.text == "1000*2=")
    }

    @Test func dropsFillersButKeepsRealWords() {
        #expect(PlanReader.withoutFillers("Um, open the umbrella, er, album") == "open the umbrella, album")
    }

    @Test func opensAnAppOnlyOnce() throws {
        #expect(try summaries("open Calculator", "calculate: 1+1").count == 3)
    }

    @Test func rejectsAnythingElse() {
        #expect(throws: PlanReader.Problem.self) { try PlanReader.steps(from: ["dance"]) }
        #expect(throws: PlanReader.Problem.self) { try PlanReader.steps(from: ["press"]) }
        #expect(throws: PlanReader.Problem.self) { try PlanReader.steps(from: ["calculate: rm -rf"]) }
    }
}

@Suite struct InventionGuardTests {
    func kept(_ request: String, _ lines: String...) throws -> [String] {
        InventionGuard.check(try PlanReader.steps(from: lines), against: request).map(\.summary)
    }

    @Test func cutsAMeetingNobodyAskedFor() throws {
        #expect(try kept("open the calendar", "open Calendar", "click New Event", "type: Meeting", "type into FIELD: John Doe") == ["Open Calendar"])
    }

    @Test func refusesToOpenAnAppNobodyMentioned() throws {
        #expect(try kept("put Leeds in the city box", "open Contacts", "click City").isEmpty)
        #expect(try kept("remind me to call", "open Reminders").count == 1)
    }

    @Test func keepsWhatWasSaid() throws {
        #expect(try kept("make a new note saying buy milk", "click New Note", "type: Buy milk").count == 2)
    }

    @Test func dropsAnUnwantedReturn() throws {
        #expect(try kept("write hello", "type: Hello", "press return").count == 1)
        #expect(try kept("write hello and send it", "type: Hello", "press return").count == 2)
    }

    @Test func ignoresEmptyLinesAfterThePlan() throws {
        #expect(try kept("type hello", "type: Hello", "press return", "type: ", "press return") == ["Type “Hello”"])
    }

    @Test func keepsSums() throws {
        #expect(try kept("what's twelve times four", "calculate: 12*4").count == 3)
    }
}

@Suite struct QuickPlannerTests {
    @Test(arguments: [
        ("scroll down a bit", "Press Page Down"),
        ("Can you open Notes please?", "Open Notes"),
        ("Hit the done button", "Click done"),
        ("press enter", "Press Return"),
        ("open Preview then open Maps", "Open Preview | Open Maps"),
        ("No not Safari, open Photos", "Open Photos"),
        ("Put Ali in first name and Khan in last name", "Type “Ali” in first name | Type “Khan” in last name"),
        ("open a new tab, type bbc.co.uk and hit enter", "Click New Tab | Type “bbc.co.uk” | Press Return"),
        ("search for red shoes", "Search the web for “red shoes”"),
        ("make it bold", "Press ⌘B"),
        ("write see you in the morning", "Type “See you in the morning”"),
    ])
    func understands(request: String, plan: String) {
        #expect(QuickPlanner.plan(request)?.map(\.summary).joined(separator: " | ") == plan)
    }

    @Test(arguments: [
        "Put Jones in the name field, no wait, Smith, and then press Greet", "open Notes and make a new note saying hi",
        "what's 6 times 7", "write a letter to my landlord", "open my last document", "write hello and send it",
    ])
    func leavesHarderRequestsToTheModel(request: String) {
        #expect(QuickPlanner.plan(request) == nil)
    }
}

@Suite struct SpokenAnswerTests {
    @Test(arguments: ["Yes.", "yeah", "Yes, do it", "Go ahead", "allow it", "yes please"])
    func hearsYes(speech: String) { #expect(SpokenAnswer(speech) == .yes) }

    @Test(arguments: ["No", "nope", "Stop!", "don't", "Don’t do it", "yes, no wait", "do not allow it", "cancel that"])
    func hearsNo(speech: String) { #expect(SpokenAnswer(speech) == .no) }

    @Test(arguments: ["", "yesterday", "yes and delete the rest", "it", "go", "do", "what does that mean"])
    func leavesAnythingElseUnanswered(speech: String) { #expect(SpokenAnswer(speech) == nil) }

    @Test func spendingMoneyAlwaysNeedsAClick() {
        #expect(Safety.needsClick(click("continue"), label: "Buy Now"))
        #expect(Safety.needsClick(click("pay"), label: "Continue"))
        #expect(Safety.needsClick(Step(action: .type, target: "", text: "4242 4242 4242 4242"), label: ""))
        #expect(!Safety.needsClick(click("send"), label: "Send"))
    }
}

@Suite struct TalkKeyTests {
    func name(_ code: UInt16, _ modifiers: Set<KeyPress.Modifier> = [], _ character: String = "") -> String? {
        if case .key(let key) = TalkKey.choose(keyCode: code, modifiers: modifiers, character: character) { key.name } else { nil }
    }

    @Test func acceptsKeysThatDoNotGetInTheWay() {
        #expect(name(61) == "right ⌥")
        #expect(name(96) == "F5")
        #expect(name(49, [.control]) == "⌃Space")
        #expect(name(40, [.option, .control], "k") == "⌃⌥K")
    }

    @Test func refusesKeysYouNeedForTyping() {
        #expect(name(40, [], "k") == nil)
        #expect(name(40, [.shift], "k") == nil)
        #expect(name(8, [.command], "c") == nil)
        #expect(name(55) == nil)
    }

    @Test func survivesBeingSaved() throws {
        let key = TalkKey(keyCode: 49, modifiers: [.control], name: "⌃Space")
        #expect(try JSONDecoder().decode(TalkKey.self, from: JSONEncoder().encode(key)) == key)
    }
}

@Suite struct FlightTests {
    let flight = Flight(from: CGPoint(x: 0, y: 500), to: CGPoint(x: 800, y: 100))

    @Test func startsAndEndsInTheRightPlaces() {
        #expect(flight.point(at: 0) == CGPoint(x: 0, y: 500))
        #expect(flight.point(at: flight.duration) == CGPoint(x: 800, y: 100))
        #expect(flight.point(at: 99) == CGPoint(x: 800, y: 100))
    }

    @Test func neverKeepsYouWaiting() { #expect(Flight(from: .zero, to: CGPoint(x: 9000, y: 9000)).duration <= 0.6) }
    @Test func skipsPointlessTrips() { #expect(Flight(from: .zero, to: .zero).duration == 0) }
}
