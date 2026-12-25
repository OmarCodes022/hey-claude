import SwiftUI

/// The only two things the setup asks. Everything else starts with what is best for most, and can be changed in the settings.
struct ChoicesView: View {
    @ObservedObject var model: Model
    var body: some View {
        SetupStep(model: model, title: "Two choices", text: "You can change both later, and everything else too, in the settings.") {
            VStack(spacing: 14) {
                Card {
                    Row(title: "Language", detail: model.app.languageNote ?? "The one you and Claude speak") {
                        Picker(options: Words.all.map { ($0.code, $0.name) }, value: model.settings.language) { model.set("language", $0) }
                    }
                }
                Card {
                    Row(title: "When should Claude ask for your permission?") { EmptyView() }
                    Line()
                    ForEach(Asking.all, id: \.value) { choice in
                        if choice.value != Asking.all[0].value { Line() }
                        option(choice)
                    }
                }
                Text("It also works while your Mac is locked, for anyone near it. You can turn that off in the settings.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.42))
            }
            .frame(width: 510)
        }
        .task { model.guessLanguage() }
    }

    private func option(_ choice: Asking) -> some View {
        let isOn = model.settings.permissions == choice.value
        return Button { model.ask(choice.value) } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "largecircle.fill.circle" : "circle").font(.system(size: 17)).foregroundStyle(isOn ? orange : .white.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.long).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white.opacity(0.95))
                    Text(choice.detail).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.52))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// How much Claude asks before it does something, in the words of the user.
struct Asking {
    let value: String, title: String, long: String, detail: String
    static let all = [
        Asking(value: "bypassPermissions", title: "Never", long: "Never", detail: "Claude does everything without asking, even deleting"),
        Asking(value: "auto", title: "If risky", long: "Only for risky things", detail: "Claude asks before it deletes, pays or publishes, for example"),
        Asking(value: "manual", title: "Always", long: "Always", detail: "Claude asks before every change"),
    ]
}
