import AppKit
import SwiftUI

/// The one window of the app: the setup, and later the settings.
@MainActor
final class AppWindow: NSObject, NSWindowDelegate {
    let model: Model
    private var window: NSWindow?

    init(model: Model) { self.model = model }

    func showSettings() { show(SettingsView(model: model), "Settings") }
    func showSetup(at step: Int = 0) {
        (model.step, model.learnsLong) = (step, false)
        show(SetupView(model: model), "Set up Hey Claude")
    }

    func showMacAccess() { show(MacAccessView(model: model) { [weak self] in self?.showSettings() }.padding(.top, 40).ignoresSafeArea(), "Mac permissions") }

    func showNews(_ needs: [Need], version: String, closed: @escaping () -> Void) {
        show(NewsView(model: model, needs: needs, version: version) { [weak self] in self?.close() }.padding(.top, 40).ignoresSafeArea(), "Hey Claude \(version)")
        onClose = closed
    }
    private var onClose: (() -> Void)?

    func showLearning(long: Bool = false) {
        model.learnsLong = long
        show(LearnView(model: model) { [weak self] in self?.showSettings() }.padding(.top, 40).ignoresSafeArea(), "Your voice")
    }

    private func show(_ view: some View, _ title: String) {
        let new = window ?? {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 560), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(Look.back)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            return window
        }()
        new.title = title
        new.contentView = NSHostingView(rootView: view.frame(width: 680, height: 560).background(Look.back).environment(\.colorScheme, .dark))
        window = new
        model.isOpen = true
        NSApp.activate(ignoringOtherApps: true)
        new.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }

    func windowWillClose(_: Notification) {
        model.isOpen = false
        onClose?()
        onClose = nil
        DispatchQueue.main.async { [self] in if !model.isOpen { window?.contentView = NSView() } }  // or it goes on moving, unseen
    }

    /// For pictures of it, also while the Mac is locked.
    func picture() -> Data? {
        guard let view = window?.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: image)
        return image.representation(using: .png, properties: [:])
    }
}
