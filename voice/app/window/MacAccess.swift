import AppKit
import os
import SwiftUI

/// What macOS wants allowed once, or it stops the work later with a question that only a click can answer.
enum MacAccess: String, CaseIterable {
    case click, files, screen  // the first can make the others needless

    /// Since 27.3, macOS has one switch for the files, all apps, the screen and the keyboard, where Accessibility was before.
    static var hasOneSwitch: Bool { ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)) }

    var title: Phrase { switch self { case .files: "All your files"; case .click: Self.hasOneSwitch ? "Your Mac and all apps" : "Click and type"; case .screen: "See the screen" } }
    /// The name of the page in System Settings, because the way there is what people look for. In the English of macOS, see MacNames.
    var page: String {
        switch self {
        case .files: "Full Disk Access"
        case .click: Self.hasOneSwitch ? "System & App Protection Override" : "Accessibility"
        case .screen: "Screen & System Audio Recording"
        }
    }
    var detail: Phrase { "\(mac: page)" }
    /// The same for each of them, so it is said once.
    static var how: Phrase { "In each list, turn on Hey Claude. \(confirm)" }
    static var confirm: Phrase { hasOneSwitch ? "When macOS asks, choose \u{201C}\(mac: "Bypass System Protections")\u{201D}, not \u{201C}\(mac: "Choose Apps")\u{201D}, and confirm. " : "" }

    var permit: Permit { switch self { case .click: .apps; case .files: .files; case .screen: .screen } }

    nonisolated(unsafe) static var pretended: Set<MacAccess>?  // in tests: what is on
    nonisolated(unsafe) static var opened: MacAccess?, openings = 0  // in tests: which list, and how often one was opened
    nonisolated(unsafe) private static var askedAt = Date.distantPast
    var isAllowed: Bool {
        if let on = Self.pretended { return on.contains(self) }
        return Self.seen.map { $0.contains(rawValue) } ?? isOn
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

    /// As an app sees it that has just started. macOS remembers its answers for as long as an app runs, so a switch that somebody has turned on or
    /// off meanwhile can look as before. So a new one is started for it, for a moment, and what that one says counts.
    static var seen: Set<String>? { memory.withLock { $0 } }
    private static let memory = OSAllocatedUnfairLock<Set<String>?>(initialState: nil)
    static func look() async {
        guard pretended == nil, Permit.pretended == nil, Bundle.main.bundleIdentifier != nil else { return }  // a program without an app has none of its own
        let words = await Task.detached { () -> [String] in
            let me = Process(), out = Pipe()
            (me.executableURL, me.arguments, me.standardOutput) = (Bundle.main.executableURL, ["--allowed"], out)
            guard (try? me.run()) != nil else { return [] }
            return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(whereSeparator: \.isWhitespace).map(String.init)
        }.value
        guard words.last == "looked" else { return }  // it was cut off, so what was known stays
        memory.withLock { $0 = Set(words) }
    }
    /// What that one prints.
    static var answer: String { (allCases.filter(\.isOn).map(\.rawValue) + ["sound-\(SoundAccess.own)", "looked"]).joined(separator: " ") }
    static var needsNewStart: Bool {
        guard let seen, pretended == nil, Permit.pretended == nil else { return false }
        return allCases.contains { !$0.isOn && seen.contains($0.rawValue) } || SoundAccess.own != .on && SoundAccess.state == .on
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

    /// macOS asks a second question about the screen, on top of the switch, but only once a picture is really taken. So one is taken now, as
    /// small as it gets and in the way Claude would do it, and thrown away. After some weeks macOS may ask again.
    @MainActor static func takePicture() async {
        guard pretended == nil, CGPreflightScreenCaptureAccess() else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("hey-claude-\(UUID().uuidString).png")
        _ = await Checks.shell("/usr/sbin/screencapture -x -R0,0,8,8 '\(file.path)'", seconds: 5)
        try? FileManager.default.removeItem(at: file)
    }
    static var missing: Int { allCases.filter { !$0.isAllowed }.count }
}

struct AccessRow: View {
    @ObservedObject private var state = AccessState.shared
    private let one: MacAccess, hasButton: Bool
    init(_ one: MacAccess, hasButton: Bool = true) { (self.one, self.hasButton) = (one, hasButton) }
    var body: some View {
        let isOn = state.now.on.contains(one)
        CheckRow(title: one.title, detail: one.detail, state: isOn ? .fine : .waiting, button: isOn || !hasButton ? "" : "Open") { one.ask() }
    }
}

/// The big ones, each with its state.
struct AccessRows: View {
    @ObservedObject private var state = AccessState.shared
    var hasButtons = true
    var body: some View {
        VStack(spacing: 0) {
            ForEach(MacAccess.allCases, id: \.self) { one in
                if one != MacAccess.allCases[0] { Line() }
                AccessRow(one, hasButton: hasButtons)
            }
        }
        .animation(.spring(duration: 0.35), value: state.now.on)
        .task { await state.watch() }
    }
}

/// One page for all of them, from the settings.
struct MacAccessView: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared
    let close: () -> Void

    var body: some View {
        SetupStep(model: model, title: "Mac permissions", text: "This counts for everything Claude does here. \(MacAccess.how)", next: "Done", go: close, isAlone: true) {
            ScrollView {
                VStack(spacing: 12) {
                    Card { PermitRow(.microphone); Line(); PermitRow(.sound); Line(); AccessRows() }
                    Card { SmallRow() }
                    ReachCard(model: model)
                }
                .frame(width: 510).frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize).padding(.top, 12)
        }
        .task { await state.watch() }
    }
}

/// Where Claude gets to. Both are on from the start.
private struct ReachCard: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared

    var body: some View {
        let desktops = state.now.switchesDesktops, browser = model.settings.usesBrowser, hasExtension = state.now.hasExtension == true
        Card {
            Row(title: "Apps on another desktop", detail: "Claude gets there, also from an app in full screen. A setting of macOS") {
                Flip(isOn: desktops) { Reach.switchesDesktops = !desktops; state.refresh() }
            }
            if Reach.anyBrowser != nil {
                Line()
                Row(title: "Your browser", detail: browser && !hasExtension ? "It needs the Claude extension" : "Claude can use websites where you are signed in") {
                    HStack(spacing: 10) {
                        if browser, !hasExtension { Push(title: "Get it") { Reach.getExtension() } }
                        Flip(isOn: browser) { model.set("browser", !browser, restart: true) }
                    }
                }
            }
        }
    }
}
