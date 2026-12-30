import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: Model
    static let pages: [(String, Phrase)] = [("gearshape", "General"), ("mic", Phrase(said: "Listening", french: "\u{C9}coute")), ("speaker.wave.2", "Sound and language"), ("capsule", "Pop-up"), ("sparkles", "Claude"), ("questionmark.circle", "Help")]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Self.pages.indices, id: \.self) { index in
                    Button { model.stopWaiting(); model.page = index } label: {
                        HStack(spacing: 9) {
                            Image(systemName: Self.pages[index].0).font(.system(size: 13, weight: .medium)).foregroundStyle(index == model.page ? .white : orange).frame(width: 18)
                            Text(Self.pages[index].1.text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(index == model.page ? 1 : 0.8)).fixedSize()
                        }
                        .padding(.horizontal, 9).frame(width: 170, height: 30, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 7).fill(index == model.page ? orange.opacity(0.85) : .white.opacity(0.001)))
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(index == model.page ? .isSelected : [])
                }
                Spacer()
            }
            .padding(10).padding(.top, 34).frame(maxHeight: .infinity).background(.black.opacity(0.22))
            VStack(alignment: .leading, spacing: 13) {
                Text(Self.pages[model.page].1.text).font(.system(size: 15, weight: .bold)).foregroundStyle(.white.opacity(0.95))
                ScrollView { VStack(alignment: .leading, spacing: 13) { page }.frame(maxWidth: .infinity, alignment: .leading) }.scrollBounceBehavior(.basedOnSize)
            }
            .padding([.horizontal, .top], 16).padding(.bottom, 12)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private var page: some View {
        switch model.page {
        case 0: GeneralPage(model: model)
        case 1: ListeningPage(model: model)
        case 2: SoundPage(model: model)
        case 3: PopupPage(model: model)
        case 4: ClaudePage(model: model)
        default: HelpPage(model: model)
        }
    }
}

private struct GeneralPage: View {
    @ObservedObject var model: Model
    @ObservedObject private var access = AccessState.shared
    var body: some View {
        Card {
            Row(title: "Start at login") { LoginFlip(model: model) }
            Line()
            Row(title: "Tell me about updates", detail: "Looks on GitHub once a day. You choose: now, later, or not this one") {
                Flip(isOn: model.settings.tellsUpdates) { model.set("tells_updates", !model.settings.tellsUpdates) }
            }
        }
        Card {
            key(.talk, model.settings.isPushToTalk ? "Hold to talk" : "Talk", "Click a shortcut, then press the new one")
            Line()
            key(.dismiss, "Dismiss", "Only works while it listens or talks")
            Line()
            key(.stop, "Stop", "Only works while there is something to stop")
        }
        PauseCard(model: model)
        Card {
            let missing = access.now.missing, isDeaf = access.now.permits[.sound] == .off
            Row(title: "Mac permissions", detail: isDeaf ? "The sound of other apps is off, and it needs that" : missing == 0 ? "All allowed" : "\(missing) can still stop Claude") { Push(title: "Show") { model.app.appWindow.showMacAccess() } }
        }
        .task { access.refresh() }
    }

    private func key(_ key: HotKeys.Key, _ title: Phrase, _ detail: Phrase) -> some View {
        Row(title: title, detail: model.waitsFor != key ? detail : !model.problem.isEmpty ? Phrase(said: model.problem) : key == .talk && model.settings.isPushToTalk ? "Press it now, or tap Command twice" : "Press it now, or tap Command twice. Delete turns it off") {
            KeyField(label: model.label(key), isWaiting: model.waitsFor == key) { model.wait(for: key) }
        }
    }
}

struct LoginFlip: View {
    @ObservedObject var model: Model
    @State private var isOn = SMAppService.mainApp.status == .enabled
    var body: some View {
        Flip(isOn: isOn) {
            Login.toggle { model.app.tell($0) }.turn()
            isOn = SMAppService.mainApp.status == .enabled
        }
        .task { try? await Task.sleep(for: .seconds(0.3)); isOn = SMAppService.mainApp.status == .enabled }  // the setup may have just turned it on
    }
}

