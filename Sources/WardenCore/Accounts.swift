import Foundation

/// One account of an agent: the folder that holds its sessions, settings, and sign-in. `~/.claude` and `~/.codex`
/// hold the default accounts; `CLAUDE_CONFIG_DIR` and `CODEX_HOME` point an agent at another, such as `~/.claude-work`.
public struct AgentAccount: Hashable, Identifiable, Sendable {
    public var provider: AgentProvider
    public var folder: URL
    /// Nil for the default account; otherwise a short name from its folder, such as "work" for `~/.claude-work`.
    public var name: String?

    public init(provider: AgentProvider, folder: URL, name: String?) {
        self.provider = provider
        self.folder = folder
        self.name = name
    }

    public var id: String { "\(provider.rawValue):\(folder.path)" }

    /// The account's folder of session logs.
    public var sessions: URL {
        folder.appendingPathComponent(provider == .claude ? "projects" : "sessions", isDirectory: true)
    }

    /// The environment that pins the CLI to this account, from the one Warden inherited, which may name another account.
    /// Claude Code keeps a separate sign-in for any folder that CLAUDE_CONFIG_DIR names, even `~/.claude`, so the
    /// default Claude account runs without it: naming its folder reads as signed out and returns no limits.
    public func environment(from inherited: [String: String]) -> [String: String] {
        var environment = inherited
        if provider == .claude, name == nil {
            environment.removeValue(forKey: "CLAUDE_CONFIG_DIR")
        } else {
            environment[provider == .claude ? "CLAUDE_CONFIG_DIR" : "CODEX_HOME"] = folder.path
        }
        return environment
    }

    /// Whether the agent itself uses this folder, so that starting its CLI here adds nothing new. A folder Warden found
    /// by its name can be a backup, which must stay as it is: its newest session is also in `original`, the default folder.
    public func isInUse(added: Bool, original: URL, manager: FileManager = .default) -> Bool {
        guard manager.fileExists(atPath: folder.path) else { return false }
        if name == nil || added { return true }
        // Claude Code keeps this file inside a folder that CLAUDE_CONFIG_DIR names.
        if provider == .claude, !manager.fileExists(atPath: folder.appendingPathComponent(".claude.json").path) { return false }
        guard let session = newestSession(manager) else { return false }
        // Codex compresses older logs, which adds an extension.
        let plain = session.hasSuffix(".zst") ? String(session.dropLast(4)) : session
        return ![plain, plain + ".zst"].contains { manager.fileExists(atPath: original.appendingPathComponent($0).path) }
    }

    /// The latest session log, as a path inside the account's folder: `projects/<project>/<id>.jsonl` for Claude Code,
    /// `sessions/<year>/<month>/<day>/<log>` for Codex, whose names sort by date.
    private func newestSession(_ manager: FileManager) -> String? {
        var folder = sessions
        var parts = [sessions.lastPathComponent]
        for _ in 0..<(provider == .claude ? 2 : 4) {
            let entries = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey],
                                                            options: .skipsHiddenFiles)) ?? []
            func modified(_ url: URL) -> Date {
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            }
            guard let newest = provider == .claude ? entries.max(by: { modified($0) < modified($1) })
                : entries.max(by: { $0.lastPathComponent < $1.lastPathComponent }) else { return nil }
            parts.append(newest.lastPathComponent)
            folder = newest
        }
        return parts.joined(separator: "/")
    }

    /// "work" for `~/.claude-work` or `~/.codex_work`, and the folder's own name for any other folder.
    public static func name(for folder: URL, provider: AgentProvider) -> String {
        var name = Substring(folder.lastPathComponent)
        if name.hasPrefix(".") { name = name.dropFirst() }
        let agent = provider == .claude ? "claude" : "codex"
        if name.lowercased().hasPrefix(agent) { name = name.dropFirst(agent.count) }
        while let first = name.first, "-_.".contains(first) { name = name.dropFirst() }
        return name.isEmpty ? folder.lastPathComponent : String(name)
    }

    /// The account a hook or status line runs for, from the environment Claude Code gives it.
    public static func claudeName(environment: [String: String], home: URL) -> String? {
        guard let path = environment["CLAUDE_CONFIG_DIR"], !path.isEmpty else { return nil }
        let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
        guard folder.path != home.appendingPathComponent(".claude").standardizedFileURL.path else { return nil }
        return name(for: folder, provider: .claude)
    }
}

public enum Accounts {
    /// Whether a session, quota reading, or approval belongs to an account still being followed.
    public static func follows(_ provider: AgentProvider, account: String?, in accounts: [AgentAccount]) -> Bool {
        // Antigravity has one sign-in on this Mac and no account folders to follow or leave out.
        provider == .antigravity || accounts.contains { $0.provider == provider && $0.name == account }
    }

    /// The default accounts, other folders in the home folder that hold an agent's sessions, such as
    /// `~/.claude-work`, and folders the user added. Folders the user removed are left out.
    public static func discover(home: URL, codexHome: URL? = nil, added: [URL] = [], removed: Set<String> = [],
                                manager: FileManager = .default) -> [AgentAccount] {
        func holdsSessions(_ folder: URL, _ provider: AgentProvider) -> Bool {
            var isFolder: ObjCBool = false
            let sessions = folder.appendingPathComponent(provider == .claude ? "projects" : "sessions")
            return manager.fileExists(atPath: sessions.path, isDirectory: &isFolder) && isFolder.boolValue
        }
        let claude = home.appendingPathComponent(".claude").standardizedFileURL
        let codex = (codexHome ?? home.appendingPathComponent(".codex")).standardizedFileURL
        var accounts = [AgentAccount(provider: .claude, folder: claude, name: nil),
                        AgentAccount(provider: .codex, folder: codex, name: nil)]
        var candidates = added.map(\.standardizedFileURL)
        let entries = (try? manager.contentsOfDirectory(at: home, includingPropertiesForKeys: nil)) ?? []
        candidates += entries.filter { entry in
            let name = entry.lastPathComponent.lowercased()
            return name.hasPrefix(".claude") || name.hasPrefix(".codex")
        }.map(\.standardizedFileURL)
        for folder in candidates where folder != claude && folder != codex && !removed.contains(folder.path) {
            guard !accounts.contains(where: { $0.folder == folder }) else { continue }
            // A Claude folder also has a `sessions` folder, of live process records, so its name or `projects`
            // decides first.
            let name = folder.lastPathComponent.lowercased()
            let providers: [AgentProvider] = name.contains("codex") ? [.codex] : name.contains("claude") ? [.claude] : [.claude, .codex]
            for provider in providers where holdsSessions(folder, provider) {
                accounts.append(AgentAccount(provider: provider, folder: folder, name: AgentAccount.name(for: folder, provider: provider)))
                break
            }
        }
        return accounts
    }
}
