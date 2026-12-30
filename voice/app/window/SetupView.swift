import AppKit
import SwiftUI

/// The first minutes: what it is, what it needs, what to allow, and one real request.
struct SetupView: View {
    @ObservedObject var model: Model
    static let steps = 7

    var body: some View {
        VStack(spacing: 0) {
            switch model.step {
            case 0: Welcome(model: model)
            case 1: Needs(model: model)
            case 2: AccessView(model: model)
            case 3: Allow(model: model)
            case 4: LearnView(model: model)
            case 5: Try(model: model)
            default: Done(model: model)
            }
        }
        .padding(.top, model.step == 0 ? 0 : 40).ignoresSafeArea()  // the first page has a picture up to the edge
    }
}

/// The frame of a step: a title, its middle, and the way on.
struct SetupStep<Middle: View>: View {
    @ObservedObject var model: Model
    let title: Phrase, text: Phrase
    var next: Phrase = "Continue"
    var isReady = true
    var go: (() -> Void)?
    var isAlone = false  // not one of many
    var isQuiet = false  // the way on is not what is recommended here
    @ViewBuilder let middle: Middle

    var body: some View {
        VStack(spacing: 0) {
            Text(title.text).font(.system(size: 23, weight: .bold)).foregroundStyle(.white)
            Text(text.text).font(.system(size: 13.5)).foregroundStyle(.white.opacity(0.62)).multilineTextAlignment(.center).frame(width: 480).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
            Spacer(minLength: 8)
            middle
            Spacer(minLength: 8)
            ZStack {  // the dots stay in the middle, whatever the button says
                HStack {
                    Push(title: "Back") { model.step -= 1 }.opacity(model.step == 0 || isAlone ? 0 : 1).disabled(model.step == 0 || isAlone)
                    Spacer()
                    Push(title: next, kind: isQuiet ? .plain : .main, isOn: isReady) { if let go { go() } else { model.step += 1 } }
                }
                HStack(spacing: 6) { ForEach(0..<SetupView.steps, id: \.self) { Circle().fill($0 == model.step ? orange : .white.opacity(0.18)).frame(width: 7, height: 7) } }.opacity(isAlone ? 0 : 1).accessibilityHidden(true)
            }
            .padding(18)
        }
    }
}

struct CheckRow: View {
    let title: Phrase, detail: Phrase, state: Checks.State
    var button: Phrase = ""
    var action: () -> Void = {}
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: state == .fine ? "checkmark.circle.fill" : state == .missing ? "exclamationmark.circle.fill" : "circle.dashed").font(.system(size: 19))
                .foregroundStyle(state == .fine ? Look.good : state == .missing ? orange : .white.opacity(0.35))
                .accessibilityLabel(shown(state == .fine ? "Ready" : state == .missing ? "Missing" : "Not done yet"))
            VStack(alignment: .leading, spacing: 2) {
                Text(title.text).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white.opacity(0.95))
                if !detail.isEmpty { Text(detail.text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.52)).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            if !button.isEmpty { Push(title: button, kind: .main, action: action) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10).accessibilityElement(children: .contain)
        .accessibilityValue(shown(state == .fine ? "ready" : state == .missing ? "missing" : "not checked yet"))
    }
}

private struct Needs: View {
    @ObservedObject var model: Model
    var body: some View {
        let checks = model.checks
        SetupStep(model: model, title: "Checking your Mac", text: "It needs Claude Code, signed in with a Claude plan.", isReady: checks.isFine || !model.isFirst) {
            VStack(spacing: 14) {
                Card {
                    CheckRow(title: "Your Mac", detail: checks.mac.detail, state: checks.mac.state)
                    Line()
                    CheckRow(title: "Claude Code", detail: checks.claude.detail, state: checks.claude.state, button: checks.claude.state == .missing ? "Get it" : "") { NSWorkspace.shared.open(URL(string: "https://code.claude.com")!) }
                    Line()
                    CheckRow(title: "Signed in", detail: checks.login.detail, state: checks.login.state, button: checks.login.state == .missing ? "Sign in" : "") { model.signIn() }
                    Line()
                    CheckRow(title: "Voice call", detail: checks.call.detail, state: checks.call.state)
                }
                .frame(width: 510)
                Card {
                    Row(title: "Language", detail: model.app.languageNote ?? "The one you and Claude speak") {
                        Picker(options: Words.all.map { ($0.code, $0.name) }, value: model.settings.language) { model.set("language", $0, restart: true) }
                    }
                }
                .frame(width: 510)
                Push(title: model.isChecking ? "Checking" : "Check again", isOn: !model.isChecking) { model.check() }
            }
        }
        .task { model.guessLanguage(); model.check() }
    }
}

