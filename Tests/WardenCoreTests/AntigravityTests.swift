import XCTest
@testable import WardenCore

final class AntigravityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_795_000_000)

    /// The status line payload Antigravity CLI 1.5 documents, with its account fields.
    private func payload(_ changes: [String: Any] = [:]) -> [String: Any] {
        var object: [String: Any] = [
            "cwd": "/Users/me/code/app",
            "session_id": "84917e14-7cad-46c9-98ec-058b2f1948ce",
            "conversation_id": "84917e14-7cad-46c9-98ec-058b2f1948ce",
            "conversation_title": "Fix the add bug",
            "transcript_path": "/Users/me/.gemini/antigravity-cli/brain/84917e14-7cad-46c9-98ec-058b2f1948ce/.system_generated/logs/transcript.jsonl",
            "model": ["id": "gemini-4-neon-high", "display_name": "Gemini 4 Neon (High)", "effort": "high"],
            "workspace": ["current_dir": "/Users/me/code/app", "project_dir": "/Users/me/code/app"],
            "version": "1.5.18",
            "context_window": ["total_input_tokens": 17758, "total_output_tokens": 555, "context_window_size": 512_000,
                               "used_percentage": 3.5, "remaining_percentage": 96.5],
            "product": "antigravity",
            "quota": ["gemini-weekly": ["remaining_fraction": 0.9378, "reset_time": "2026-11-30T08:00:00Z", "reset_in_seconds": 300_000]],
            "agent_state": "idle",
            "sandbox": ["enabled": false],
            "plan_tier": "google-ai-pro",
            "email": "someone@example.com",
            "terminal_width": 120,
        ]
        for (key, value) in changes { object[key] = value }
        return object
    }

    func testStatusLineBecomesASessionStatusWithoutAccountDetails() throws {
        let status = AntigravityStatus.bridgeStatus(payload(), sessionID: "84917e14-7cad-46c9-98ec-058b2f1948ce", host: nil, now: now)
        XCTAssertEqual(status.provider, .antigravity)
        XCTAssertEqual(status.cwd, "/Users/me/code/app")
        XCTAssertEqual(status.sessionName, "Fix the add bug")
        XCTAssertEqual(status.model, "Gemini 4 Neon (High)")
        XCTAssertEqual(status.modelID, "gemini-4-neon-high")
        XCTAssertEqual(status.contextPercent, 3.5)
        XCTAssertEqual(status.totalTokens, 17758)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let saved = String(decoding: try encoder.encode(status), as: UTF8.self)
        XCTAssertFalse(saved.contains("someone@example.com"))
        XCTAssertFalse(saved.contains("google-ai-pro"))

        // A session folder's conversation becomes an Antigravity session with the CLI's own readings.
        let session = TelemetryParser.merge(AgentSession(id: status.sessionID, provider: .antigravity, surface: "Antigravity",
                                                         cwd: status.cwd, updatedAt: .distantPast),
                                            status: status,
                                            event: BridgeEvent(id: "e", sessionID: status.sessionID, cwd: status.cwd,
                                                               kind: "permission", at: now, provider: .antigravity))
        XCTAssertEqual(session.phase, .needsAttention)
        XCTAssertEqual(session.attention, .permission)
        XCTAssertEqual(session.phaseEvidence, .provider)
        XCTAssertEqual(session.contextEvidence, .provider)
        XCTAssertEqual(session.title, "Fix the add bug")
        XCTAssertEqual(session.windows.map(\.rowLabel), ["Gemini 7d"])
    }

    /// The quota map as Antigravity CLI 1.5.18 writes it, on a plan whose third-party models were not used yet.
    func testQuotaBucketsBecomePlanLimits() throws {
        let observed = ISO8601DateFormatter().date(from: "2026-11-26T11:41:51Z")!
        let quota: [String: Any] = [
            "3p-5h": ["remaining_fraction": 1, "reset_in_seconds": 0, "reset_time": "1970-01-01T00:00:00Z"],
            "3p-weekly": ["remaining_fraction": 1, "reset_in_seconds": 0, "reset_time": "1970-01-01T00:00:00Z"],
            "gemini-5h": ["remaining_fraction": 0.92426145, "reset_in_seconds": 10_790, "reset_time": "2026-11-26T14:41:41Z"],
            "gemini-weekly": ["remaining_fraction": 0.98106533, "reset_in_seconds": 597_590, "reset_time": "2026-12-03T09:41:41Z"],
        ]
        let windows = AntigravityStatus.windows(quota, observedAt: observed)
        XCTAssertEqual(windows.map(\.id), ["Antigravity-gemini-5h", "Antigravity-gemini-weekly"])
        let hours = try XCTUnwrap(windows.first)
        XCTAssertEqual(hours.usedPercent, 7.573855, accuracy: 1e-6)
        XCTAssertEqual(hours.durationMinutes, 300)
        XCTAssertEqual(hours.evidence, .provider)
        XCTAssertEqual(hours.resetsAt, ISO8601DateFormatter().date(from: "2026-11-26T14:41:41Z"))
        XCTAssertEqual(hours.rowLabel, "Gemini 5h")
        XCTAssertEqual(hours.name, "Antigravity Gemini 5h")
        XCTAssertEqual(windows.last?.rowLabel, "Gemini 7d")
        XCTAssertEqual(windows.last?.durationMinutes, 10_080)

        // Once used, the third-party models' limit appears, and must not read like Claude Code's. A disabled bucket stays out.
        var used = quota
        used["3p-weekly"] = ["remaining_fraction": 0.5, "reset_in_seconds": 3_600]
        used["gemini-5h"] = ["remaining_fraction": 0.5, "disabled": true]
        let third = AntigravityStatus.windows(used, observedAt: observed)
        XCTAssertEqual(third.map(\.rowLabel), ["AG 3P 7d", "Gemini 7d"])
        XCTAssertEqual(third.first?.name, "Antigravity Third-party 7d")
        XCTAssertEqual(third.first?.usedPercent, 50)
        XCTAssertEqual(third.first?.resetsAt, observed.addingTimeInterval(3_600))
    }

    func testStatusLineStatesBecomeEventsOnlyWhenTheyChange() {
        func kind(_ state: String, pending: Bool = false, previous: String?) -> String? {
            var changes: [String: Any] = ["agent_state": state]
            if pending { changes["tool_confirmation_pending"] = true }
            return AntigravityStatus.eventKind(payload(changes), previous: previous)
        }
        XCTAssertEqual(kind("idle", previous: nil), "idle")
        XCTAssertEqual(kind("working", previous: "idle"), "working")
        XCTAssertEqual(kind("tool_use", previous: "working"), "working")
        XCTAssertEqual(kind("tool_use", pending: true, previous: "working"), "permission")
        XCTAssertEqual(kind("idle", previous: "working"), "finished")
        XCTAssertEqual(kind("idle", previous: "permission"), "finished")
        XCTAssertEqual(kind("idle", previous: "question"), "question", "the stop hook already read the reply")
        XCTAssertEqual(kind("error", previous: "working"), "failure")
        XCTAssertEqual(kind("idle", previous: "failure"), "failure")
        XCTAssertNil(kind("initializing", previous: nil))
        XCTAssertNil(kind("authenticating", previous: "finished"))
    }

    func testHooksBecomeEvents() {
        // The fields Antigravity CLI 1.5.18 sent its Stop hook.
        let stop: [String: Any] = [
            "hookEventName": "Stop", "conversationId": "84917e14-7cad-46c9-98ec-058b2f1948ce",
            "cwd": "/Users/me/code/app", "workspacePaths": ["/Users/me/code/app"], "executionNum": 0,
            "fullyIdle": true, "terminationReason": "NO_TOOL_CALL", "error": "", "continuationActive": false,
            "lastUserInput": "Fix the bug in calc.py", "modelName": "gemini-4-neon-high",
            "transcriptPath": "/tmp/none.jsonl", "artifactDirectoryPath": "/tmp",
        ]
        func kind(_ object: [String: Any], previous: String?, answer: String? = nil) -> String? {
            AntigravityHookEvent.kind(object, previous: previous, lastAnswer: { answer })?.kind
        }
        XCTAssertEqual(kind(stop, previous: "working", answer: "Fixed `add` and the test passes."), "finished")
        XCTAssertEqual(kind(stop, previous: "working", answer: "Which of the two fixes do you want?"), "question")
        XCTAssertEqual(kind(stop.merging(["fullyIdle": false]) { $1 }, previous: "finished"), "working")
        XCTAssertNil(kind(stop.merging(["fullyIdle": false]) { $1 }, previous: "working"))
        let failed = AntigravityHookEvent.kind(stop.merging(["terminationReason": "error", "error": "model unavailable"]) { $1 },
                                               previous: "working", lastAnswer: { nil })
        XCTAssertEqual(failed?.kind, "failure")
        XCTAssertEqual(failed?.detail, "error", "only the reason is kept, never the message")
        XCTAssertEqual(AntigravityHookEvent.kind(stop.merging(["terminationReason": "max_steps_exceeded"]) { $1 },
                                                 previous: "working", lastAnswer: { nil })?.detail, "max_steps_exceeded")

        let invocation: [String: Any] = ["hookEventName": "PreInvocation", "conversationId": "c", "invocationNum": 0, "initialNumSteps": 1]
        XCTAssertEqual(kind(invocation, previous: "finished"), "working")
        XCTAssertEqual(kind(invocation, previous: "permission"), "working")
        XCTAssertNil(kind(invocation, previous: "working"), "every model request runs the hook")
        XCTAssertEqual(kind(["hookEventName": "SessionStart", "conversationId": "c"], previous: nil), "idle")
        XCTAssertNil(kind(["hookEventName": "SessionStart", "conversationId": "c"], previous: "working"))
        XCTAssertNil(kind(["hookEventName": "PostToolUse", "conversationId": "c"], previous: "working"))
    }

    func testLastAnswerComesFromTheTranscriptTail() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let transcript = folder.appendingPathComponent("transcript_full.jsonl")
        // Steps as Antigravity CLI 1.5.18 writes them.
        let steps: [[String: Any]] = [
            ["step_index": 0, "source": "USER_EXPLICIT", "type": "USER_INPUT", "status": "DONE", "content": "<USER_REQUEST>\nFix it\n</USER_REQUEST>"],
            ["step_index": 1, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE", "content": "",
             "tool_calls": [["name": "read_file", "args": ["Path": "\"/Users/me/code/app/calc.py\""]]]],
            ["step_index": 2, "source": "MODEL", "type": "GENERIC", "status": "DONE", "content": String(repeating: "x", count: 4000)],
            ["step_index": 3, "source": "MODEL", "type": "PLANNER_RESPONSE", "status": "DONE",
             "content": "Should I also add a test?", "model": "gemini-4-neon-high"],
            ["step_index": 4, "source": "SYSTEM", "type": "SYSTEM_MESSAGE", "status": "DONE", "content": "reminder"],
        ]
        let lines = try steps.map { String(decoding: try JSONSerialization.data(withJSONObject: $0), as: UTF8.self) }
        try (lines.joined(separator: "\n") + "\n").write(to: transcript, atomically: true, encoding: .utf8)
        XCTAssertEqual(AntigravityStatus.lastAnswer(transcript: transcript), "Should I also add a test?")
        // A tail that starts inside a line still finds the reply.
        XCTAssertEqual(AntigravityStatus.lastAnswer(transcript: transcript, limit: 300), "Should I also add a test?")
        XCTAssertNil(AntigravityStatus.lastAnswer(transcript: folder.appendingPathComponent("missing.jsonl")))
    }

    func testAntigravityHasNoAccountFoldersToFollow() {
        XCTAssertTrue(Accounts.follows(.antigravity, account: nil, in: []))
        XCTAssertFalse(Accounts.follows(.codex, account: nil, in: []))
    }
}

