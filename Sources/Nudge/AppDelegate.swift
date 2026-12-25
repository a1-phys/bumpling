import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let doneTime: TimeInterval = 6

    private let agent = Agent()
    private let watcher = InputWatcher()
    private var statusItem: NSStatusItem?
    private var setupWindow: NSWindow?
    private var canQuit = false
    private lazy var panel = Panel(PanelView(agent: agent) { [weak self] in self?.close() })

    func applicationDidFinishLaunching(_ notification: Notification) {
        addEditMenu()
        addStatusItem()
        connectKeys()
        watcher.start()
        hideWhenDone()
        if !SetupView.isComplete { showSetup() }
    }

    /// Opening Nudge again from Finder would otherwise seem to do nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        SetupView.isComplete ? openToType() : showSetup()
        return false
    }

    // MARK: Keys

    private func connectKeys() {
        watcher.onTalkKeyDown = { [weak self] in
            guard let self, !isAsking || agent.canAnswerByVoice else { return }
            // Asking for the microphone waits for a real hold, so a tap never brings up the macOS question.
            if Listener.isAllowed { agent.beginRecording() }
        }
        watcher.onTalkHeld = { [weak self] in
            guard let self else { return }
            isAsking ? agent.startHearingAnswer() : agent.startListening()
            panel.show(takingKeys: false)
        }
        watcher.onTalkEnd = { [weak self] in
            guard let self else { return }
            isAsking ? agent.finishHearingAnswer() : agent.finishListening()
        }
        watcher.onTalkSpoiled = { [weak self] in
            guard let self else { return }
            agent.cancelRecording()
            if agent.phase == .listening { close() }
        }
        watcher.onTalkTap = { [weak self] in
            guard let self else { return }
            agent.cancelRecording()
            if panel.isVisible && agent.phase == .review { agent.start() } else { openToType() }
        }
        watcher.onEscape = { [weak self] in
            guard let self else { return }
            canQuit = panel.isVisible
            guard panel.isVisible else { return }
            agent.isWorking ? agent.stop() : close()
        }
        // Only quits if the first press was meant for Nudge, so double Esc in other apps is safe.
        watcher.onDoubleEscape = { [weak self] in if self?.canQuit == true { self?.quit() } }
        watcher.onTakeover = { [weak self] in
            guard let self else { return }
            if agent.phase == .running { agent.stop("You took over, so I stopped.") }
        }
    }

    private var isAsking: Bool {
        if case .asking = agent.phase { true } else { false }
    }

    // MARK: Panel

    @objc private func openToType() {
        if agent.isWorking { return panel.show(takingKeys: true) }
        agent.reset()
        panel.show(takingKeys: true)
    }

    private func close() {
        agent.reset()
        panel.orderOut(nil)
    }

    private func hideWhenDone() {
        withObservationTracking {
            _ = agent.phase
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.hideWhenDone()
                guard case .done = self.agent.phase else { return }
                let finished = self.agent.phase
                try? await Task.sleep(for: .seconds(Self.doneTime))
                if self.agent.phase == finished { self.close() }
            }
        }
    }

    // MARK: Menu bar

    /// Never visible, but copy, paste and undo only work in text fields when an app has this menu.
    private func addEditMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let bar = NSMenu()
        bar.addItem(item)
        NSApp.mainMenu = bar
    }

    private func addStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.point.up.left.fill", accessibilityDescription: "Nudge")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("Ask Nudge…   (hold right ⌥ to talk)", #selector(openToType), to: menu)
        menu.addItem(.separator())
        add("Start Without Showing the Plan", #selector(toggleReview), to: menu, isOn: agent.settings.skipsReview)
        add("Ask Before Every Step", #selector(toggleEveryStep), to: menu, isOn: agent.settings.asksEveryStep)
        add("Answer Questions by Voice", #selector(toggleSpokenAnswers), to: menu, isOn: agent.settings.takesSpokenAnswers)
        add("Open at Login", #selector(toggleLogin), to: menu, isOn: agent.settings.opensAtLogin)
        menu.addItem(.separator())
        add("Setup…", #selector(showSetup), to: menu)
        add("Quit Nudge", #selector(quit), to: menu)
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu, isOn: Bool = false) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = isOn ? .on : .off
        menu.addItem(item)
    }

    @objc private func toggleReview() { agent.settings.skipsReview.toggle() }
    @objc private func toggleEveryStep() { agent.settings.asksEveryStep.toggle() }

    @objc private func toggleSpokenAnswers() {
        guard !agent.settings.takesSpokenAnswers else { return agent.settings.takesSpokenAnswers = false }
        let alert = NSAlert()
        alert.messageText = "Let your voice allow risky steps?"
        alert.informativeText = """
            When Nudge asks before something like Send or Delete, you can hold right ⌥ and say yes or no. \
            It could mishear you, and anyone who can reach your keyboard could do it too.

            Spending money or typing passwords and card numbers will still need a click.
            """
        alert.addButton(withTitle: "Turn On")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { agent.settings.takesSpokenAnswers = true }
    }

    @objc private func toggleLogin() {
        do { try agent.settings.setOpensAtLogin(!agent.settings.opensAtLogin) } catch { NSAlert(error: error).runModal() }
    }

    @objc private func quit() {
        agent.reset()
        NSApp.terminate(nil)
    }

    @objc private func showSetup() {
        if setupWindow == nil {
            let view = SetupView(onAccessibilityAllowed: { [weak self] in self?.watcher.start() }) { [weak self] in
                self?.setupWindow?.close()
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Nudge Setup"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            setupWindow = window
        }
        NSApp.activate()
        setupWindow?.makeKeyAndOrderFront(nil)
    }
}