/// What needs a click of theirs. The extension is only here when it is missing. The folder comes by itself, so it is only here when Claude has a
/// question about it.
private struct Allow: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared
    @State private var asksForExtension = false  // once here, a row stays, so that it can turn green

    var body: some View {
        let session = model.app.session, hasExtension = !state.now.needsExtension, isStuck = model.saidNo || session.hasGivenUp || session.state.needsClick && !model.answersItself || model.app.hasBegun && session.isSlow
        SetupStep(model: model, title: "A few things to allow", text: "It needs these to hear you and to work.", isReady: !model.isFirst || model.isTrusted && !model.lacksAllow, go: { model.leaveAllow() }) {
            VStack(spacing: 16) {
                Card {
                    PermitRow(.microphone)
                    Line()
                    PermitRow(.sound)
                    if asksForExtension, state.now.hasBrowser {
                        Line()
                        ExtensionRow()
                    }
                    if model.asksForFolder {
                        Line()
                        CheckRow(title: "The folder \((model.settings.folder as NSString).lastPathComponent)", detail: model.isTrusted ? "Claude works there" : model.saidNo ? "You chose no. Press Trust to be asked again" : session.hasGivenUp ? "Claude Code keeps stopping there"
                                     : ScreenQuestion(session.lines)?.folder != nil ? "Claude asks about it in its window. Press the down arrow and then Return for yes"
                                     : session.state.needsClick ? "Claude asks something in its window first. Answer it there with the arrow keys and Return" : "Claude does not get ready. Its window shows why",
                                 state: model.isTrusted ? .fine : .waiting, button: model.saidNo ? "Trust" : session.hasGivenUp ? "Try again" : model.isTrusted ? "" : "Show") { model.saidNo || session.hasGivenUp ? model.trustFolder() : model.app.window.show() }
                    }
                }
                Card { SmallRow() }
            }
            .frame(width: 510)
        }
        .task {
            await MacAccess.look()
            state.refresh()
            if model.isFirst, state.now.missing > 0 { return model.step = 2 }  // from a setup that began before it was needed, or turned off meanwhile
            await state.watch()
        }
        .onChange(of: state.now, initial: true) { model.trustByItself() }
        .onChange(of: hasExtension, initial: true) { if !hasExtension { asksForExtension = true } }
        .task(id: isStuck) {
            try? await Task.sleep(for: .seconds(1.5))  // until the app has answered what it can
            if isStuck, !Task.isCancelled { model.asksForFolder = true }
        }
    }
}

private struct Try: View {
    @ObservedObject var model: Model
    var body: some View {
        let hasName = model.app.microphone.hasNet && !model.settings.isPushToTalk, key = model.label(.talk).map { Phrase(said: $0) } ?? "the burst in the menu bar"
        SetupStep(model: model, title: "Now for real", text: model.settings.isPushToTalk ? "Hold \(key), wait for the sound, then ask: \u{201C}What can you do?\u{201D}" : hasName ? "Say \u{201C}\(model.settings.call)\u{201D}, wait for the sound, then ask: \u{201C}What can you do?\u{201D}" : "Press \(key), wait for the sound, then ask: \u{201C}What can you do?\u{201D}",
             next: model.tried == 3 ? "Continue" : "Skip") {
            VStack(spacing: 18) {
                Card {
                    CheckRow(title: hasName ? "It heard its name" : "It got ready", detail: "", state: model.tried > 0 ? .fine : .waiting)
                    Line()
                    CheckRow(title: "It heard your question", detail: model.tried > 1 ? "\u{201C}\(model.app.popup.yours)\u{201D}" : "", state: model.tried > 1 ? .fine : .waiting)
                    Line()
                    CheckRow(title: "It answered", detail: "", state: model.tried > 2 ? .fine : .waiting)
                }
                .frame(width: 360)
                Text(model.app.shownNote ?? model.tryHint.text).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center).frame(width: 460)
            }
        }
        .task { model.beginTrying() }
    }
}

/// The app may work while the Mac is locked, but Claude Code wants to hear that from you as well.
struct LockedRow: View {
    @ObservedObject var model: Model
    var title: Phrase = "Work while the Mac is locked"
    var body: some View {
        Row(title: title, detail: model.settings.isLockedAllowed ? "It is on" : "Claude Code wants you to turn that on yourself. One switch, only once") {
            if model.settings.isLockedAllowed { Image(systemName: "checkmark.circle.fill").font(.system(size: 19)).foregroundStyle(Look.good).accessibilityLabel(shown("On")) }
            else { Push(title: "Open the switch") { model.openLockedSwitch() } }
        }
    }
}

private struct Done: View {
    @ObservedObject var model: Model
    var body: some View {
        let quiet = Phrase(said: "Dismiss", french: "Silence"), stop = Phrase(said: "Stop", french: "Arr\u{EA}tez")  // to be said, and not the names of buttons
        SetupStep(model: model, title: "It is ready", text: "It lives in the menu bar. Click the burst to talk, right-click it for the settings.", next: "Finish", go: { model.finishSetup() }) {
            Card {
                if model.settings.whileLocked { LockedRow(model: model); Line() }
                Row(title: "To interrupt it", detail: "A cough or a friend does not stop it") { Text(model.settings.howToCall.text).modifier(Hint()) }
                Line()
                Row(title: "Quiet, but keep working") { Text(quiet.text).modifier(Hint()) }
                Line()
                Row(title: "End everything") { Text(stop.text).modifier(Hint()) }
            }
            .frame(width: 450)
        }
        .onAppear { model.startAtLogin() }
    }

    private struct Hint: ViewModifier {
        func body(content: Content) -> some View { content.font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.8)) }
    }
}
