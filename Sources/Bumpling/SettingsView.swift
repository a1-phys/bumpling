import BumplingCore
import SwiftUI

struct SettingsView: View {
    @Bindable var settings: Settings
    let keys: TalkKeyChooser
    @State private var opensAtLogin = Settings.opensAtLogin
    @State private var loginProblem: String?
    @State private var isConfirmingVoice = false

    var body: some View {
        Form {
            Section("Talking") {
                LabeledContent {
                    TalkKeyButton(settings: settings, keys: keys)
                } label: {
                    Text("Talk key")
                    Text("Hold it to talk. Tap it to type.")
                }
                Toggle("Say answers out loud", isOn: $settings.saysAnswers)
            }
            Section("Before it acts") {
                Toggle(isOn: $settings.showsPlanFirst) {
                    Text("Show me the plan first")
                    Text("Waits for you to press Start. Risky steps always ask, whatever you choose.")
                }
                Toggle("Ask before every step", isOn: $settings.asksEveryStep)
                Toggle(isOn: spokenAnswers) {
                    Text("Answer questions by voice")
                    Text("Hold the talk key and say yes or no. Spending money still needs a click.")
                }
            }
            Section("Web") {
                Picker("Browser", selection: $settings.browser) {
                    Text("Default (\(Apps.defaultBrowser))").tag("")
                    ForEach(Apps.browsers, id: \.id) { Text($0.name).tag($0.id) }
                }
                Picker("Search with", selection: $settings.searchEngine) {
                    ForEach(SearchEngine.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            Section("Appearance") {
                Picker("Show Bumpling at the", selection: $settings.place) {
                    ForEach(PanelPlace.allCases) { Text($0.rawValue).tag($0) }
                }
                Toggle(isOn: $settings.staysOpen) {
                    Text("Keep Bumpling on screen")
                    Text("Leaves its face there until you click its cross. It still only listens while you hold the talk key.")
                }
                Toggle("Fly to what it's pressing", isOn: Binding { !settings.hidesCharacter } set: { settings.hidesCharacter = !$0 })
                Toggle("Open at login", isOn: login)
                if let loginProblem { Text(loginProblem).font(.callout).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .tint(.violet)
        .frame(width: 470, height: 760)
        .alert("Let your voice allow risky steps?", isPresented: $isConfirmingVoice) {
            Button("Turn On") { settings.takesSpokenAnswers = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("When Bumpling asks before something like Send or Delete, you'll be able to answer out loud. It could mishear you, and anyone at your keyboard could do it too.")
        }
    }

    private var spokenAnswers: Binding<Bool> {
        Binding { settings.takesSpokenAnswers } set: { isOn in
            if isOn { isConfirmingVoice = true } else { settings.takesSpokenAnswers = false }
        }
    }

    private var login: Binding<Bool> {
        Binding { opensAtLogin } set: { isOn in
            do {
                try Settings.setOpensAtLogin(isOn)
                loginProblem = nil
            } catch {
                loginProblem = error.localizedDescription
            }
            opensAtLogin = Settings.opensAtLogin
        }
    }
}

/// How the Settings window changes the key that's being watched for.
struct TalkKeyChooser {
    let pause: () -> Void
    let use: (TalkKey) -> Bool  // false if another app has it
}

/// Click it, then press the key you want.
private struct TalkKeyButton: View {
    let settings: Settings
    let keys: TalkKeyChooser
    @State private var monitor: Any?
    @State private var heldModifier: UInt16?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Button(action: monitor == nil ? listen : cancel) {
                Text(monitor == nil ? settings.talkKey.name : "Press a key…")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .frame(minWidth: 96)
            }
            .controlSize(.large)
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.orange).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            } else if monitor != nil {
                Text("Esc to cancel").font(.callout).foregroundStyle(.secondary)
            }
        }
        .onDisappear(perform: cancel)
    }

    private func listen() {
        problem = nil
        keys.pause()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            MainActor.assumeIsolated { handle(event) }
            return nil
        }
    }

    private func handle(_ event: NSEvent) {
        if event.type == .flagsChanged {
            // A modifier only counts once it's let go without another key, or ⌃Space could never be chosen.
            if heldModifier == event.keyCode {
                heldModifier = nil
                choose(event.keyCode, [])
            } else {
                heldModifier = event.keyCode
            }
            return
        }
        heldModifier = nil
        if event.keyCode == 53 { return cancel() }
        let flags: [(NSEvent.ModifierFlags, BumplingCore.KeyPress.Modifier)] = [
            (.control, .control), (.option, .option), (.shift, .shift), (.command, .command),
        ]
        choose(event.keyCode, Set(flags.filter { event.modifierFlags.contains($0.0) }.map(\.1)))
    }

    private func choose(_ code: UInt16, _ modifiers: Set<BumplingCore.KeyPress.Modifier>) {
        switch TalkKey.choose(keyCode: code, modifiers: modifiers, character: KeyboardLayout.character(for: code) ?? "") {
        case .unsuitable(let reason):
            problem = reason
        case .key(let key):
            guard keys.use(key) else {
                keys.pause()
                problem = "Another app is already using \(key.name)."
                return
            }
            settings.talkKey = key
            problem = nil
            stopListening()
        }
    }

    private func cancel() {
        guard monitor != nil else { return }
        problem = nil
        stopListening()
        _ = keys.use(settings.talkKey)
    }

    private func stopListening() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        heldModifier = nil
    }
}
