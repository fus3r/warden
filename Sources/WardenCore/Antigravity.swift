import Foundation

/// Reads what Antigravity reports to Warden. Its CLI runs a status line command with the session's state as JSON each
/// time that state changes, and the CLI and the Antigravity app both run hooks. Warden never runs `agy` or asks Google
/// for anything: Antigravity's terms do not allow other software to use its sign-in.
public enum AntigravityStatus {
    /// A session's status as the bridge saves it. The payload's account fields, `email` and `plan_tier`, are not read.
    public static func bridgeStatus(_ object: [String: Any], sessionID: String, host: SessionHost?, now: Date) -> BridgeStatus {
        let workspace = object["workspace"] as? [String: Any] ?? [:]
        let model = object["model"] as? [String: Any] ?? [:]
        let context = object["context_window"] as? [String: Any] ?? [:]
        return BridgeStatus(sessionID: sessionID,
                            cwd: (workspace["current_dir"] as? String) ?? (object["cwd"] as? String) ?? "",
                            projectDir: workspace["project_dir"] as? String,
                            sessionName: (object["conversation_title"] as? String).map { String($0.prefix(120)) },
                            model: model["display_name"] as? String,
                            contextPercent: number(context["used_percentage"]),
                            totalTokens: (context["total_input_tokens"] as? NSNumber)?.intValue,
                            windows: windows(object["quota"] as? [String: Any] ?? [:], observedAt: now),
                            host: host, updatedAt: now, modelID: model["id"] as? String, provider: .antigravity)
    }

    /// Plan limits from the status line's `quota` map, one per model group and window, as the share used. Antigravity
    /// CLI 1.5.18 reports "gemini-5h", "gemini-weekly", "3p-5h" and "3p-weekly". A group not used yet reports its full
    /// share with the Unix epoch as its reset; it has no window running and is left out, as is a disabled bucket.
    public static func windows(_ quota: [String: Any], observedAt now: Date) -> [UsageWindow] {
        quota.keys.sorted().compactMap { key in
            guard let bucket = quota[key] as? [String: Any], bucket["disabled"] as? Bool != true,
                  let remaining = number(bucket["remaining_fraction"]) else { return nil }
            let reset = date(bucket["reset_time"]).flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil }
                ?? number(bucket["reset_in_seconds"]).flatMap { $0 > 0 ? now.addingTimeInterval($0) : nil }
            if reset == nil, remaining >= 1 { return nil }
            let (scope, minutes) = describe(key)
            return UsageWindow(id: UsageWindow.id(.antigravity, key, account: nil), provider: .antigravity, label: key,
                               usedPercent: min(100, max(0, (1 - remaining) * 100)), resetsAt: reset, observedAt: now,
                               evidence: .provider, minutes: minutes, scope: scope)
        }
    }

    /// The group of other companies' models that Antigravity offers, as its "3p" buckets name it.
    public static let thirdParty = "Third-party"

    /// The model group and window length a bucket id names: "gemini-5h" is Gemini over five hours, and "3p-weekly" the
    /// week of the third-party models Antigravity offers. A bucket whose length its id does not say keeps its id as its label.
    static func describe(_ key: String) -> (scope: String?, minutes: Int?) {
        let words = key.lowercased().split(whereSeparator: { "-_ .".contains($0) }).map(String.init)
        let minutes: Int
        if words.contains(where: { ["weekly", "week", "7d"].contains($0) }) { minutes = 10_080 }
        else if words.contains(where: { ["daily", "day", "1d", "24h"].contains($0) }) { minutes = 1_440 }
        else if words.contains("5h") || (words.contains("five") && words.contains(where: { $0.hasPrefix("hour") })) { minutes = 300 }
        else { return (nil, nil) }
        let windowWords: Set<String> = ["weekly", "week", "7d", "daily", "day", "1d", "24h", "5h", "five", "hour", "hours", "quota", "limit"]
        let group = words.filter { !windowWords.contains($0) }
        guard !group.isEmpty else { return (nil, minutes) }
        return (group.map { word in
            switch word {
            case "3p": return thirdParty
            case "gpt": return "GPT"
            default: return word.prefix(1).uppercased() + word.dropFirst()
            }
        }.joined(separator: " "), minutes)
    }

    /// What the status line says the session does, given the kind Warden recorded last. Nil while the CLI starts or
    /// signs in, which says nothing about the session.
    public static func eventKind(_ object: [String: Any], previous: String?) -> String? {
        if object["tool_confirmation_pending"] as? Bool == true { return "permission" }
        switch object["agent_state"] as? String {
        case "working", "tool_use", "reviewing": return "working"
        case "error": return "failure"
        case "idle":
            // Idle after work ends a turn. A kind the stop hook already recorded, such as a question, stays.
            return previous == "working" || previous == "permission" ? "finished" : previous ?? "idle"
        default: return nil
        }
    }

    /// The final reply in an Antigravity transcript, from at most its last `limit` bytes. Nil when none is there.
    public static func lastAnswer(transcript: URL, limit: Int = 524_288) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: transcript) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > UInt64(limit) ? size - UInt64(limit) : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        // A partial first line, or any line that is not a step, fails to parse and is skipped.
        for line in data.split(separator: 10).reversed() {
            guard let step = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  step["source"] as? String == "MODEL", step["type"] as? String == "PLANNER_RESPONSE",
                  let content = step["content"] as? String,
                  !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            return content
        }
        return nil
    }

    static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }

    static func date(_ value: Any?) -> Date? {
        if let seconds = number(value) { return Date(timeIntervalSince1970: seconds > 1e12 ? seconds / 1000 : seconds) }
        guard let text = value as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}

/// Maps an Antigravity hook to the kind Warden records. The CLI and the app run the same hooks, so this is the only
/// event source for the app's conversations.
public enum AntigravityHookEvent {
    /// The kind and a short failure detail for a hook payload, or nil when it changes nothing. `lastAnswer` reads the
    /// final reply only for a stop, to tell a question from a finished task.
    public static func kind(_ object: [String: Any], previous: String?,
                            lastAnswer: () -> String?) -> (kind: String, detail: String?)? {
        switch object["hookEventName"] as? String {
        case "SessionStart":
            return previous == nil ? ("idle", nil) : nil
        case "PreInvocation":
            // Each model request runs this hook; only the first after a stop or an approval changes anything.
            return previous == "working" ? nil : ("working", nil)
        case "Stop":
            let reason = object["terminationReason"] as? String
            if !((object["error"] as? String) ?? "").isEmpty || reason == "error" || reason == "max_steps_exceeded" {
                return ("failure", reason == "max_steps_exceeded" ? "max_steps_exceeded" : "error")
            }
            // Background tasks of the turn still run, and the agent continues when they end.
            if object["fullyIdle"] as? Bool == false { return previous == "working" ? nil : ("working", nil) }
            return (PromptAdvice.seemsToAskQuestion(lastAnswer() ?? "") ? "question" : "finished", nil)
        default:
            return nil
        }
    }
}
