import SwiftUI

/// What macOS allows right now, as values that a page is drawn from. A page that only asks macOS while it is drawn can stay grey: SwiftUI
/// skips what looks the same to it, and it does not know that macOS answers differently now. (Seen 26 December, `state/dev/az/green.swift`.)
@MainActor
final class AccessState: ObservableObject {
    static let shared = AccessState()

    struct Now: Equatable {
        var on: Set<MacAccess> = [], hasAskedTheRest = false, switchesDesktops = false, hasExtension = false
        var missing: Int { MacAccess.allCases.count - on.count }
    }
    @Published private(set) var now = Now()

    private init() { refresh() }

    func refresh() {
        let new = Now(on: Set(MacAccess.allCases.filter(\.isAllowed)), hasAskedTheRest: MacAccess.hasAskedTheRest, switchesDesktops: Reach.switchesDesktops, hasExtension: Reach.hasExtension == true)
        if new != now { now = new }
    }

    /// For as long as a page with it is open.
    func watch() async {
        while !Task.isCancelled {
            refresh()
            await MacAccess.look()
            refresh()
            try? await Task.sleep(for: .seconds(0.7))
        }
    }
}
