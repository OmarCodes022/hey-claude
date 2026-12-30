import AppKit
import ServiceManagement

/// Starts the app when you log in. macOS keeps this setting, under Login Items in System Settings.
@MainActor
enum Login {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    /// After the app got another name or place.
    static func keep() { if !isOn { try? SMAppService.mainApp.register() } }

    static func toggle(failed: @escaping (Phrase) -> Void) -> MenuBar.Switch {
        let app = SMAppService.mainApp
        return .init(title: "Start at login", isOn: { app.status == .enabled }, turn: {
            do {
                if app.status == .enabled { try app.unregister() } else { try app.register() }
                if app.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }  // you turned it off there
            } catch { failed("Start at login did not change: \(error.localizedDescription)") }
        })
    }
}