private struct ListeningPage: View {
    @ObservedObject var model: Model
    /// The usual ones, and the one somebody asked for by voice.
    private var seconds: [Double] { Set([0, 2, 3, 4, 6, 8, 10, 15, 20, model.settings.listenSeconds]).sorted() }
    var body: some View {
        let isPush = model.settings.isPushToTalk
        Card {
            Row(title: "How you talk") { EmptyView() }
            Line()
            Mark(title: "Hands-free", detail: "Say \u{201C}\(model.settings.call)\u{201D}, then talk. Best in quiet places", isOn: !isPush) { model.talk("hands_free") }
            Line()
            Mark(title: "Push to talk", detail: "Hold \(model.settings.talkKey) while you talk, let go to send. Best in loud places", isOn: isPush) { model.talk("push_to_talk") }
        }
        Card {
            Row(title: "Microphone", detail: "Changes it for the whole Mac") {
                HStack(spacing: 11) {
                    Meter(level: model.level)
                    Picker(options: model.microphones, value: model.microphone) { model.use(microphone: $0) }
                }
            }
            Line()
            Row(title: "Its name", detail: model.settings.knowsLongName ? "The longer one is safer" : "The longer one is safer. You say it ten times first") {
                Choice(options: [("claude", "Claude"), ("hey-claude", "Hey Claude")], value: model.settings.wake) { model.call(it: $0) }
            }
            .modifier(Faded(isOn: isPush))
        }
        Group { waking }.modifier(Faded(isOn: isPush))
    }

    /// Only hands free needs it. It stays there, so that nothing jumps.
    private struct Faded: ViewModifier {
        let isOn: Bool
        func body(content: Content) -> some View { content.disabled(isOn).opacity(isOn ? 0.4 : 1) }
    }

    @ViewBuilder private var waking: some View {
        Card {
            Row(title: "How easily it wakes up", detail: "Say its name. Green has to pass the dot") {
                Slide(value: model.easily, level: model.heardAt) { model.set("wakes_easily", abs($0 - 0.5) < 0.04 ? nil : ($0 * 100).rounded() / 100) }
            }
            Line()
            Row(title: "Your voice", detail: model.learnedOn) { Push(title: model.app.microphone.hasNet ? "Learn again" : "Learn it") { model.app.appWindow.showLearning(long: model.settings.isLongName) } }
        }
        Card {
            Row(title: "Listens for", detail: "How long you can wait before you talk, or stop to think") {
                Picker(options: seconds.map { ($0.formatted(), shown($0 == 0 ? "Only after its name" : "\($0.formatted()) seconds")) }, value: model.settings.listenSeconds.formatted()) { model.set("listen_seconds", Double($0)) }
            }
        }
    }
}

private struct SoundPage: View {
    @ObservedObject var model: Model
    var body: some View {
        Card {
            Row(title: "Sound when it listens") {
                HStack(spacing: 12) {
                    if model.settings.sound > 0 {
                        Slide(value: model.settings.sound, width: 110) { model.set("sound", max(0.1, ($0 * 20).rounded() / 20)) }
                        Push(title: "Play") { Chime.play() }
                    }
                    Flip(isOn: model.settings.sound > 0) { model.set("sound", model.settings.sound > 0 ? 0 : nil) }
                }
            }
        }
        Card {
            Row(title: "Language", detail: model.app.languageNote ?? "The one language you and Claude speak") {
                Picker(options: Words.all.map { ($0.code, $0.name) }, value: model.settings.language) { model.set("language", $0, restart: true) }
            }
        }
    }
}

private struct PopupPage: View {
    @ObservedObject var model: Model
    var body: some View {
        Card {
            HStack(spacing: 26) { place("Bottom", false); place("Top", true) }.padding(.vertical, 16).frame(maxWidth: .infinity)
            Line()
            Row(title: "Screen") {
                Picker(options: [("", shown("Where the mouse is"))] + NSScreen.screens.map { ($0.localizedName, $0.localizedName) }, value: model.settings.popupScreen ?? "") { model.set("popup_screen", $0.isEmpty ? nil : $0) }
            }
        }
        Card {
            Row(title: "Live words", detail: "Shows what Claude says, as it talks") { Flip(isOn: model.settings.hasLiveWords) { model.set("live_words", !model.settings.hasLiveWords) } }
        }
    }

