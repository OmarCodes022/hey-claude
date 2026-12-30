import AppKit
import SwiftUI

/// Exactly as big as the sign, so a click beside it goes to what is there. It never takes the focus.
final class SignPanel: NSPanel {
    init(sign: Sign) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Edge.size, height: Edge.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = SignTouch(rootView: SignView(sign: sign))
        view.sizingOptions = []
        contentView = view
    }

    func place(_ new: CGRect) {
        guard new != frame else { return }
        setFrame(new, display: true)
        invalidateShadow()
    }

    func appear(at new: CGRect, fades: Bool) {
        alphaValue = fades ? 0 : 1
        place(new)
        contentView?.layoutSubtreeIfNeeded()
        orderFrontRegardless()
        if fades { NSAnimationContext.runAnimationGroup { $0.duration = 0.3; animator().alphaValue = 1 } }
    }

    func fade() {
        ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; animator().alphaValue = 0 }, completionHandler: { MainActor.assumeIsolated { self.close() } })
    }
}

/// Clicks and drags. The view only draws: whether something was a click is known when the mouse is let go.
private final class SignTouch: NSHostingView<SignView> {
    private var sign: Sign { rootView.sign }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { sign.down(at: sign.mouse()) }
    override func mouseDragged(with event: NSEvent) { sign.drag(to: sign.mouse()) }
    override func mouseUp(with event: NSEvent) { sign.up(at: sign.mouse()) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard !trackingAreas.contains(where: { $0.owner === self && $0.userInfo?["sign"] != nil }) else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved], owner: self, userInfo: ["sign": true]))
    }
    override func mouseEntered(with event: NSEvent) { sign.over(sign.mouse()) }
    override func mouseMoved(with event: NSEvent) { sign.over(sign.mouse()) }
    override func mouseExited(with event: NSEvent) { sign.left() }
}
