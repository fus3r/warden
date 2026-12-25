import XCTest
@testable import WardenCore

final class AccountsTests: XCTestCase {
    func testDefaultAccountsOverrideInheritedAlternativeFolders() {
        let home = URL(fileURLWithPath: "/tmp/warden-accounts")
        let inherited = ["CLAUDE_CONFIG_DIR": "/tmp/other-claude", "CODEX_HOME": "/tmp/other-codex", "PATH": "/usr/bin"]
        let claude = AgentAccount(provider: .claude, folder: home.appendingPathComponent(".claude"), name: nil)
        let codex = AgentAccount(provider: .codex, folder: home.appendingPathComponent(".codex"), name: nil)
        // The CLI must read the selected default account even when Warden inherits another folder. Claude Code reads
        // any folder CLAUDE_CONFIG_DIR names, ~/.claude too, as another sign-in, so its default runs without the variable.
        XCTAssertNil(claude.environment(from: inherited)["CLAUDE_CONFIG_DIR"])
        XCTAssertEqual(codex.environment(from: inherited)["CODEX_HOME"], codex.folder.path)
        XCTAssertEqual(claude.environment(from: inherited)["PATH"], "/usr/bin")
    }

    func testOtherAccountsAreFoundBesideTheDefaultFolders() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        // A second Claude account also has the `sessions` folder of live process records, like `~/.claude`.
        for folder in [".claude/projects", ".claude-work/projects", ".claude-work/sessions", ".codex/sessions",
                       ".codex-watchers/bifrost", "clients/acme-codex/sessions"] {
            try FileManager.default.createDirectory(at: home.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        let added = home.appendingPathComponent("clients/acme-codex")
        let accounts = Accounts.discover(home: home, added: [added])
        XCTAssertEqual(accounts.map(\.provider), [.claude, .codex, .codex, .claude])
        XCTAssertEqual(accounts.map(\.name), [nil, nil, "acme-codex", "work"])
        XCTAssertEqual(accounts.last?.environment(from: [:]), ["CLAUDE_CONFIG_DIR": home.appendingPathComponent(".claude-work").standardizedFileURL.path])
        // A folder removed in Settings stays out.
        XCTAssertEqual(Accounts.discover(home: home, removed: [home.appendingPathComponent(".claude-work").standardizedFileURL.path]).count, 2)

        // Hooks and the status line learn their account from CLAUDE_CONFIG_DIR.
        XCTAssertNil(AgentAccount.claudeName(environment: ["CLAUDE_CONFIG_DIR": home.appendingPathComponent(".claude").path], home: home))
        XCTAssertEqual(AgentAccount.claudeName(environment: ["CLAUDE_CONFIG_DIR": home.appendingPathComponent(".claude-work").path], home: home), "work")
    }

    /// Starting a CLI writes to its folder, so a backup Warden finds by its name must be told from a second account.
    func testABackupOfAnAccountIsNotInUse() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        func write(_ path: String) throws {
            let file = home.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: file)
        }
        for path in [".claude/projects/-tmp-a/one.jsonl", ".claude/.claude.json",
                     ".claude-backup/projects/-tmp-a/one.jsonl", ".claude-backup/.claude.json",
                     ".claude-old/projects/-tmp-a/gone.jsonl",
                     ".claude-work/projects/-tmp-a/two.jsonl", ".claude-work/.claude.json",
                     ".codex/sessions/2026/12/03/rollout-a.jsonl.zst",
                     ".codex-old/sessions/2026/12/03/rollout-a.jsonl",
                     ".codex-plus/sessions/2026/12/03/rollout-a.jsonl", ".codex-plus/sessions/2026/12/04/rollout-b.jsonl"] {
            try write(path)
        }
        func inUse(_ folder: String, _ provider: AgentProvider, added: Bool = false) -> Bool {
            let folder = home.appendingPathComponent(folder)
            let isDefault = [".claude", ".codex", ".missing"].contains(folder.lastPathComponent)
            return AgentAccount(provider: provider, folder: folder, name: isDefault ? nil : "other")
                .isInUse(added: added, original: home.appendingPathComponent(provider == .claude ? ".claude" : ".codex"))
        }
        XCTAssertTrue(inUse(".claude", .claude))
        XCTAssertFalse(inUse(".missing", .claude), "a CLI would create the folder")
        XCTAssertFalse(inUse(".claude-backup", .claude))
        XCTAssertFalse(inUse(".claude-old", .claude))
        XCTAssertTrue(inUse(".claude-old", .claude, added: true), "you chose this folder yourself")
        XCTAssertTrue(inUse(".claude-work", .claude))
        XCTAssertTrue(inUse(".codex", .codex))
        XCTAssertFalse(inUse(".codex-old", .codex))
        XCTAssertTrue(inUse(".codex-plus", .codex))
    }

    func testAnotherAccountsLimitsAndUseStayApart() {
        let reset = Date().addingTimeInterval(86_400)
        let work = UsageWindow(id: UsageWindow.id(.claude, "seven_day", account: "work"), provider: .claude, label: "7d",
                               usedPercent: 50, resetsAt: reset, observedAt: Date(), evidence: .provider, minutes: 10_080, account: "work")
        XCTAssertEqual(work.id, "Claude-work-seven_day")
        XCTAssertEqual(work.rowLabel, "work 7d")
        XCTAssertEqual(work.name, "Claude (work) 7d")

        let today = UsageLedger.dayString(Date())
        let records = [
            UsageRecord(day: today, provider: .claude, model: "claude-sonnet-5", project: "/tmp/a", usage: TokenUsage(input: 1_000_000), account: "work"),
            UsageRecord(day: today, provider: .claude, model: "claude-sonnet-5", project: "/tmp/b", usage: TokenUsage(input: 3_000_000))
        ]
        // The work account's week counts only its own use.
        XCTAssertEqual(UsageSummary(records: records).totals(since: work)?.cost ?? 0, 2, accuracy: 1e-9)
    }
}
