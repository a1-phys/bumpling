import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let doneTime: TimeInterval = 6

    private let agent = Agent()
    private let watcher = InputWatcher()
    private let companion = Companion()
    private var statusItem: NSStatusItem?
    private var setupWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var canQuit = false
    private lazy var panel = Panel(
        PanelView(
            agent: agent, close: { [weak self] in self?.close() }, open: { [weak self] in self?.openToType() },
            turnOff: { [weak self] in self?.agent.settings.staysOpen = false }))

    func applicationDidFinishLaunching(_ notification: Notification) {
        addEditMenu()
        addStatusItem()
        connectKeys()
        watcher.start()
        if !watcher.use(agent.settings.talkKey) { showSettings() }
        agent.companion = companion
        agent.willStart = { [weak self] in self?.sendCompanion() }
        followPhase()
        followStaysOpen()
        if !SetupView.isComplete { showSetup() } else if agent.settings.staysOpen { rest() }
    }

    /// Opening Bumpling again from Finder would otherwise seem to do nothing.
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
            agent.isResting = false
            isAsking ? agent.startHearingAnswer() : agent.startListening()
            panel.show(at: agent.settings.place, takingKeys: false)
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
            // While it's only resting on screen, Esc is meant for the app you're using.
            canQuit = panel.isVisible && !agent.isResting
            guard canQuit else { return }
            agent.isWorking ? agent.stop() : close()
        }
        // Only quits if the first press was meant for Bumpling, so double Esc in other apps is safe.
        watcher.onDoubleEscape = { [weak self] in if self?.canQuit == true { self?.quit() } }
        watcher.onTakeover = { [weak self] in
            guard let self else { return }
            if agent.phase == .running { agent.stop("You took over, so I stopped.") }
            // Clicking away from an empty box puts it back to rest.
            if agent.settings.staysOpen, panel.isVisible, !agent.isResting, agent.phase == .ready, agent.request.isEmpty { rest() }
        }
    }

    private var isAsking: Bool {
        if case .asking = agent.phase { true } else { false }
    }

    // MARK: Panel

    @objc private func openToType() {
        agent.isResting = false
        if agent.isWorking { return panel.show(at: agent.settings.place, takingKeys: true) }
        agent.reset()
        panel.show(at: agent.settings.place, takingKeys: true)
    }

    private func close() {
        agent.reset()
        agent.settings.staysOpen ? rest() : panel.orderOut(nil)
    }

    /// Shrinks to just the face. Hiding first gives the keyboard back to the app underneath.
    private func rest() {
        panel.orderOut(nil)
        agent.isResting = true
        panel.show(at: agent.settings.place, takingKeys: false)
    }

    private func followStaysOpen() {
        withObservationTracking {
            _ = agent.settings.staysOpen
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.followStaysOpen()
                if self.agent.settings.staysOpen {
                    if !self.panel.isVisible { self.rest() }
                } else if self.agent.isResting {
                    self.agent.isResting = false
                    self.panel.orderOut(nil)
                }
            }
        }
    }

    private func sendCompanion() {
        guard !agent.settings.hidesCharacter, let screen = panel.screen ?? NSScreen.main else { return }
        companion.leave(from: panel.home, on: screen)
    }

    private func followPhase() {
        withObservationTracking {
            _ = agent.phase
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.followPhase()
                await self.finishUp(self.agent.phase)
            }
        }
    }

    private func finishUp(_ phase: Agent.Phase) async {
        if agent.isWorking { return }
        guard case .done = phase else { return companion.goHome() }
        companion.feel(.happy)
        try? await Task.sleep(for: .seconds(0.9))
        if !agent.isWorking { companion.goHome() }
        try? await Task.sleep(for: .seconds(Self.doneTime))
        if agent.phase == phase { close() }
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
        item.button?.image = Self.menuBarIcon
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("Ask Bumpling…", #selector(openToType), to: menu)
        add("Settings…", #selector(showSettings), to: menu)
        if !SetupView.isComplete { add("Finish Setup…", #selector(showSetup), to: menu) }
        menu.addItem(.separator())
        add("Quit Bumpling", #selector(quit), to: menu)
    }

    /// The character's face, which macOS colours to suit the menu bar.
    private static let menuBarIcon: NSImage = {
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let face = NSBezierPath(ovalIn: NSRect(x: 1.5, y: 1.5, width: 15, height: 15))
            for x in [5.6, 10.2] { face.append(NSBezierPath(roundedRect: NSRect(x: x, y: 6.4, width: 2.2, height: 5.2), xRadius: 1.1, yRadius: 1.1)) }
            face.windingRule = .evenOdd
            face.fill()
            return true
        }
        icon.isTemplate = true
        icon.accessibilityDescription = "Bumpling"
        return icon
    }()

    private func add(_ title: String, _ action: Selector, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func quit() {
        agent.reset()
        NSApp.terminate(nil)
    }

    @objc private func showSetup() {
        if setupWindow == nil {
            let view = SetupView(
                talkKey: agent.settings.talkKey.name, onAccessibilityAllowed: { [weak self] in self?.watcher.start() },
                done: { [weak self] in self?.setupWindow?.close() })
            setupWindow = window("Bumpling Setup", view)
        }
        present(setupWindow)
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let keys = TalkKeyChooser(
                pause: { [weak self] in self?.watcher.pauseTalkKey() }, use: { [weak self] in self?.watcher.use($0) ?? false })
            settingsWindow = window("Bumpling Settings", SettingsView(settings: agent.settings, keys: keys))
        }
        present(settingsWindow)
    }

    private func window(_ title: String, _ view: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow?) {
        // A menu bar app that only asks politely can end up with its window behind the others.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}
