import AppKit
import SwiftUI

/// The small burst at the top of the screen. Click it to talk, right-click it for the menu.
@MainActor
final class MenuBar: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let listen: () -> Void

    init(listen: @escaping () -> Void) {
        self.listen = listen
        super.init()
        let renderer = ImageRenderer(content: Burst(state: "menu", level: 0, time: 0).scaleEffect(0.6)
            .frame(width: 20, height: 20))
        renderer.scale = 2
        item.button?.image = renderer.nsImage
        item.button?.toolTip = "Talk to Claude (Control-Option-C)"
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    /// Faded while another app has the microphone.
    var isPaused = false {
        didSet { item.button?.appearsDisabled = isPaused }
    }

    @objc private func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { return listen() }
        let menu = NSMenu()
        let talk = NSMenuItem(title: "Talk to Claude", action: #selector(talk), keyEquivalent: "c")
        talk.keyEquivalentModifierMask = [.control, .option]
        talk.target = self
        menu.addItem(talk)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Claude Voice", action: #selector(NSApplication.terminate), keyEquivalent: ""))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func talk() { listen() }
}
