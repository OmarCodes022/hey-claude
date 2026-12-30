import SwiftUI

/// The two without which it hears nothing, or the wrong things.
struct PermitRow: View {
    @ObservedObject private var state = AccessState.shared
    private let permit: Permit
    init(_ permit: Permit) { self.permit = permit }

    var body: some View {
        let now = state.now.permits[permit] ?? .notAsked, isSound = permit == .sound
        CheckRow(title: isSound ? "Sound of other apps" : "Microphone",
                 detail: now == .off ? "It was refused. Turn on Hey Claude there\(isSound ? ", at the end of the page" : "")" : isSound ? "So that a video cannot call it, and it does not hear itself" : "To hear its name, and you",
                 state: now == .on ? .fine : now == .off ? .missing : .waiting, button: now == .on ? "" : now == .off ? "Open" : "Allow") { Task { await permit.ask() } }
    }
}

/// What macOS asks for by itself. None of it has to be allowed.
struct SmallRow: View {
    @ObservedObject private var state = AccessState.shared

    var body: some View {
        let all = state.now.permits, isOpen = Permit.small.contains { all[$0] == .notAsked }, refused = Permit.small.filter { all[$0] == .off }
        CheckRow(title: "Contacts, calendar, photos and more",
                 detail: isOpen ? "Optional. Short questions of macOS, now instead of in the middle of the work" : refused.isEmpty ? "All allowed" : "Optional. Not allowed: \(refused.map { Phrase(key: $0.rawValue) }.joined(by: ", ")). Turn it on there if you want it",
                 state: isOpen || !refused.isEmpty ? .waiting : .fine, button: isOpen ? "Ask me" : refused.isEmpty ? "" : "Open") {
            Task { if isOpen { await Permit.askTheSmall() } else { await refused[0].ask() } }
        }
    }
}
