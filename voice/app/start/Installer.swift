import Foundation
import Security

/// Gets a newer version, looks whether it is a real one, and puts it in the place of this one. The same steps as in docs/install.sh.
enum Installer {
    enum Problem: Error, Equatable { case download, damaged, foreign, place }

    /// The one that all versions of Hey Claude have. Nothing else is ever installed.
    nonisolated(unsafe) static var signature = "identifier \"local.claude-voice\" and certificate leaf = H\"7399637680ed496209a6444b666c14b824d62273\""
    nonisolated(unsafe) static var source = { (version: String) in URL(string: "https://github.com/OmarCodes022/hey-claude/releases/download/v\(version)/Hey-Claude.dmg")! }
    nonisolated(unsafe) static var app = Bundle.main.bundleURL
    /// Another one in tests, because it ends this app.
    @MainActor static var openAgain: (URL) -> Void = { Moving.openAgain($0) }

    /// Not for somebody who has built it: macOS would take the released one for another app, and ask for everything again.
    static var canUpdate: Bool {
        !Moving.isOnlyVisiting(app.path) && [app.deletingLastPathComponent(), app].allSatisfy { FileManager.default.isWritableFile(atPath: $0.path) } && isReal(app)
    }

    /// Downloads it, and gives back the new app. It is next to the old one, hidden, and has been checked.
    static func get(_ version: String, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let watcher = Watcher(progress), folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(Self.prefix)\(getpid())-\(UUID().uuidString)")
        guard let (file, response) = try? await URLSession.shared.download(from: source(version), delegate: watcher) else { throw Problem.download }
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: file) }
        guard response.url?.isFileURL == true || (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.download }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: file, to: folder.appendingPathComponent("new.dmg"))
        } catch { throw Problem.place }
        return try await Task.detached { try take(version, from: folder) }.value
    }

    private static func take(_ version: String, from folder: URL) throws -> URL {
        let disk = folder.appendingPathComponent("disk"), files = FileManager.default
        try? files.createDirectory(at: disk, withIntermediateDirectories: true)
        guard run("attach", "-quiet", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", disk.path, folder.appendingPathComponent("new.dmg").path) else { throw Problem.damaged }
        defer { _ = run("detach", "-quiet", "-force", disk.path) }
        let new = app.deletingLastPathComponent().appendingPathComponent(".Hey Claude \(UUID().uuidString).app")
        do { try files.copyItem(at: disk.appendingPathComponent("Hey Claude.app"), to: new) } catch { try? files.removeItem(at: new); throw Problem.damaged }
        guard isReal(new), self.version(of: new) == version else { try? files.removeItem(at: new); throw Problem.foreign }
        return new
    }

    /// The new one is looked at once more, because it may have waited for hours. The old one only steps aside until the new one is there, and
    /// comes back when that fails. So there is always one.
    static func swap(to new: URL) throws {
        let files = FileManager.default, aside = app.deletingLastPathComponent().appendingPathComponent(".Hey Claude \(UUID().uuidString).old"), old = aside.appendingPathComponent(app.lastPathComponent)
        guard isReal(new) else { try? files.removeItem(at: new); throw Problem.foreign }
        do {
            try files.createDirectory(at: aside, withIntermediateDirectories: true)
            try files.moveItem(at: app, to: old)
        } catch { try? files.removeItem(at: new); try? files.removeItem(at: aside); throw Problem.place }
        do { try files.moveItem(at: new, to: app) } catch {
            try files.moveItem(at: old, to: app)
            try? files.removeItem(at: new)
            try? files.removeItem(at: aside)
            throw Problem.place
        }
        try? throwAway(old)
        try? files.removeItem(at: aside)
    }

    /// Another one in tests, so that nothing gets into the Trash of anybody.
    nonisolated(unsafe) static var throwAway: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    private static let prefix = "hey-claude-update-"
    /// What is left when the app was quit in the middle of it. Not what belongs to one that still runs.
    static func tidy() {
        let files = FileManager.default, folder = app.deletingLastPathComponent(), temporary = files.temporaryDirectory
        for old in (try? files.contentsOfDirectory(atPath: temporary.path)) ?? [] where old.hasPrefix(prefix) {
            if let owner = Int32(old.dropFirst(prefix.count).prefix { $0.isNumber }), kill(owner, 0) == 0 { continue }
            _ = run("detach", "-quiet", "-force", temporary.appendingPathComponent(old).appendingPathComponent("disk").path)
            try? files.removeItem(at: temporary.appendingPathComponent(old))
        }
        guard app.pathExtension == "app" else { return }
        for old in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where old.hasPrefix(".Hey Claude ") && (old.hasSuffix(".app") || old.hasSuffix(".old")) { try? files.removeItem(at: folder.appendingPathComponent(old)) }
    }

    static func isReal(_ app: URL) -> Bool {
        guard (try? FileManager.default.attributesOfItem(atPath: app.path)[.type]) as? FileAttributeType == .typeDirectory else { return false }  // not a link to one
        var code: SecStaticCode?, rule: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code, SecRequirementCreateWithString(signature as CFString, [], &rule) == errSecSuccess else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate), rule) == errSecSuccess
    }

    private static func version(of app: URL) -> String? {
        (NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")))?["CFBundleShortVersionString"] as? String
    }

    private static func run(_ words: String...) -> Bool {
        let hdiutil = Process()
        (hdiutil.executableURL, hdiutil.arguments, hdiutil.standardOutput, hdiutil.standardError) = (URL(fileURLWithPath: "/usr/bin/hdiutil"), words, FileHandle.nullDevice, FileHandle.nullDevice)
        guard (try? hdiutil.run()) != nil else { return false }
        hdiutil.waitUntilExit()
        return hdiutil.terminationStatus == 0
    }

    private final class Watcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let tell: @Sendable (Double) -> Void
        private var watch: NSKeyValueObservation?
        init(_ tell: @escaping @Sendable (Double) -> Void) { self.tell = tell }
        func urlSession(_: URLSession, didCreateTask task: URLSessionTask) { watch = task.progress.observe(\.fractionCompleted) { [tell] progress, _ in tell(progress.fractionCompleted) } }
    }
}
