import SwiftUI

/// What it cannot work without, and needs a click of the user. The setup asks for all of it. After an update, only what is new is asked for.
enum Need: String, CaseIterable {
    case apps, files, screen, microphone, sound, browser, voice

    /// Its page in the setup.
    var step: Int { switch self { case .apps, .files, .screen: 2; case .microphone, .sound, .browser: 3; case .voice: 4 } }
}

/// The extension for the browser they use.
struct ExtensionRow: View {
    @ObservedObject private var state = AccessState.shared
    @State private var hasOpenedStore = false
    var body: some View {
        let isThere = !state.now.needsExtension
        CheckRow(title: "Your browser", detail: isThere ? "Claude can use websites where you are signed in" : hasOpenedStore ? "It turns green once the extension is there. If a company manages this Mac, it may have to allow that first" : "Add Anthropic\u{2019}s Claude extension, so that Claude can use websites where you are signed in",
                 state: isThere ? .fine : .waiting, button: isThere ? "" : "Get it") { hasOpenedStore = true; Reach.getExtension() }
    }
}

/// After an update that needs something new: only that.
struct NewsView: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared
    let needs: [Need], version: String
    let close: () -> Void

    var body: some View {
        let isSwitch = needs.contains { $0.step == 2 }
        SetupStep(model: model, title: "Version \(version) is here", text: "It works best with \(needs.count == 1 ? "one more thing" : "a few more things"). Everything else is as you left it.\(isSwitch ? " \(MacAccess.confirm)" : "")", next: "Done", go: close, isAlone: true) {
            Card { ForEach(needs, id: \.self) { need in if need != needs[0] { Line() }; row(need) } }.frame(width: 510)
        }
        .task { await state.watch() }
    }

    @ViewBuilder private func row(_ need: Need) -> some View {
        switch need {
        case .apps: AccessRow(.click)
        case .files: AccessRow(.files)
        case .screen: AccessRow(.screen)
        case .microphone: PermitRow(.microphone)
        case .sound: PermitRow(.sound)
        case .browser: ExtensionRow()
        case .voice: CheckRow(title: "Your voice", detail: "Say \u{201C}Claude\u{201D} ten times, so that it knows you", state: model.canBeCalled ? .fine : .waiting, button: model.canBeCalled ? "" : "Learn") { model.app.appWindow.showLearning() }
        }
    }
}
