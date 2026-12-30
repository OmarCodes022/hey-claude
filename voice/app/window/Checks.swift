import AVFoundation
import Foundation

/// What the setup looks at. Each has an answer, and says what to do when it is missing.
struct Checks: Equatable {
    enum State { case waiting, fine, missing }
    struct Item: Equatable { var state = State.waiting, detail: Phrase = "" }
    var mac = Item(), claude = Item(), login = Item(), call = Item()
    var isFine: Bool { [mac, claude, login, call].allSatisfy { $0.state == .fine } }

    static func run() async -> Checks {
        var all = Checks()
        let system = ProcessInfo.processInfo.operatingSystemVersion
        all.mac = Item(state: .fine, detail: "macOS \(system.majorVersion).\(system.minorVersion), Apple chip")
        guard let path = await shell(Terminal.inPlaces("command -v claude")).split(separator: "\n").last(where: { $0.hasPrefix("/") }).map(String.init) else {
            all.claude = Item(state: .missing, detail: "Not found. Install it, and open it once")
            (all.login.detail, all.call.detail) = ("Checked when Claude Code is there", "Checked when you are signed in")
            return all
        }
        all.claude = Item(state: .fine, detail: "Version \(await claudeVersion().map { Phrase(said: $0) } ?? "unknown")")
        all.login = login(await shell(Terminal.inPlaces("claude auth status")))
        guard all.login.state == .fine else { all.call.detail = "Checked when you are signed in"; return all }
        let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        all.call = await Task.detached { knowsCall(file) }.value ? Item(state: .fine, detail: "This version of Claude Code has it")
            : Item(state: .missing, detail: "This version of Claude Code does not have it yet. Type claude update in Terminal, or brew upgrade claude-code if it came with Homebrew. Then check again")
        return all
    }

    /// Opens Anthropic's own sign-in in the browser, and waits for it. Another one in tests.
    nonisolated(unsafe) static var signIn: () async -> Bool = {
        login(await shell(Terminal.inPlaces("claude auth login && claude auth status"), seconds: 300)).state == .fine  // a page that was closed is no sign-in
    }

    /// From what "claude auth status" says.
    static func login(_ answer: String) -> Item {
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}"), start < end,
              let status = try? JSONSerialization.jsonObject(with: Data(answer[start...end].utf8)) as? [String: Any], status["loggedIn"] as? Bool == true
        else { return Item(state: .missing, detail: "Not yet. This opens Anthropic\u{2019}s own sign-in") }
        guard status["authMethod"] as? String == "claude.ai" else { return Item(state: .missing, detail: "With an API key. The voice call needs a Claude plan") }
        return Item(state: .fine, detail: (status["subscriptionType"] as? String).map { "With the \($0) plan" } ?? "With your Claude account")
    }

    static func claudeVersion() async -> String? {
        let answer = await shell(Terminal.inPlaces("claude --version"))
        return answer.range(of: #"\d+\.\d+\.\d+"#, options: .regularExpression).map { String(answer[$0]) }
    }

    private static func knowsCall(_ file: URL) -> Bool {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return false }
        return data.count < 1_000_000 || data.range(of: Data("Started a call with Claude".utf8)) != nil  // a small one only starts the real one
    }

    /// In the user's own shell, because that is where the app looks for Claude Code too.
    static func shell(_ command: String, seconds: Double = 20) async -> String {
        await Task.detached {
            // Into a file and not a pipe: something that a shell starts in the background would keep that open forever.
            let process = Process(), file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
            defer { try? FileManager.default.removeItem(at: file) }
            guard let output = try? FileHandle(forWritingTo: file) else { return "" }
            process.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh")
            process.arguments = ["-lic", command]
            (process.standardOutput, process.standardError, process.standardInput) = (output, FileHandle.nullDevice, FileHandle.nullDevice)
            guard (try? process.run()) != nil else { return "" }
            let limit = DispatchWorkItem { [id = process.processIdentifier] in kill(id, SIGKILL) }  // a shell for typing ignores anything softer
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: limit)
            process.waitUntilExit()
            limit.cancel()
            return (try? String(decoding: Data(contentsOf: file), as: UTF8.self)) ?? ""
        }.value
    }
}
