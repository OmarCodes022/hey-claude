import Foundation

/// Looks on GitHub once a day if there is a newer version, only if you want that. It sends nothing about you, and installs nothing by itself.
/// The first look of a day fetches `newest.json`, a small file in each release. GitHub counts how often a file is fetched, and that number tells us how
/// many apps are in use, and nothing else. Every other look asks GitHub's API, which counts nothing for us.
@MainActor
final class Updates {
    static let shared = Updates()
    enum Answer: Equatable { case newest, newer(String), unknown }
    static let page = URL(string: "https://github.com/OmarCodes022/hey-claude/releases/latest")!
    private static let source = URL(string: "https://api.github.com/repos/OmarCodes022/hey-claude/releases/latest")!
    /// Another one in tests.
    nonisolated(unsafe) static var file = URL(string: "https://github.com/OmarCodes022/hey-claude/releases/latest/download/newest.json")!
    /// For all that goes to GitHub. It keeps no cookies, because GitHub gives one that knows a Mac again for a year. And no copies, or the count would
    /// miss it. macOS would add the app, its version, the one of the Mac and your language to each request, so all of them say the same instead.
    nonisolated static let plain: URLSession = {
        let ways = URLSessionConfiguration.ephemeral
        ways.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0", "Accept-Language": "en"]
        (ways.httpCookieStorage, ways.urlCache, ways.requestCachePolicy) = (nil, nil, .reloadIgnoringLocalCacheData)
        return URLSession(configuration: ways)
    }()
    nonisolated static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    private var timer: Timer?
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
        guard let (data, response) = try? await Self.plain.data(for: request) else { return .unknown }
        return Self.read(data, (response as? HTTPURLResponse)?.statusCode ?? 0, mine: Self.version)
    }

    nonisolated static func read(_ data: Data, _ status: Int, mine: String) -> Answer {
        guard status == 200, let tag = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["tag_name"] as? String else { return .unknown }
        return compare(tag, mine)
    }

    /// The small file: {"version": "1.8"}. nil for anything else, and then the API is asked.
    nonisolated static func readFile(_ data: Data, _ status: Int, mine: String) -> Answer? {
        guard status == 200, let text = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["version"] as? String,
              text.wholeMatch(of: #/[0-9]+(\.[0-9]+)*/#) != nil else { return nil }
        return compare(text, mine)
    }

    private nonisolated static func compare(_ tag: String, _ mine: String) -> Answer {
        let newest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v "))
        return newest.compare(mine, options: .numeric) == .orderedDescending ? .newer(newest) : .newest
    }

    /// The day where this Mac is, like "2026-05-04".
    nonisolated static func day(_ date: Date, in zone: TimeZone = .current) -> String { date.formatted(Date.ISO8601FormatStyle(timeZone: zone).year().month().day()) }

    /// Once per day, however often the app is started. A clock set back does not make a day new again, and neither does a flight to the west. But a date
    /// far ahead comes from a clock that was wrong, and must not stop it for years.
    nonisolated static func isNewDay(_ last: String?, _ now: Date = .now, in zone: TimeZone = .current) -> Bool {
        guard let last else { return true }
        return day(now, in: zone) > last || last > day(now + 2 * 86_400, in: zone)
    }

    /// GitHub was never reached, like at a start before the Wi-Fi is there. Only then the file was surely not counted, so only then it may be fetched
    /// again on the same day. After the first answer GitHub sends us on to another address, and what fails there may have been counted.
    nonisolated static func isUnreached(_ error: Error) -> Bool {
        guard let error = error as? URLError, error.failingURL?.host() == file.host() else { return false }
        return [.notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost].contains(error.code)
    }

    /// The first look of the day. nil: ask the API.
    private func fetchFile(_ settings: Settings) async -> Answer? {
        let before = settings.fileFetchedOn
        guard ask == nil, !settings.isBroken, Self.isNewDay(before) else { return nil }  // saving would replace a file with a mistake in it
        settings.fileFetchedOn = Self.day(.now)  // before it, so that two looks at once are one
        guard settings.isSaved else { return nil }  // the next start would not know of it
        do {
            let (data, response) = try await Self.plain.data(for: URLRequest(url: Self.file, timeoutInterval: 10))
            return Self.readFile(data, (response as? HTTPURLResponse)?.statusCode ?? 0, mine: Self.version)
        } catch {
            if Self.isUnreached(error) { settings.fileFetchedOn = before }
            return nil
        }
    }

    /// It looks every hour whether a new day has begun, because a timer stands still while the Mac sleeps: one of 24 hours would take days on a laptop.
    /// Who tells you, and when, is in Controller+Offer.
    func checkDaily(_ settings: Settings) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3_600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if !settings.isBroken, Self.isNewDay(settings.fileFetchedOn) { self?.check(settings) } }
        }
        check(settings)
    }

    private func check(_ settings: Settings) {
        guard settings.tellsUpdates else { return }
        Task { if let read = await fetchFile(settings) { known = read } else { _ = await look() } }
    }
}