final class AntigravityInstallerTests: XCTestCase {
    private var folder: URL!
    private var settings: URL!
    private var hooks: URL!
    private var helper: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("config"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("antigravity-cli"), withIntermediateDirectories: true)
        settings = folder.appendingPathComponent("antigravity-cli/settings.json")
        hooks = folder.appendingPathComponent("config/hooks.json")
        helper = try makeHelper("Warden.app")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testConnectingKeepsOtherHooksAndSettingsAndDisconnectRestoresThem() throws {
        try write(["trustedWorkspaces": ["/Users/me/code"]], to: settings)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settings.path)
        let other: [String: Any] = ["Stop": [["type": "command", "command": "/Users/me/bin/journal hook", "timeout": 10]]]
        try write(["handoff-journal": other], to: hooks)

        try AntigravityInstaller.install(helper: helper, settingsURL: settings, hooksURL: hooks)
        var root = try read(settings)
        let line = try XCTUnwrap(root["statusLine"] as? [String: Any])
        XCTAssertEqual(line["command"] as? String, ClaudeInstaller.statusCommand(helper, "agy-status", chain: nil))
        XCTAssertEqual(line["stack_with_default"] as? Bool, true, "Antigravity's own line stays above Warden's")
        XCTAssertEqual(root["trustedWorkspaces"] as? [String], ["/Users/me/code"])
        var hookRoot = try read(hooks)
        XCTAssertEqual(NSDictionary(dictionary: hookRoot["handoff-journal"] as? [String: Any] ?? [:]), NSDictionary(dictionary: other))
        let mine = try XCTUnwrap(hookRoot["warden"] as? [String: Any])
        XCTAssertEqual(mine.keys.sorted(), AntigravityInstaller.hookEvents.sorted())
        XCTAssertEqual(AntigravityInstaller.status(helper: helper, settingsURL: settings, hooksURL: hooks), .connected)
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: settings.path))[.posixPermissions] as? Int, 0o600)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("antigravity-cli/settings.warden-backup.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("config/hooks.warden-backup.json").path))

        try AntigravityInstaller.uninstall(settingsURL: settings, hooksURL: hooks)
        root = try read(settings)
        XCTAssertNil(root["statusLine"])
        XCTAssertEqual(root["trustedWorkspaces"] as? [String], ["/Users/me/code"])
        hookRoot = try read(hooks)
        XCTAssertEqual(hookRoot.keys.sorted(), ["handoff-journal"])
        XCTAssertEqual(AntigravityInstaller.status(helper: helper, settingsURL: settings, hooksURL: hooks), .notConnected)
    }

    func testAStatusLineOfYourOwnKeepsRunningAndComesBack() throws {
        let original: [String: Any] = ["type": "command", "command": "~/.gemini/antigravity-cli/statusline.sh", "padding": 1]
        try write(["statusLine": original], to: settings)
        try AntigravityInstaller.install(helper: helper, settingsURL: settings, hooksURL: hooks)
        let line = try XCTUnwrap(try read(settings)["statusLine"] as? [String: Any])
        let command = try XCTUnwrap(line["command"] as? String)
        XCTAssertTrue(command.contains("\"\(helper.path)\" agy-status --chain "))
        XCTAssertEqual(ClaudeInstaller.chainArgument(command).flatMap(ClaudeInstaller.chainedCommand), "~/.gemini/antigravity-cli/statusline.sh")
        XCTAssertEqual(line["padding"] as? Int, 1)
        XCTAssertNil(line["stack_with_default"], "your own line decides how it stacks")

        // A moved app needs a repair, which keeps one chain.
        let moved = try makeHelper("Moved/Warden.app")
        XCTAssertEqual(AntigravityInstaller.status(helper: moved, settingsURL: settings, hooksURL: hooks), .needsRepair)
        try AntigravityInstaller.install(helper: moved, settingsURL: settings, hooksURL: hooks)
        let repaired = try XCTUnwrap((try read(settings)["statusLine"] as? [String: Any])?["command"] as? String)
        XCTAssertEqual(repaired.components(separatedBy: "--chain").count, 2)
        XCTAssertEqual(AntigravityInstaller.status(helper: moved, settingsURL: settings, hooksURL: hooks), .connected)

        try AntigravityInstaller.uninstall(settingsURL: settings, hooksURL: hooks)
        XCTAssertEqual(NSDictionary(dictionary: try read(settings)["statusLine"] as? [String: Any] ?? [:]), NSDictionary(dictionary: original))
    }

    func testAFileThatIsNotJSONLeavesBothFilesUnchanged() throws {
        try write(["trustedWorkspaces": []], to: settings)
        let before = try Data(contentsOf: settings)
        try Data("{ not json".utf8).write(to: hooks)
        XCTAssertThrowsError(try AntigravityInstaller.install(helper: helper, settingsURL: settings, hooksURL: hooks))
        XCTAssertEqual(try Data(contentsOf: settings), before)
        XCTAssertEqual(try Data(contentsOf: hooks), Data("{ not json".utf8))
    }

    func testSettingsLinkedFromDotfilesStayLinkedAndPrivate() throws {
        let manager = FileManager.default
        let kept = folder.appendingPathComponent("dotfiles.json")
        let original = Data(#"{"trustedWorkspaces":[]}"#.utf8)
        try original.write(to: kept)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: kept.path)
        try manager.createSymbolicLink(at: settings, withDestinationURL: kept)

        try AntigravityInstaller.install(helper: helper, settingsURL: settings, hooksURL: hooks)
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: settings.path), kept.path)
        XCTAssertEqual(try manager.attributesOfItem(atPath: kept.path)[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(AntigravityInstaller.status(helper: helper, settingsURL: kept, hooksURL: hooks), .connected)
        let backup = folder.appendingPathComponent("antigravity-cli/settings.warden-backup.json")
        XCTAssertEqual(try Data(contentsOf: backup), original)
    }

    func testAnEmptyHookFileCountsAsEmpty() throws {
        try Data().write(to: hooks)
        try AntigravityInstaller.install(helper: helper, settingsURL: settings, hooksURL: hooks)
        XCTAssertEqual(AntigravityInstaller.status(helper: helper, settingsURL: settings, hooksURL: hooks), .connected)
    }

    private func makeHelper(_ app: String) throws -> URL {
        let url = folder.appendingPathComponent("\(app)/Contents/Helpers/WardenBridge")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private func write(_ root: [String: Any], to url: URL) throws {
        try JSONSerialization.data(withJSONObject: root).write(to: url)
    }

    private func read(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }
}
