import AppKit
import SwiftUI

/// The small burst at the top of the screen. Click it to talk, right-click it for the menu.
@MainActor
final class MenuBar: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let listen: () -> Void, showClaude: () -> Void
    var openSettings: () -> Void = {}

    init(listen: @escaping () -> Void, showClaude: @escaping () -> Void) {
        (self.listen, self.showClaude) = (listen, showClaude)
        super.init()
        let renderer = ImageRenderer(content: Burst(state: .hidden, level: 0, time: 0).scaleEffect(0.6)
            .frame(width: 20, height: 20))
        renderer.scale = 2
        item.button?.image = renderer.nsImage
        item.button?.setAccessibilityLabel("Hey Claude")

        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    /// What you can turn on and off, in the order of the menu.
    struct Switch { let title: Phrase, isOn: () -> Bool, turn: () -> Void; var onTitle: () -> String? = { nil } }
    var switches: [Switch] = []

    /// For talking, to show it. Set again whenever a setting has changed, and the language is one.
    var shortcut: String? {
        didSet {
            item.button?.toolTip = shown("Talk to Claude") + (shortcut.map { " (\($0))" } ?? "")
            item.button?.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: shown("Open the menu")) { [weak self] in self?.showMenu(); return true }])
        }
    }

    /// Faded while another app has the microphone.
    var isPaused = false {
        didSet { item.button?.appearsDisabled = isPaused }
    }

    @objc private func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { return listen() }
        showMenu()
    }

    private func showMenu() {
        let menu = NSMenu()
        let talk = NSMenuItem(title: shown("Talk to Claude") + (shortcut.map { "  \($0)" } ?? ""), action: #selector(talk), keyEquivalent: "")
        talk.target = self
        menu.addItem(talk)
        let window = NSMenuItem(title: shown("Show Claude\u{2019}s screen"), action: #selector(show), keyEquivalent: "")
        window.target = self
        menu.addItem(window)
        let settings = NSMenuItem(title: shown("Settings\u{2026}"), action: #selector(open), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        for (index, option) in switches.enumerated() {
            let entry = NSMenuItem(title: option.isOn() ? option.onTitle() ?? option.title.text : option.title.text, action: #selector(turn), keyEquivalent: "")
            (entry.target, entry.tag, entry.state) = (self, index, option.isOn() ? .on : .off)
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: shown("Quit Hey Claude"), action: #selector(NSApplication.terminate), keyEquivalent: ""))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func talk() { listen() }
    @objc private func turn(_ entry: NSMenuItem) { switches[entry.tag].turn() }
    @objc private func show() { showClaude() }
    @objc private func open() { openSettings() }
}
