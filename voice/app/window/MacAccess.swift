import AppKit
import AVFoundation
import Contacts
import CoreBluetooth
import CoreLocation
import EventKit
import Photos
import SwiftUI

/// What macOS wants allowed once, or it stops the work later with a question that only a click can answer.
enum MacAccess: String, CaseIterable {
    case click, files, screen  // the first can make the others needless

    /// Since 27.3, macOS has one switch for the files, all apps, the screen and the keyboard, where Accessibility was before.
    static var hasOneSwitch: Bool { ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)) }

    var title: String { switch self { case .files: "All your files"; case .click: Self.hasOneSwitch ? "Your Mac and all apps" : "Click and type"; case .screen: "See the screen" } }
    /// The name of the page in System Settings, because the way there is what people look for.
    var page: String {
        switch self {
        case .files: "Full Disk Access"
        case .click: Self.hasOneSwitch ? "System & App Protection Override" : "Accessibility"
        case .screen: "Screen & System Audio Recording"
        }
    }
    var detail: String { page }
    /// The same for each of them, so it is said once.
    static var how: String { "In each list, turn on Hey Claude. \(confirm)" }
    static var confirm: String { hasOneSwitch ? "When macOS asks, choose \u{201C}Bypass System Protections\u{201D}, not \u{201C}Choose Apps\u{201D}, and confirm. " : "" }

    nonisolated(unsafe) static var pretended: Set<MacAccess>?  // in tests: what is on
    nonisolated(unsafe) static var opened: MacAccess?, openings = 0  // in tests: which list, and how often one was opened
    nonisolated(unsafe) private static var askedAt = Date.distantPast
    var isAllowed: Bool {
        if let on = Self.pretended { return on.contains(self) }
        return isOn || Self.fresh.contains(self)
    }
    /// Only an app with access to all files can open these. They are not read. More than one, because macOS moves them around.
    private static let guarded = ["/Library/Application Support/com.apple.TCC/TCC.db", "/Library/Preferences/com.apple.TimeMachine.plist", "~/Library/Safari", "~/Library/Messages"]
    /// As this running app sees it. It can miss a switch that was turned on after it had started.
    var isOn: Bool {
        switch self {
        case .files: Self.guarded.contains { path in let file = open((path as NSString).expandingTildeInPath, O_RDONLY); if file >= 0 { close(file) }; return file >= 0 }
        case .click: AXIsProcessTrusted()
        case .screen: CGPreflightScreenCaptureAccess()
        }
    }

    /// As an app sees it that has just started. So a new switch turns green at once, and the app opens again when the page is done.
    nonisolated(unsafe) private(set) static var fresh: Set<MacAccess> = []
    static var needsNewStart: Bool { pretended == nil && allCases.contains { !$0.isOn && fresh.contains($0) } }
    static func look() async {
        guard pretended == nil, allCases.contains(where: { !$0.isOn }) else { return }
        let words = await Task.detached { () -> String in
            let me = Process(), out = Pipe()
            (me.executableURL, me.arguments, me.standardOutput) = (Bundle.main.executableURL, ["--allowed"], out)
            guard (try? me.run()) != nil else { return "" }
            return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        }.value
        fresh = Set(words.split(whereSeparator: \.isWhitespace).compactMap { MacAccess(rawValue: String($0)) })
    }

    /// Asking puts the app into the list there. Turning it on is up to the user, because macOS lets no app do that.
    func ask() {
        // A second click, or a click just when it goes on by itself, is the same wish.
        guard Self.opened != self || -Self.askedAt.timeIntervalSinceNow > 1.5 else { return }
        (Self.opened, Self.askedAt) = (self, .now)
        Self.openings += 1
        guard Self.pretended == nil else { return }
        switch self {
        case .files: break  // looking for it has already done it
        case .click: _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary)
        case .screen: CGRequestScreenCaptureAccess()
        }
        let page = switch self { case .files: "AllFiles"; case .click: "Accessibility"; case .screen: "ScreenCapture" }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(page)")!)
        if self == .files, Self.hasOneSwitch { Self.goInside() }
    }
    /// See FilesList. Without the first switch it cannot, and then the page around the list is open, as before.
    private static func goInside() {
        let me = Process()
        (me.executableURL, me.arguments) = (Bundle.main.executableURL, ["--open-files-list"])
        try? me.run()
    }

    /// What macOS asks for each on its own. It does so once, so let it do that now and not in the middle of the work.
    @MainActor static func askTheRest() async {
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        _ = try? await EKEventStore().requestFullAccessToEvents()
        _ = try? await EKEventStore().requestFullAccessToReminders()
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        _ = await AVCaptureDevice.requestAccess(for: .video)
        location = CLLocationManager()
        location?.requestWhenInUseAuthorization()
        bluetooth = CBCentralManager()
        await takePicture()
    }
    /// macOS asks a second question about the screen, on top of the switch, but only once a picture is really taken. So one is taken now, as
    /// small as it gets and in the way Claude would do it, and thrown away. After some weeks macOS may ask again.
    @MainActor private static func takePicture() async {
        guard pretended == nil, CGPreflightScreenCaptureAccess() else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("hey-claude-\(UUID().uuidString).png")
        _ = await Checks.shell("/usr/sbin/screencapture -x -R0,0,8,8 '\(file.path)'", seconds: 5)
        try? FileManager.default.removeItem(at: file)
    }
    @MainActor private static var location: CLLocationManager?, bluetooth: CBCentralManager?  // the question only stays while they are there
    static var hasAskedTheRest: Bool {
        CNContactStore.authorizationStatus(for: .contacts) != .notDetermined && EKEventStore.authorizationStatus(for: .event) != .notDetermined
            && EKEventStore.authorizationStatus(for: .reminder) != .notDetermined && PHPhotoLibrary.authorizationStatus(for: .readWrite) != .notDetermined
            && AVCaptureDevice.authorizationStatus(for: .video) != .notDetermined && CBCentralManager.authorization != .notDetermined
    }

    static var missing: Int { allCases.filter { !$0.isAllowed }.count }
}

