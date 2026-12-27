import SwiftUI

/// The one big yes: access to the Mac, and with it Claude works without asking. Whoever does not want that goes on without it, and is asked
/// before risky things. All of it can be changed in the settings.
struct AccessView: View {
    @ObservedObject var model: Model
    @ObservedObject private var state = AccessState.shared

    var body: some View {
        let missing = state.now.missing
        SetupStep(model: model, title: "Let Claude work on your Mac", text: "Turn on Hey Claude in three lists. Only once.",
                  next: missing == 0 || model.hasGiven ? "Continue" : "Not now", go: { model.leaveAccess() }, isQuiet: missing > 0 && !model.hasGiven) {
            VStack(spacing: 11) {
                Promises()
                Card { AccessRows(hasButtons: false) }
                if missing > 0 {
                    Push(title: model.hasGiven ? "Open the next one" : "Give access", kind: .main) { model.giveAccess() }
                    Text(model.hasGiven ? "\(MacAccess.confirm)Not in the list? Press + there, and choose Hey Claude in Applications." : MacAccess.confirm)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                } else { Label("All set. Nothing stops Claude now.", systemImage: "checkmark.circle.fill").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Look.good).padding(.vertical, 6) }
                Text("With access, Claude changes files, runs commands and sends things without asking first. Have a backup. You can change this in the settings.")
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 560)
        }
        .task {
            guard !model.settings.isSetUp, model.settings.hasJustAgreed else { return }
            model.hasGiven = true  // before macOS opened the app again
            try? await Task.sleep(for: .seconds(1))  // so that a switch that is on already counts
            if (1..<MacAccess.allCases.count).contains(state.now.missing) { model.openNextByItself() }
        }
        .onChange(of: missing) { old, new in if new < old, new > 0 { model.openNextByItself() } }
    }
}

/// Why one can trust it, before it asks for anything.
private struct Promises: View {
    private static let code = URL(string: "https://github.com/OmarCodes022/hey-claude")!
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            point("bolt.fill", "No interruptions") { Text("Claude just works, without stopping to ask you for permission.") }
            point("lock.fill", "Your data stays yours") { Text("Nothing is hosted, and we get nothing. Requests go to Claude, through your own Claude Code.") }
            point("chevron.left.forwardslash.chevron.right", "Open source") {
                Text("Read all of the code yourself.")
                Link("See it on GitHub", destination: Self.code).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(orange).padding(.top, 1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func point(_ icon: String, _ title: String, @ViewBuilder _ text: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(orange).frame(height: 18).accessibilityHidden(true)
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.95))
            Group(content: text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.66)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Look.card)).accessibilityElement(children: .contain)
    }
}

/// How much Claude asks before it does something, in the words of the user.
struct Asking {
    let value: String, title: String, long: String, detail: String
    static let all = [
        Asking(value: "bypassPermissions", title: "Never", long: "Never", detail: "Claude does everything without asking, even deleting."),
        Asking(value: "auto", title: "If risky", long: "Only for risky things", detail: "Claude judges what is risky, and asks you then"),
        Asking(value: "manual", title: "Always", long: "Always", detail: "Claude asks before every change"),
    ]
}
