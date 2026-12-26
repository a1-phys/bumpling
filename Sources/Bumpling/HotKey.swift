import Carbon
import BumplingCore

/// A shortcut that works in every app, and that other apps don't also receive.
@MainActor
final class HotKey {
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onPress: () -> Void
    private let onRelease: () -> Void

    /// Returns nil if another app has already claimed the shortcut.
    init?(_ key: TalkKey, onPress: @escaping () -> Void, onRelease: @escaping () -> Void) {
        self.onPress = onPress
        self.onRelease = onRelease
        var kinds = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let target = GetEventDispatcherTarget()
        InstallEventHandler(
            target,
            { _, event, context in
                let hotKey = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
                let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                MainActor.assumeIsolated { isPress ? hotKey.onPress() : hotKey.onRelease() }
                return noErr
            }, kinds.count, &kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let id = EventHotKeyID(signature: 0x4E55_4447, id: 1)
        guard RegisterEventHotKey(UInt32(key.keyCode), Self.carbon(key.modifiers), id, target, 0, &reference) == noErr else {
            stop()
            return nil
        }
    }

    func stop() {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
        reference = nil
        handler = nil
    }

    private static func carbon(_ modifiers: Set<KeyPress.Modifier>) -> UInt32 {
        modifiers.reduce(0) { flags, modifier in
            switch modifier {
            case .command: flags | UInt32(cmdKey)
            case .shift: flags | UInt32(shiftKey)
            case .option: flags | UInt32(optionKey)
            case .control: flags | UInt32(controlKey)
            }
        }
    }
}
