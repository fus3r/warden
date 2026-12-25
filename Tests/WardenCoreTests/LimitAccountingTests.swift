import XCTest
@testable import WardenCore

/// Prices, Fast mode, plan metering, stale status-line readings, repeated windows, and compressed Codex logs.
final class LimitAccountingTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    func testCurrentModelsArePricedAtTheirPublishedRates() throws {
        let million = TokenUsage(input: 1_000_000, cacheWrite: 1_000_000, cacheWriteHour: 1_000_000, cacheRead: 1_000_000,
                                 output: 1_000_000, requests: 1)
        func each(_ model: String) throws -> [Double] {
            let price = try XCTUnwrap(Pricing.price(for: model), model)
            return [price.input, price.cacheWrite, price.cacheWriteHour, price.cacheRead, price.output]
        }
        XCTAssertEqual(try each("claude-fable-5-2"), [8, 10, 16, 0.2, 40])
        XCTAssertEqual(try each("claude-opus-5-6"), [4, 5, 8, 0.2, 20])
        XCTAssertEqual(try each("claude-sonnet-5-6"), [2, 2.5, 4, 0.1, 10])
        XCTAssertEqual(try each("claude-sonnet-5-5"), [2, 2.5, 4, 0.1, 10])
        XCTAssertEqual(try each("claude-haiku-5-5"), [0.1, 0.125, 0.2, 0.01, 0.5])
        // Codex's credits have no cache-write charge apart from input.
        XCTAssertEqual(try each("gpt-6.2-sol"), [2, 2, 2, 0.1, 10])
        XCTAssertEqual(try each("gpt-6.3-astra"), [8, 8, 8, 0.4, 40])
        XCTAssertEqual(try each("gpt-5.6-sol"), [5, 5, 5, 0.5, 30])
        XCTAssertEqual(Pricing.price(for: "codex-auto-review")?.cost(of: million), 0)
        // Variant tags: Claude Code's long-context name, and Fast mode at twice the price.
        XCTAssertEqual(Pricing.price(for: "claude-opus-5-5[1m]"), Pricing.price(for: "claude-opus-5-5"))
        XCTAssertEqual(try each("gpt-6.2-sol[fast]"), [4, 4, 4, 0.2, 20])
        XCTAssertEqual(try each("claude-opus-5-5[1m][fast]"), [8, 10, 16, 0.4, 40])
        // An unknown version still has no price rather than its family's.
        XCTAssertNil(Pricing.price(for: "claude-fable-5-3"))
    }

    func testFastModeUseIsCountedApart() throws {
        // Lines as Codex 0.172 writes them; Fast mode shows as the "priority" service tier and can change in a session.
        let codex = [
            #"{"timestamp":"2026-11-25T19:34:35.000Z","ordinal":1,"type":"session_meta","payload":{"id":"t1","cwd":"/tmp/app","originator":"codex-tui","source":"cli"}}"#,
            #"{"timestamp":"2026-11-25T19:34:36.000Z","ordinal":2,"type":"turn_context","payload":{"cwd":"/tmp/app","model":"gpt-6.2-sol","effort":"xhigh"}}"#,
            #"{"timestamp":"2026-11-25T19:34:37.000Z","ordinal":3,"type":"event_msg","payload":{"type":"thread_settings_applied","thread_id":"t1","thread_settings":{"model":"gpt-6.2-sol","model_provider_id":"openai","service_tier":"priority","approval_policy":"never"}}}"#,
            #"{"timestamp":"2026-11-25T19:35:00.000Z","ordinal":4,"type":"token_usage_record","payload":{"thread_id":"t1","turn_id":"r1","response_id":"resp_1","usage":{"input_tokens":1000,"cached_input_tokens":800,"cache_write_input_tokens":0,"output_tokens":50,"reasoning_output_tokens":10,"total_tokens":1050}}}"#,
            #"{"timestamp":"2026-11-25T19:36:00.000Z","ordinal":5,"type":"event_msg","payload":{"type":"thread_settings_applied","thread_id":"t1","thread_settings":{"model":"gpt-6.2-sol","service_tier":"default"}}}"#,
            #"{"timestamp":"2026-11-25T19:36:30.000Z","ordinal":6,"type":"token_usage_record","payload":{"thread_id":"t1","turn_id":"r2","response_id":"resp_2","usage":{"input_tokens":500,"cached_input_tokens":0,"cache_write_input_tokens":0,"output_tokens":20,"reasoning_output_tokens":0,"total_tokens":520}}}"#
        ]
        var cursor = LedgerCursor()
        var events: [UsageEvent] = []
        UsageLedger.read(Data((codex.joined(separator: "\n") + "\n").utf8), provider: .codex, cursor: &cursor, calendar: utc,
                         events: { events.append($0) })
        XCTAssertEqual(cursor.records.map(\.model), ["gpt-6.2-sol[fast]", "gpt-6.2-sol"])
        XCTAssertEqual(events.map(\.model), ["gpt-6.2-sol[fast]", "gpt-6.2-sol"])

        let claude = #"{"parentUuid":null,"isSidechain":false,"message":{"model":"claude-opus-5-5","id":"msg_9","type":"message","role":"assistant","content":[{"type":"text","text":"Done."}],"stop_reason":"end_turn","usage":{"input_tokens":2,"cache_creation_input_tokens":0,"cache_read_input_tokens":1000,"output_tokens":40,"service_tier":"standard","speed":"fast"}},"requestId":"req_9","type":"assistant","uuid":"a9","timestamp":"2026-11-25T10:00:00.000Z","cwd":"/tmp/app","sessionId":"s9"}"#
        var claudeCursor = LedgerCursor()
        UsageLedger.read(Data((claude + "\n").utf8), provider: .claude, cursor: &claudeCursor, calendar: utc)
        XCTAssertEqual(claudeCursor.records.map(\.model), ["claude-opus-5-5[fast]"])
    }

    func testUseWeighsByHowThePlanMetersIt() throws {
        func use(_ model: String, _ provider: AgentProvider = .claude) -> UsageEvent {
            UsageEvent(at: date("2026-11-25T10:00:00Z"), provider: provider, session: "s", project: "/tmp/app", model: model,
                       usage: TokenUsage(input: 10, cacheRead: 40_000, output: 1_000, requests: 1))
        }
        let fable = use("claude-fable-5-2"), opus = use("claude-opus-5-5")
        XCTAssertEqual(fable.weight, try XCTUnwrap(Pricing.price(for: "claude-fable-5-2")).cost(of: fable.usage) * 2.9, accuracy: 1e-12)
        XCTAssertEqual(opus.weight, try XCTUnwrap(Pricing.price(for: "claude-opus-5-5")).cost(of: opus.usage), accuracy: 1e-12)
        XCTAssertEqual(use("gpt-6.2-sol[fast]", .codex).weight, 2 * use("gpt-6.2-sol", .codex).weight, accuracy: 1e-12)
        XCTAssertEqual(use("gpt-made-up[fast]", .codex).weight, 2 * use("gpt-made-up", .codex).weight, accuracy: 1e-12)
        XCTAssertEqual(use("codex-auto-review", .codex).weight, 0)
    }

    func testAnIdleSessionsStatusLineCountsFromItsLastRequest() {
        let asked = date("2026-11-23T17:00:00Z")
        var session = AgentSession(id: "s1", provider: .claude, surface: "Terminal", cwd: "/tmp/app", updatedAt: asked)
        session.lastRequestAt = asked
        // Claude Code ran the status line again two hours later, with the limits of that request.
        let stale = UsageWindow(id: "Claude-seven_day", provider: .claude, label: "7d", usedPercent: 25,
                                resetsAt: date("2026-11-27T08:00:00Z"), observedAt: date("2026-11-23T18:59:00Z"),
                                evidence: .provider, minutes: 10_080)
        let status = BridgeStatus(sessionID: "s1", cwd: "/tmp/app", model: nil, contextPercent: nil, totalTokens: nil,
                                  windows: [stale], updatedAt: stale.observedAt)
        XCTAssertEqual(TelemetryParser.merge(session, status: status, event: nil).windows.first?.observedAt, asked)
        // A fresh reading keeps its own time, and so does a session without a recorded request.
        session.lastRequestAt = date("2026-11-23T19:00:00Z")
        XCTAssertEqual(TelemetryParser.merge(session, status: status, event: nil).windows.first?.observedAt, stale.observedAt)
        session.lastRequestAt = nil
        XCTAssertEqual(TelemetryParser.merge(session, status: status, event: nil).windows.first?.observedAt, stale.observedAt)
    }

    func testRepeatsOfAFinishedResetAreRemovedOnceAndALaterEndAddsToTheFirst() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let reset = date("2026-09-27T08:00:00Z")
        let earlier = date("2026-09-20T08:00:00Z")
        func period(_ percent: Double, _ resets: Date) -> [String: Any] {
            ["window": "Claude-seven_day", "resetsAt": resets.timeIntervalSinceReferenceDate, "percent": percent,
             "projects": ["/tmp/app": percent], "sessions": [String: Double](), "unexplained": 1.0, "dollars": 0.0, "pricedPoints": 0.0]
        }
        // A ledger from before: the week to Sep 27 recorded three times, once for real and twice from stale readings.
        let saved: [String: Any] = ["version": 1, "trackers": [String: Any](), "events": [Any](), "charges": [Any](),
                                    "finished": [period(70, earlier), period(98, reset), period(98, reset), period(40, reset)]]
        try JSONSerialization.data(withJSONObject: saved).write(to: folder.appendingPathComponent("quota-ledger.json"))
        let ledger = QuotaLedger(directory: folder, calendar: utc)
        XCTAssertEqual(ledger.summary.finished.map(\.percent), [70, 98])

        // A window still followed under that reset ends: it adds to the period already recorded instead of repeating it.
        func week(_ used: Double, at time: String, resets: Date) -> UsageWindow {
            UsageWindow(id: "Claude-seven_day", provider: .claude, label: "7d", usedPercent: used, resetsAt: resets,
                        observedAt: date(time), evidence: .provider, minutes: 10_080)
        }
        _ = ledger.update(events: [], readings: [week(16, at: "2026-09-25T09:00:00Z", resets: reset)],
                          readAt: date("2026-09-25T09:00:10Z"), coverage: date("2026-09-25T00:00:00Z"))
        _ = ledger.update(events: [], readings: [week(30, at: "2026-09-26T09:00:00Z", resets: reset)], readAt: date("2026-09-26T09:00:10Z"))
        let summary = ledger.update(events: [], readings: [week(2, at: "2026-09-27T09:00:00Z", resets: reset.addingTimeInterval(7 * 86_400))],
                                    readAt: date("2026-09-27T09:01:00Z"))
        XCTAssertEqual(summary.finished.count, 2)
        let week27 = try XCTUnwrap(summary.finished.last)
        XCTAssertEqual(week27.percent, 98)
        XCTAssertEqual(week27.unexplained, 1 + 14, accuracy: 1e-9, "the rise from 16% to 30% joins the recorded week")
    }

    func testCompressedCodexLogsAreReadOnce() throws {
        guard let zstd = ["/opt/homebrew/bin/zstd", "/usr/local/bin/zstd"].first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw XCTSkip("zstd is not installed")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let account = AgentAccount(provider: .codex, folder: root.appendingPathComponent("codex"), name: nil)
        let day = account.sessions.appendingPathComponent("2026/11/20")
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        let now = date("2026-11-26T12:00:00Z")
        let lines = [
            #"{"timestamp":"2026-11-20T10:00:00.000Z","ordinal":1,"type":"session_meta","payload":{"id":"01a1ee28-55f9-77e2-a97b-3642fdc9a63a","cwd":"/tmp/app"}}"#,
            #"{"timestamp":"2026-11-20T10:00:01.000Z","ordinal":2,"type":"turn_context","payload":{"cwd":"/tmp/app","model":"gpt-6.2-sol"}}"#,
            #"{"timestamp":"2026-11-20T10:00:30.000Z","ordinal":3,"type":"token_usage_record","payload":{"thread_id":"01a1ee28-55f9-77e2-a97b-3642fdc9a63a","usage":{"input_tokens":1000,"cached_input_tokens":0,"cache_write_input_tokens":0,"output_tokens":100,"total_tokens":1100}}}"#
        ]
        let name = "rollout-2026-11-20T10-00-00-01a1ee28-55f9-77e2-a97b-3642fdc9a63a.jsonl"
        let plain = day.appendingPathComponent(name)
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: plain)
        func compress() throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: zstd)
            process.arguments = ["-q", "--rm", plain.path]
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0)
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: plain.path + ".zst")
        }

        // Read only once compressed, as for a session that ended while Warden was not running.
        try compress()
        let directory = root.appendingPathComponent("history")
        XCTAssertEqual(UsageHistory(directory: directory).update(accounts: [account], now: now).records.reduce(0) { $0 + $1.usage.total }, 1100)

        // Read first as a plain log, then compressed by Codex: the same lines count once.
        try FileManager.default.removeItem(at: plain.appendingPathExtension("zst"))
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: plain)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: plain.path)
        let other = root.appendingPathComponent("history-2")
        let history = UsageHistory(directory: other)
        XCTAssertEqual(history.update(accounts: [account], now: now).records.reduce(0) { $0 + $1.usage.total }, 1100)
        try compress()
        XCTAssertEqual(history.update(accounts: [account], now: now.addingTimeInterval(60)).records.reduce(0) { $0 + $1.usage.total }, 1100)
        history.flush(now: now)
        XCTAssertEqual(UsageHistory(directory: other).update(accounts: [account], now: now.addingTimeInterval(120)).records
            .reduce(0) { $0 + $1.usage.total }, 1100)
    }
}
