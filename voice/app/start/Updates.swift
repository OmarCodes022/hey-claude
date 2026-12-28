import Foundation

/// Asks GitHub once a day if there is a newer version, only if you want that. It sends nothing about you, and installs nothing by itself.
@MainActor
final class Updates {
    static let shared = Updates()
    enum Answer: Equatable { case newest, newer(String), unknown }
    static let page = URL(string: "https://github.com/OmarCodes022/hey-claude/releases/latest")!
    private static let source = URL(string: "https://api.github.com/repos/OmarCodes022/hey-claude/releases/latest")!
    nonisolated static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    private var timer: Timer?
    private var told = ""
    /// Another one in tests.
    var ask: (() async -> Answer)?
    private(set) var known = Answer.unknown

    func look(for seconds: Double = 10) async -> Answer {
        if let ask { known = await ask() } else { known = await fetch(seconds) }
        return known
    }

    private func fetch(_ seconds: Double) async -> Answer {
        var request = URLRequest(url: Self.source, timeoutInterval: seconds)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return .unknown }
        return Self.read(data, (response as? HTTPURLResponse)?.statusCode ?? 0, mine: Self.version)
    }

    nonisolated static func read(_ data: Data, _ status: Int, mine: String) -> Answer {
        guard status == 200, let tag = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["tag_name"] as? String else { return .unknown }
        let newest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v "))
        return newest.compare(mine, options: .numeric) == .orderedDescending ? .newer(newest) : .newest
    }

    func checkDaily(_ settings: Settings, tell: @escaping (String) -> Void) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 86_400, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check(settings, tell) } }
        check(settings, tell)
    }

    private func check(_ settings: Settings, _ tell: @escaping (String) -> Void) {
        guard settings.tellsUpdates else { return }
        Task {
            guard case .newer(let version) = await look(), version != told else { return }
            told = version
            tell("Version \(version) is there")
        }
    }
}
