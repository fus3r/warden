import Foundation
import WardenCore

/// Current plan limits from each provider's own CLI, which answers with its own sign-in, as its usage screen does.
/// Warden reads no credentials, sends no prompt, and calls no other method.
enum AccountUsage {
    /// Codex: `account/rateLimits/read` in the `codex app-server` protocol.
    static func codex(account: AgentAccount, timeout: TimeInterval = 8) -> (windows: [UsageWindow], plan: PlanDetails?)? {
        guard let codex = executable("codex") else { return nil }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let initialize: [String: Any] = ["id": 1, "method": "initialize",
                                         "params": ["clientInfo": ["name": "warden", "title": "Warden", "version": version]]]
        let result = exchange(codex, arguments: ["app-server"], environment: environment(for: account, running: codex), first: initialize,
                              timeout: timeout) { message in
            switch message["id"] as? Int {
            case 1: return .send([["method": "initialized"],
                                  ["id": 2, "method": "account/rateLimits/read", "params": ["excludeResetCreditDetails": false]]])
            case 2: return .finish(message["result"] as? [String: Any])
            default: return .wait
            }
        }
        guard let result else { return nil }
        let windows = TelemetryParser.codexAccountWindows(result, observedAt: Date(), account: account.name)
        var plan = TelemetryParser.codexPlan(result)
        plan?.account = account.name
        return windows.isEmpty ? nil : (windows, plan)
    }

