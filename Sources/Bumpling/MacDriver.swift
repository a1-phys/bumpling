import AppKit
import ApplicationServices
import BumplingCore

struct Control {
    let label: String
    let canType: Bool
    let element: AXUIElement
    var anchor: AXUIElement?  // what to point at when the control itself is hidden, as in a closed menu
}

struct TargetApp: Sendable {
    let name: String
    let bundleID: String?
    let pid: pid_t

    init?(_ app: NSRunningApplication?) {
        guard let app else { return nil }
        name = app.localizedName ?? "this app"
        bundleID = app.bundleIdentifier
        pid = app.processIdentifier
    }
}

/// Reads and uses other apps through Accessibility. An actor, so slow apps never freeze the interface.
actor MacDriver {
    /// Marks key presses that Bumpling makes, so they aren't mistaken for the person taking over.
    static let eventTag: Int64 = 0x4E55_4447
    static let maxElements = 4000
    static let readTimeLimit: TimeInterval = 3

    private static let clickRoles: Set = [
        "AXButton", "AXCheckBox", "AXLink", "AXMenuButton", "AXPopUpButton", "AXRadioButton", "AXMenuItem",
        "AXDisclosureTriangle", "AXSwitch",
    ]
    private static let typeRoles: Set = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    private static let skippedSubroles: Set = [
        "AXSecureTextField", "AXCloseButton", "AXMinimizeButton", "AXFullScreenButton", "AXZoomButton",
    ]
    private static let labelAttributes = ["AXTitle", "AXDescription", "AXPlaceholderValue", "AXHelp", "AXIdentifier"]

    // MARK: Reading

    /// Everything that can be clicked or typed in, from the front window and then the menu bar.
    func controls(of app: TargetApp) throws -> [Control] {
        var found: [Control] = []
        walk(try window(of: app)) { element, role in
            if Self.skippedSubroles.contains(string(element, "AXSubrole")) { return false }
            let canType = Self.typeRoles.contains(role)
            if canType || Self.clickRoles.contains(role), (value(element, "AXEnabled") as? Bool) != false {
                found.append(Control(label: label(element), canType: canType, element: element))
            }
            return true
        }
        return found + menuItems(of: app)
    }

    func texts(of app: TargetApp) -> [String] {
        var found: [String] = []
        guard let window = try? window(of: app) else { return [] }
        walk(window) { element, role in
            if role == "AXStaticText" { found.append(clean(string(element, "AXValue"))) }
            return true
        }
        return found.filter { !$0.isEmpty }
    }

    private func menuItems(of app: TargetApp) -> [Control] {
        guard let bar = element(of: app, "AXMenuBar") else { return [] }
        var found: [Control] = []
        for menu in children(bar).dropFirst() {  // the first is the Apple menu, which can shut the Mac down
            walk(menu) { element, role in
                if role == "AXMenuItem", children(element).isEmpty, (value(element, "AXEnabled") as? Bool) != false {
                    let title = clean(string(element, "AXTitle"))
                    if !title.isEmpty { found.append(Control(label: title, canType: false, element: element, anchor: menu)) }
                }
                return true
            }
        }
        return found
    }

    private func window(of app: TargetApp) throws -> AXUIElement {
        for attribute in ["AXFocusedWindow", "AXMainWindow"] {
            // When the screen is locked macOS can return the app itself, which contains itself forever.
            if let window = element(of: app, attribute), string(window, "AXRole") != "AXApplication" { return window }
        }
        throw Failure("I can't see a window in \(app.name).")
    }

    /// Visits elements from top to bottom. Stops at a size and time limit, because some web pages are enormous.
    private func walk(_ root: AXUIElement, visit: (AXUIElement, String) -> Bool) {
        let deadline = Date.now.addingTimeInterval(Self.readTimeLimit)
        var waiting = [root], visited = 0
        while let element = waiting.popLast(), visited < Self.maxElements, Date.now < deadline {
            visited += 1
            if visit(element, string(element, "AXRole")) { waiting.append(contentsOf: children(element).reversed()) }
        }
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success ? result : nil
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String {
        value(element, attribute) as? String ?? ""
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, "AXChildren") as? [AXUIElement] ?? []
    }

    private func element(of app: TargetApp, _ attribute: String) -> AXUIElement? {
        let root = AXUIElementCreateApplication(app.pid)
        AXUIElementSetMessagingTimeout(root, 2)
        guard let found = value(root, attribute), CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
        return (found as! AXUIElement)
    }

    private func label(_ element: AXUIElement) -> String {
        for attribute in Self.labelAttributes {
            let text = clean(string(element, attribute))
            if !text.isEmpty { return text }
        }
        return ""
    }

    private func clean(_ text: String) -> String {
        let visible = text.unicodeScalars.filter { !$0.properties.isDefaultIgnorableCodePoint }
        return String(String.UnicodeScalarView(visible)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Where a control is, measured from the top left of the main screen.
    func frame(of control: Control) -> CGRect? {
        let element = control.anchor ?? control.element
        if control.anchor == nil { AXUIElementPerformAction(element, "AXScrollToVisible" as CFString) }
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position = value(element, "AXPosition"), let extent = value(element, "AXSize"),
            CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(extent) == AXValueGetTypeID(),
            AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// The control the cursor is in, if you can type there.
    func focusedField(of app: TargetApp) -> Control? {
        guard let element = element(of: app, "AXFocusedUIElement") else { return nil }
        guard Self.typeRoles.contains(string(element, "AXRole")) else { return nil }
        return Control(label: label(element), canType: true, element: element)
    }

    /// Asks apps built with web technology to describe their controls, which they don't do by default.
    func wake(_ app: TargetApp) {
        AXUIElementSetAttributeValue(
            AXUIElementCreateApplication(app.pid), "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    // MARK: Acting

    /// Presses the control directly, so the mouse pointer doesn't move.
    func click(_ control: Control) throws {
        guard AXUIElementPerformAction(control.element, "AXPress" as CFString) == .success else {
            throw Failure("\(control.label) didn't respond.")
        }
    }

    func focus(_ control: Control) throws {
        guard AXUIElementSetAttributeValue(control.element, "AXFocused" as CFString, kCFBooleanTrue) == .success else {
            throw Failure("I couldn't put the cursor in \(control.label).")
        }
    }

    /// Types at the cursor. Refuses in password fields.
    func type(_ text: String, in app: TargetApp) async throws {
        try refusePasswordField(in: app)
        for character in text {
            try Task.checkCancellation()
            let units = Array(String(character).utf16)
            post(key: 0, to: app) { $0.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units) }
            try await Task.sleep(for: .milliseconds(12))
        }
    }

    func press(_ press: KeyPress, in app: TargetApp) throws {
        try refusePasswordField(in: app)
        guard let code = KeyPress.namedKeys[press.key] ?? KeyboardLayout.keyCode(for: press.key) else {
            throw Failure("I can't press \(press.name) on this keyboard.")
        }
        let flags = press.modifiers.reduce(into: CGEventFlags()) { flags, modifier in
            switch modifier {
            case .command: flags.insert(.maskCommand)
            case .shift: flags.insert(.maskShift)
            case .option: flags.insert(.maskAlternate)
            case .control: flags.insert(.maskControl)
            }
        }
        post(key: code, to: app) { $0.flags = flags }
    }

    private func post(key: UInt16, to app: TargetApp, set: (CGEvent) -> Void) {
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown) else { continue }
            event.flags = []
            set(event)
            event.setIntegerValueField(.eventSourceUserData, value: Self.eventTag)
            event.postToPid(app.pid)
        }
    }

    private func refusePasswordField(in app: TargetApp) throws {
        let isPassword = element(of: app, "AXFocusedUIElement").map { string($0, "AXSubrole") == "AXSecureTextField" } ?? false
        // macOS also reports which app has secure typing on. Other apps can leave it on in the background.
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let isTypingSecurely = session?["kCGSSessionSecureInputPID"] as? pid_t == app.pid
        if isPassword || isTypingSecurely {
            throw Failure("That's a password field. Please fill it in yourself.")
        }
    }
}
