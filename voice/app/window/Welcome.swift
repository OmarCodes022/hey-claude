import SwiftUI

/// The first page: what it is, shown as it happens.
struct Welcome: View {
    @ObservedObject var model: Model
    var film = Film()

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x1C1716)
            film
            HStack(alignment: .top, spacing: 26) {
                Text(shown("Just talk.")).font(.system(size: 54, weight: .bold)).tracking(-1.9).fixedSize().frame(width: 270, alignment: .leading).accessibilityAddTraits(.isHeader)
                Text(shown("Your computer, hands-free.\nAsk out loud. Claude does it.")).font(.system(size: 21, weight: .semibold)).tracking(-0.3).lineSpacing(3).padding(.top, 5)
            }
            .foregroundStyle(.white).padding(.leading, 34).padding(.top, 382)
            HStack {
                HStack(spacing: 6) { Image(systemName: "lock.fill").font(.system(size: 11)); Text(shown("Listening for its name stays on your Mac")) }
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.61))
                Spacer()
                Go { model.step += 1 }
            }
            .padding(.horizontal, 34).padding(.bottom, 18).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private struct Go: View {
        let action: () -> Void
        @State private var isHovered = false
        var body: some View {
            Button(action: action) {
                Text(shown("Get started")).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0x241009))
                    .padding(.horizontal, 18).padding(.vertical, 9).background(Capsule().fill(Color(hex: isHovered ? 0xF29A78 : 0xE88A66))).contentShape(Capsule())
            }
            .buttonStyle(.plain).keyboardShortcut(.defaultAction).onHover { isHovered = $0 }
        }
    }
}