    /// Claude: `get_usage` in Claude Code's control protocol, the data behind `/usage`. Without a prompt no model
    /// request is made. Safe mode keeps hooks, MCP servers, and plugins off, and the session is not saved.
    /// Claude Code marks this request experimental, so an answer in another shape reads as unavailable.
    /// `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` must stay unset: with it, Claude Code only repeats its cached answer.
    static func claude(account: AgentAccount, timeout: TimeInterval = 8) -> (windows: [UsageWindow], plan: PlanDetails?)? {
        guard let claude = executable("claude") else { return nil }
        func control(_ id: String, _ request: [String: Any]) -> [String: Any] {
            ["type": "control_request", "request_id": id, "request": request]
        }
        let arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                         "--safe-mode", "--no-session-persistence"]
        let result = exchange(claude, arguments: arguments, environment: environment(for: account, running: claude),
                              first: control("1", ["subtype": "initialize"]), timeout: timeout) { message in
            guard message["type"] as? String == "control_response",
                  let response = message["response"] as? [String: Any] else { return .wait }
            switch response["request_id"] as? String {
            case "1": return .send([control("2", ["subtype": "get_usage", "skip_behaviors": true])])
            case "2": return .finish(response["response"] as? [String: Any])
            default: return .wait
            }
        }
        guard let result else { return nil }
        let windows = TelemetryParser.claudeAccountWindows(result, observedAt: Date(), account: account.name)
        var plan = TelemetryParser.claudePlan(result)
        plan?.account = account.name
        return windows.isEmpty ? nil : (windows, plan)
    }

    /// Apps opened from Finder do not inherit the shell's PATH, so the folders that installers and Node version managers
    /// use are checked.
    static func executable(_ name: String, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL? {
        let manager = FileManager.default
        var folders = ["\(home.path)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
        folders += [".npm-global/bin", ".bun/bin", ".claude/local", ".volta/bin", ".asdf/shims", ".local/share/mise/shims",
                    ".nodenv/shims", "Library/pnpm"].map { "\(home.path)/\($0)" }
        // nvm and fnm keep a folder for each Node version, so the newest one that has the program is used.
        for (versions, bin) in [(".nvm/versions/node", "bin"), (".local/share/fnm/node-versions", "installation/bin"),
                                ("Library/Application Support/fnm/node-versions", "installation/bin")] {
            let path = "\(home.path)/\(versions)"
            folders += ((try? manager.contentsOfDirectory(atPath: path)) ?? [])
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .map { "\(path)/\($0)/\(bin)" }
        }
        return folders.map { "\($0)/\(name)" }
            .first { manager.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    /// The account's environment, with folders on the PATH that an app opened from Finder does not inherit. npm's
    /// `codex` is a script that starts `node`, which is beside it or in one of the usual folders.
    static func environment(for account: AgentAccount, running executable: URL,
                            inherited: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var environment = account.environment(from: inherited)
        environment["PATH"] = [executable.deletingLastPathComponent().path, inherited["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin",
                               "/opt/homebrew/bin", "/usr/local/bin"].joined(separator: ":")
        return environment
    }

    private static let versionLock = NSLock()
    nonisolated(unsafe) private static var versionCache: (path: String, modified: Date, version: String?, askedAt: Date)?
    nonisolated(unsafe) private static var loggedVersion: String?

    /// Remembers the version in the latest lines of a Claude transcript. The desktop app and the editor extensions bring
    /// a Claude Code of their own, which leaves no `claude` command to ask.
    static func noteClaudeVersion(in tail: Data) {
        for line in tail.split(separator: 10).suffix(5).reversed() {
            guard let entry = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let version = entry["version"] as? String else { continue }
            versionLock.lock()
            loggedVersion = version
            versionLock.unlock()
            return
        }
    }

    /// The installed Claude Code version. The native installer links `claude` to a folder named after its version;
    /// other installs answer `claude --version`, asked again when the program changes, or later when it gave no answer.
    static func claudeVersion() -> String? {
        versionLock.lock()
        defer { versionLock.unlock() }
        guard let link = executable("claude") else { return loggedVersion }
        let target = link.resolvingSymlinksInPath()
        let name = target.lastPathComponent
        if name.first?.isNumber == true, name.split(separator: ".").count == 3 { return name }
        let modified = (try? FileManager.default.attributesOfItem(atPath: target.path)[.modificationDate] as? Date) ?? .distantPast
        if let cached = versionCache, cached.path == target.path, cached.modified == modified,
           cached.version != nil || Date().timeIntervalSince(cached.askedAt) < 600 { return cached.version ?? loggedVersion }
        let account = AgentAccount(provider: .claude, folder: ClaudeInstaller.defaultSettingsURL.deletingLastPathComponent(), name: nil)
        let answer = output(of: link, arguments: ["--version"], environment: environment(for: account, running: link), timeout: 5)
        let version = answer.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: " ").first.map(String.init)
        versionCache = (target.path, modified, version, Date())
        return version ?? loggedVersion
    }

    /// Claude Code's own list of live and background sessions, the supported way to read their state.
    static func claudeAgents(account: AgentAccount, timeout: TimeInterval = 3) -> [AgentViewEntry]? {
        guard let claude = executable("claude"),
              let data = output(of: claude, arguments: ["agents", "--json"], environment: environment(for: account, running: claude),
                                timeout: timeout) else { return nil }
        return ClaudeAgentView.entries(data)
    }

    /// Runs a command and returns what it printed, or nil when it fails or outlasts the timeout.
    static func output(of executable: URL, arguments: [String], environment: [String: String], timeout: TimeInterval) -> Data? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = workingFolder
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        let answer = Answer()
        process.terminationHandler = { _ in answer.finish([:]) }
        guard (try? process.run()) != nil else { return nil }
        var data = Data()
        let reader = DispatchQueue.global(qos: .utility)
        let done = DispatchSemaphore(value: 0)
        reader.async {
            data = pipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        guard answer.wait(timeout: timeout) != nil else {
            process.terminate()
            return nil
        }
        // A process the command left behind can hold its output open.
        guard done.wait(timeout: .now() + 1) == .success else { return nil }
        return process.terminationStatus == 0 ? data : nil
    }

    /// An empty folder the CLIs start in. Warden itself runs in `/`, and Claude Code started there reads folders
    /// such as ~/Movies/TV, which macOS then asks about in Warden's name as access to Apple Music and the media library.
    private static var workingFolder: URL {
        let folder = WardenPaths.support.appendingPathComponent("CLI", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private enum Step {
        case wait
        case send([[String: Any]])
        case finish([String: Any]?)
    }

    /// Exchanges JSON lines with a CLI until `next` finishes. Blocks up to `timeout`, then ends the process.
    /// `environment` is the CLI's whole environment, pinned to the account it reads.
    private static func exchange(_ executable: URL, arguments: [String], environment: [String: String],
                                 first: [String: Any], timeout: TimeInterval,
                                 next: @escaping ([String: Any]) -> Step) -> [String: Any]? {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = workingFolder
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }

        let answer = Answer()
        let writer = input.fileHandleForWriting
        func send(_ message: [String: Any]) {
            guard var data = try? JSONSerialization.data(withJSONObject: message) else { return }
            data.append(10)
            try? writer.write(contentsOf: data)
        }
        let reader = output.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            var buffer = Data()
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let newline = buffer.firstIndex(of: 10) {
                    let line = buffer[buffer.startIndex..<newline]
                    buffer.removeSubrange(buffer.startIndex...newline)
                    guard let message = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
                    switch next(message) {
                    case .wait: break
                    case .send(let messages): messages.forEach(send)
                    case .finish(let result):
                        answer.finish(result)
                        return
                    }
                }
            }
            answer.finish(nil)
        }
        send(first)
        let result = answer.wait(timeout: timeout)
        process.terminate()
        return result
    }

    private final class Answer: @unchecked Sendable {
        private let lock = NSLock()
        private let done = DispatchSemaphore(value: 0)
        private var value: [String: Any]?
        private var finished = false

        func finish(_ result: [String: Any]?) {
            lock.lock()
            defer { lock.unlock() }
            guard !finished else { return }
            finished = true
            value = result
            done.signal()
        }

        func wait(timeout: TimeInterval) -> [String: Any]? {
            guard done.wait(timeout: .now() + timeout) == .success else { return nil }
            lock.lock()
            defer { lock.unlock() }
            return value
        }
    }
}