/// The big ones, each with its state.
struct AccessRows: View {
    @ObservedObject private var state = AccessState.shared
    var hasButtons = true
    var body: some View {
        VStack(spacing: 0) {
            ForEach(MacAccess.allCases.map { ($0, state.now.on.contains($0)) }, id: \.0) { one, isOn in
                if one != MacAccess.allCases[0] { Line() }
                CheckRow(title: one.title, detail: one.detail, state: isOn ? .fine : .waiting, button: isOn || !hasButtons ? "" : "Open") { one.ask() }
            }
        }
        .animation(.spring(duration: 0.35), value: state.now.on)
        .task { await state.watch() }
    }
}

/// One page for all of them, from the settings. None of them has to be allowed.
struct MacAccessView: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared
    let close: () -> Void

    var body: some View {
        SetupStep(model: model, title: "So that nothing stops Claude", text: "Allow these once, and macOS does not ask in the middle of the work. \(MacAccess.how)", next: "Done", go: close, isAlone: true) {
            VStack(spacing: 14) {
                Card { AccessRows() }
                Card {
                    let isAsked = state.now.hasAskedTheRest
                    CheckRow(title: "Contacts, calendar, photos and more", detail: isAsked ? "macOS has asked you for all of them" : "Eight short questions of macOS. Now, instead of in the middle of the work", state: isAsked ? .fine : .waiting, button: isAsked ? "" : "Ask me") {
                        Task { await MacAccess.askTheRest() }
                    }
                }
                ReachCard(model: model)
                Text(state.now.missing == 0 ? "All set." : "This counts for everything Claude runs here. macOS may open Hey Claude again for it.").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
            }
            .frame(width: 510)
        }
        .task { await state.watch() }
    }
}

/// Where Claude gets to. Both are on from the start.
private struct ReachCard: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared

    var body: some View {
        let desktops = state.now.switchesDesktops, browser = model.settings.usesBrowser
        Card {
            Row(title: "Apps on another desktop", detail: "Claude gets there, also from an app in full screen. A setting of macOS") {
                Flip(isOn: desktops) { Reach.switchesDesktops = !desktops; state.refresh() }
            }
            if Reach.browser != nil {
                Line()
                Row(title: "Your browser", detail: browser && !state.now.hasExtension ? "It needs the Claude extension" : "Claude can use websites where you are signed in") {
                    HStack(spacing: 10) {
                        if browser, !state.now.hasExtension { Push(title: "Get it") { Reach.getExtension() } }
                        Flip(isOn: browser) { model.set("browser", !browser, restart: true) }
                    }
                }
            }
        }
    }
}
