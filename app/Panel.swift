import AppKit
import SwiftUI

/// A see-through window above everything. It never takes focus or blocks clicks.
final class OverlayPanel: NSPanel {
    init(model: OverlayModel) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let view = ClickableView(rootView: OverlayView(model: model))
        view.sizingOptions = []  // else long text stretches the window, and pushes the pill off the screen
        contentView = view
    }

    /// Whether the mouse is over the pill. SwiftUI measures from the top, the screen from the bottom.
    func isHovered(_ pill: CGRect) -> Bool {
        let area = NSRect(x: frame.minX + pill.minX, y: frame.maxY - pill.maxY, width: pill.width, height: pill.height)
        return isVisible && area.contains(NSEvent.mouseLocation)
    }

    /// Show at the bottom of the screen that has the mouse, just above the Dock.
    func present() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.minY))
        orderFrontRegardless()
    }
}

/// Lets a button work on the first click, even though another app is in front.
private final class ClickableView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
