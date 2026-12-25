import AppKit
import AVFoundation
import SwiftUI

/// The first minutes: what it is, what it needs, what to allow, and one real request.
struct SetupView: View {
    @ObservedObject var model: Model
    static let steps = 8

    var body: some View {
        VStack(spacing: 0) {
            switch model.step {
            case 0: Welcome(model: model)
            case 1: Needs(model: model)
            case 2: ChoicesView(model: model)
            case 3: Allow(model: model)
            case 4: MacAccessView(model: model)
            case 5: LearnView(model: model)
            case 6: Try(model: model)
            default: Done(model: model)
            }
        }
        .padding(.top, 40).ignoresSafeArea()
    }
}

/// The frame of a step: a title, its middle, and the way on.
struct SetupStep<Middle: View>: View {
    @ObservedObject var model: Model
    let title: String, text: String
    var next = "Continue"
    var isReady = true
    var go: (() -> Void)?
    var isAlone = false  // not one of many
    @ViewBuilder let middle: Middle

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 23, weight: .bold)).foregroundStyle(.white)
            Text(text).font(.system(size: 13.5)).foregroundStyle(.white.opacity(0.62)).multilineTextAlignment(.center).frame(width: 480).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
            Spacer(minLength: 8)
            middle
            Spacer(minLength: 8)
            HStack {
                Push(title: "Back") { model.step -= 1 }.opacity(model.step == 0 || isAlone ? 0 : 1).disabled(model.step == 0 || isAlone)
                Spacer()
                HStack(spacing: 6) { ForEach(0..<SetupView.steps, id: \.self) { Circle().fill($0 == model.step ? orange : .white.opacity(0.18)).frame(width: 7, height: 7) } }.opacity(isAlone ? 0 : 1).accessibilityHidden(true)
                Spacer()
                Push(title: next, kind: .main, isOn: isReady) { if let go { go() } else { model.step += 1 } }
            }
            .padding(18)
        }
    }
}

struct CheckRow: View {
    let title: String, detail: String, state: Checks.State
    var button = ""
    var action: () -> Void = {}
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: state == .fine ? "checkmark.circle.fill" : state == .missing ? "exclamationmark.circle.fill" : "circle.dashed").font(.system(size: 19))
                .foregroundStyle(state == .fine ? Look.good : state == .missing ? orange : .white.opacity(0.35))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white.opacity(0.95))
                if !detail.isEmpty { Text(detail).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.52)).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            if !button.isEmpty { Push(title: button, kind: .main, action: action) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10).accessibilityElement(children: .contain)
        .accessibilityValue(state == .fine ? "ready" : state == .missing ? "missing" : "not checked yet")
    }
}

private struct Needs: View {
    @ObservedObject var model: Model
    var body: some View {
        let checks = model.checks
        SetupStep(model: model, title: "Checking your Mac", text: "It needs Claude Code, signed in with a Claude plan.", isReady: checks.isFine) {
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
                Push(title: model.isChecking ? "Checking" : "Check again", isOn: !model.isChecking) { model.check() }
            }
        }
        .task { model.check() }
    }
}

private struct Allow: View {
    @ObservedObject var model: Model
    var body: some View {
        let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        SetupStep(model: model, title: "Three things to allow", text: "You are asked for each one. You can change them later in System Settings.", isReady: microphone == .authorized && model.isTrusted) {
            Card {
                CheckRow(title: "Microphone", detail: microphone == .denied ? "It was refused. Turn it on in System Settings" : "To hear its name, and you", state: microphone == .authorized ? .fine : microphone == .denied ? .missing : .waiting,
                         button: microphone == .authorized ? "" : microphone == .denied ? "Open" : "Allow") { model.allowMicrophone() }
                Line()
                CheckRow(title: "Sound of other apps", detail: model.hasAskedForSound ? "macOS asked you. It does not tell the app what you chose" : "So that a video cannot call it, and to show what Claude says",
                         state: model.hasAskedForSound ? .fine : .waiting, button: model.hasAskedForSound ? "" : "Allow") { model.allowSound() }
                Line()
                CheckRow(title: "A folder for Claude", detail: model.isTrusted ? "Claude works in \(model.settings.folder.replacingOccurrences(of: NSHomeDirectory(), with: "~"))" : model.isStarting ? "Claude\u{2019}s window asks if you trust the folder. Choose yes there" : "Claude Voice, in your home folder. Claude works there",
                         state: model.isTrusted ? .fine : .waiting, button: model.isTrusted ? "" : "Trust") { model.trustFolder() }
                if model.others > 0 {
                    Line()
                    CheckRow(title: "Pings of other tools", detail: Notifiers.note + ". You can change that in the settings", state: .fine)
                }
            }
            .frame(width: 510)
        }
    }
}

private struct Try: View {
    @ObservedObject var model: Model
    var body: some View {
        let hasName = model.app.microphone.hasNet && !model.settings.isPushToTalk, key = model.label(.talk) ?? "the burst in the menu bar"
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
                Text(model.app.note ?? "Watch the pop-up on your screen").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center).frame(width: 460)
            }
        }
        .task { model.beginTrying() }
    }
}

private struct Done: View {
    @ObservedObject var model: Model
    var body: some View {
        SetupStep(model: model, title: "It is ready", text: "It lives in the menu bar. Click the burst to talk, right-click it for the settings.", next: "Finish", go: { model.finishSetup() }) {
            Card {
                Row(title: "Start at login", detail: "So that it is always there") { LoginFlip(model: model) }
                Line()
                Row(title: "To interrupt it", detail: "A cough or a friend does not stop it") { Text(model.settings.howToCall).modifier(Hint()) }
                Line()
                Row(title: "Quiet, but keep working") { Text("Dismiss").modifier(Hint()) }
                Line()
                Row(title: "End everything") { Text("Stop").modifier(Hint()) }
            }
            .frame(width: 450)
        }
        .onAppear { model.startAtLogin() }
    }

    private struct Hint: ViewModifier {
        func body(content: Content) -> some View { content.font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.8)) }
    }
}
