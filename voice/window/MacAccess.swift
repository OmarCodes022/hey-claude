import AppKit
import Contacts
import EventKit
import Photos
import SwiftUI

/// What macOS wants allowed once, or it stops the work later with a question that only a click can answer.
enum MacAccess: CaseIterable {
    case files, click, screen

    var title: String { switch self { case .files: "All your files"; case .click: "Click and type"; case .screen: "See the screen" } }
    var detail: String {
        switch self {
        case .files: "Or macOS asks again for Downloads, Documents and others"
        case .click: "For apps that Claude can only use like you do"
        case .screen: "So that Claude sees what it clicks"
        }
    }

    var isAllowed: Bool {
        switch self {
        case .files: (try? FileHandle(forReadingFrom: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db"))) != nil
        case .click: AXIsProcessTrusted()
        case .screen: CGPreflightScreenCaptureAccess()
        }
    }

    /// Asking puts the app into the list there. Turning it on is up to the user, because macOS lets no app do that.
    func ask() {
        switch self {
        case .files: break  // looking for it has already done it
        case .click: _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary)
        case .screen: CGRequestScreenCaptureAccess()
        }
        let page = switch self { case .files: "AllFiles"; case .click: "Accessibility"; case .screen: "ScreenCapture" }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(page)")!)
    }

    /// Contacts, calendar, reminders and photos: macOS asks for each once, so let it do that now and not in the middle of the work.
    @MainActor static func askTheRest() async {
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        _ = try? await EKEventStore().requestFullAccessToEvents()
        _ = try? await EKEventStore().requestFullAccessToReminders()
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }
    static var hasAskedTheRest: Bool {
        CNContactStore.authorizationStatus(for: .contacts) != .notDetermined && EKEventStore.authorizationStatus(for: .event) != .notDetermined
            && EKEventStore.authorizationStatus(for: .reminder) != .notDetermined && PHPhotoLibrary.authorizationStatus(for: .readWrite) != .notDetermined
    }

    static var missing: Int { allCases.filter { !$0.isAllowed }.count }
}

/// One page for all of them, in the setup and from the settings. None of them has to be allowed.
struct MacAccessView: View {
    @ObservedObject var model: Model
    var close: (() -> Void)?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let missing = MacAccess.missing
            SetupStep(model: model, title: "So that nothing stops Claude", text: "Allow these once, and macOS does not ask in the middle of the work. Turn on Claude Voice in the list that opens.",
                      next: close != nil ? "Done" : missing == 0 ? "Continue" : "Later", go: close, isAlone: close != nil) {
                VStack(spacing: 14) {
                    Card {
                        ForEach(MacAccess.allCases, id: \.self) { one in
                            let isAllowed = one.isAllowed
                            if one != .files { Line() }
                            CheckRow(title: one.title, detail: one.detail, state: isAllowed ? .fine : .waiting, button: isAllowed ? "" : "Allow") { one.ask() }
                        }
                        Line()
                        let isAsked = MacAccess.hasAskedTheRest
                        CheckRow(title: "Contacts, calendar, reminders and photos", detail: isAsked ? "macOS has asked you for all of them" : "Four short questions now, instead of later", state: isAsked ? .fine : .waiting, button: isAsked ? "" : "Ask me") {
                            Task { await MacAccess.askTheRest() }
                        }
                    }
                    Text(missing == 0 ? "All set." : "macOS may want to open Claude Voice again for it. That is fine.").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
                }
                .frame(width: 510)
            }
        }
    }
}
