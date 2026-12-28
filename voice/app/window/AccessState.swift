import SwiftUI

/// What macOS allows right now, as values that a page is drawn from. A page that only asks macOS while it is drawn can stay grey: SwiftUI
/// skips what looks the same to it, and it does not know that macOS answers differently now.
@MainActor
final class AccessState: ObservableObject {
    static let shared = AccessState()

    struct Now: Equatable {
        var permits: [Permit: Permit.State] = [:], switchesDesktops = false, hasBrowser = false, hasExtension: Bool?, isInUsual: Bool?
        func isOn(_ one: Permit) -> Bool { permits[one] == .on }
        /// The big ones in System Settings.
        var on: Set<MacAccess> { Set(MacAccess.allCases.filter { isOn($0.permit) }) }
        var missing: Int { MacAccess.allCases.count - on.count }
        /// Everybody who has such a browser needs the extension for it. When macOS does not let the app look, nobody is held up by it.
        var needsExtension: Bool { hasBrowser && isInUsual == false }
    }
    @Published private(set) var now = Now()

    private init() { refresh() }

    func refresh() {
        let new = Now(permits: Dictionary(uniqueKeysWithValues: Permit.allCases.map { ($0, $0.state) }), switchesDesktops: Reach.switchesDesktops, hasBrowser: Reach.browser != nil, hasExtension: Reach.hasExtension, isInUsual: Reach.isInUsual)
        if new != now { now = new }
    }

    /// For as long as a page with it is open.
    func watch() async {
        while !Task.isCancelled {
            refresh()
            await MacAccess.look()
            refresh()
            try? await Task.sleep(for: .seconds(now.missing == 0 && now.isOn(.sound) && !now.needsExtension ? 4 : 0.7))  // all there, so only for the one who turns something off
        }
    }
}
