import AppKit
import BumplingCore

/// Watches for the talk key, Esc, and the person taking over the mouse or keyboard.
@MainActor
final class InputWatcher {
    private static let escapeKey: UInt16 = 53
    private static let tapLength: TimeInterval = 0.3

    var onTalkKeyDown: () -> Void = {}  // might turn out to be a tap
    var onTalkHeld: () -> Void = {}
    var onTalkEnd: () -> Void = {}
    var onTalkTap: () -> Void = {}
    var onTalkSpoiled: () -> Void = {}  // the key was part of a normal shortcut, not for talking
    var onEscape: () -> Void = {}
    var onDoubleEscape: () -> Void = {}
    var onTakeover: () -> Void = {}

    private var talkKey: TalkKey?  // nil while a new one is being chosen
    private var hotKey: HotKey?
    private var monitors: [Any] = []
    private var escape = DoublePress()
    private var talkStarted: TimeInterval?

    /// Watching other apps' keys only works once Accessibility is allowed, so call this again after that.
    func start() {
        monitors.forEach(NSEvent.removeMonitor)
        let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event, inOtherApp: true) }
            },
            NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
                let isForBumpling = MainActor.assumeIsolated {
                    guard let self, self.talkKey != nil else { return false }  // Settings is choosing a key
                    self.handle(event, inOtherApp: false)
                    return event.type == .keyDown && event.keyCode == Self.escapeKey
                }
                return isForBumpling ? nil : event
            },
        ].compactMap { $0 }
    }

    /// Returns false if another app has already claimed the key.
    func use(_ key: TalkKey) -> Bool {
        pauseTalkKey()
        talkKey = key
        if key.isModifier { return true }
        hotKey = HotKey(
            key, onPress: { [weak self] in self?.talkKeyDown(at: ProcessInfo.processInfo.systemUptime) },
            onRelease: { [weak self] in self?.talkKeyUp(at: ProcessInfo.processInfo.systemUptime) })
        return hotKey != nil
    }

    /// Lets the Settings window see the key instead while a new one is chosen.
    func pauseTalkKey() {
        hotKey?.stop()
        hotKey = nil
        talkStarted = nil
        talkKey = nil
    }

    private func handle(_ event: NSEvent, inOtherApp: Bool) {
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == MacDriver.eventTag { return }
        switch event.type {
        case .flagsChanged where event.keyCode == talkKey?.keyCode:
            guard let mask = TalkKey.modifierKeys[event.keyCode]?.mask else { return }
            event.modifierFlags.rawValue & mask != 0 ? talkKeyDown(at: event.timestamp) : talkKeyUp(at: event.timestamp)
        case .keyDown where event.keyCode == Self.escapeKey:
            if !event.isARepeat { escape.press(at: event.timestamp) ? onDoubleEscape() : onEscape() }
        case .keyDown:
            if talkStarted != nil {
                talkStarted = nil
                onTalkSpoiled()
            } else if inOtherApp {
                onTakeover()
            }
        case .leftMouseDown, .rightMouseDown:
            if inOtherApp { onTakeover() }
        default:
            break
        }
    }

    private func talkKeyDown(at time: TimeInterval) {
        guard talkStarted == nil else { return }
        talkStarted = time
        onTalkKeyDown()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.tapLength) { [weak self] in
            if self?.talkStarted == time { self?.onTalkHeld() }
        }
    }

    private func talkKeyUp(at time: TimeInterval) {
        guard let started = talkStarted else { return }
        talkStarted = nil
        time - started < Self.tapLength ? onTalkTap() : onTalkEnd()
    }
}
