import AppKit
import SwiftUI

/// Floats above other apps without taking the focus away from them.
final class Panel: NSPanel {
    private static let size = NSSize(width: 512, height: 640)

    init(_ view: some View) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = FirstClickView(rootView: view)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { true }

    private var place = PanelPlace.bottom

    /// The middle of the small panel shown while it works, where the character sets off from.
    var home: CGPoint {
        let inset = PanelView.margin + 30
        return CGPoint(x: frame.midX, y: place == .top ? frame.maxY - inset : frame.minY + inset)
    }

    /// Shows on the screen the pointer is on.
    func show(at place: PanelPlace, takingKeys: Bool) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            setFrame(NSRect(x: area.midX - Self.size.width / 2, y: place == .top ? area.maxY - Self.size.height : area.minY, width: Self.size.width, height: Self.size.height), display: true)
        }
        self.place = place
        takingKeys ? makeKeyAndOrderFront(nil) : orderFrontRegardless()
    }
}

/// Lets the first click press a button. Normally it would only select the panel, and Stop shouldn't need two clicks.
private final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