    private func place(_ title: Phrase, _ isTop: Bool) -> some View {
        let isOn = model.settings.isPopupAtTop == isTop
        return Button { model.set("popup_at_top", isTop) } label: {
            VStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.24, blue: 0.42), Color(red: 0.72, green: 0.48, blue: 0.48)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 132, height: 82)
                    .overlay(alignment: isTop ? .top : .bottom) { Capsule().fill(.black.opacity(0.85)).frame(width: 46, height: 11).padding(8) }
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isOn ? orange : .white.opacity(0.2), lineWidth: isOn ? 2.5 : 1))
                Text(title.text).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(isOn ? 1 : 0.6))
            }
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ClaudePage: View {
    @ObservedObject var model: Model
    var body: some View {
        Card {
            Row(title: "Ask for my permission", detail: Asking.all.first { $0.value == model.settings.permissions }?.detail ?? "") {
                Choice(options: Asking.all.map { ($0.value, $0.title.text) }, value: model.settings.permissions) { model.ask($0) }
            }
            Line()
            if !model.settings.apps.isEmpty {
                Row(title: "Your usual apps", detail: "\(model.settings.apps.joined(separator: ", ")). Asked for together, so one yes lasts for the day") { Push(title: "Forget") { model.set("apps", nil, restart: true) } }
                Line()
            }
            Row(title: "Do simple things at once", detail: model.settings.permissions == "manual" ? "Off, because you want to be asked every time" : "New, try it: pause, play, the next song, the volume, opening an app") {
                Flip(isOn: model.settings.actsItself) { if model.settings.permissions != "manual" { model.set("acts_itself", !model.settings.actsItself) } }
            }
            Line()
            Row(title: "Work while the Mac is locked", detail: "Anyone near your Mac could give it work") { Flip(isOn: model.settings.whileLocked) { model.work(whileLocked: !model.settings.whileLocked) } }
            if model.settings.whileLocked { Line(); LockedRow(model: model, title: "The same switch in Claude Code") }
        }
        Card {
            Row(title: "Which Claude") { Picker(options: Model.models, value: model.model) { if $0 != model.model { model.set("model", $0, restart: true) } } }
            Line()
            Row(title: "How long it thinks", detail: "Longer is smarter, and slower") {
                Choice(options: [("low", shown("Short")), ("medium", shown("Medium")), ("high", shown("Long"))], value: model.settings.effort) { if $0 != model.settings.effort { model.set("effort", $0, restart: true) } }
            }
            Line()
            Row(title: "Works in", detail: Phrase(said: model.settings.folder.replacingOccurrences(of: NSHomeDirectory(), with: "~"))) { Push(title: "Change") { model.chooseFolder() } }
            Line()
            Row(title: "Keep other pings quiet", detail: Notifiers.note) { Flip(isOn: model.settings.quietsOthers) { model.set("quiet_others", !model.settings.quietsOthers, restart: true) } }
            Line()
            Row(title: "Show in the Claude app", detail: "Whoever is signed in there with your account can follow and steer it") { Flip(isOn: model.settings.showsSession) { model.set("show_in_app", !model.settings.showsSession, restart: true) } }
        }
        Card { Row(title: "Start fresh", detail: "Begins a new talk. Claude forgets the earlier ones") { Push(title: "Start fresh") { model.startFresh() } } }
        Text(shown("A change here starts Claude again, once the work that is running is done.")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
    }
}

private struct HelpPage: View {
    @ObservedObject var model: Model
    var body: some View {
        if let report = model.report {
            Card { ScrollView { Text(report).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.85)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12) }.frame(height: 340) }
            HStack {
                Push(title: "Copy", kind: .main) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(report, forType: .string) }
                Push(title: "Close") { model.report = nil }
            }
        } else {
            Card {
                Row(title: "Report a bug", detail: "Opens a page on GitHub that is already filled in. You describe it and send it there") { Push(title: "Report", kind: .main) { model.reportBug() } }
                Line()
                Row(title: "Something went wrong?", detail: "Collects what is needed to find it, without what you said. You see all of it first") { Push(title: "Show me") { model.makeReport() } }
                Line()
                Row(title: "Check everything again", detail: "Runs the setup once more") { Push(title: "Check") { model.app.appWindow.showSetup(at: 1) } }
                Line()
                Row(title: "Claude\u{2019}s own screen", detail: "The hidden window it works in") { Push(title: "Open") { model.app.window.show() } }
            }
            Card {
                Row(title: "Version \(Updates.version)", detail: model.updateText) {
                    HStack {
                        if model.hasNewer { Push(title: Installer.canUpdate ? "Update" : "Open the page", kind: .main) { model.app.startUpdate() } }
                        if !model.isUpdating { Push(title: "Look for updates") { model.lookForUpdates() } }
                    }
                }
            }
            Card { Row(title: "Remove everything", detail: "The app, its settings and your voice go to the Trash") { Push(title: "Remove", kind: .danger) { model.removeEverything() } } }
        }
    }
}
