import Foundation

/// Public API list prices in dollars per million tokens. Plans are billed differently, so a cost from these
/// prices shows what the same use would cost through the API, not what was charged.
public struct ModelPrice: Equatable {
    public var input: Double
    public var output: Double
    public var cacheWrite: Double
    public var cacheWriteHour: Double
    public var cacheRead: Double

    /// Claude's cache multipliers: 1.25x input for a five minute write, 2x for an hour, 0.1x to read.
    static func claude(_ input: Double, _ output: Double, cacheRead: Double? = nil) -> ModelPrice {
        ModelPrice(input: input, output: output, cacheWrite: input * 1.25, cacheWriteHour: input * 2,
                   cacheRead: cacheRead ?? input / 10)
    }

    /// OpenAI's prices: input, cached input, and output. Cache writes count as input: Codex's credits have no separate
    /// charge for them, and its logs have reported none so far.
    static func openAI(_ input: Double, cached: Double, _ output: Double) -> ModelPrice {
        ModelPrice(input: input, output: output, cacheWrite: input, cacheWriteHour: input, cacheRead: cached)
    }

    public func cost(of usage: TokenUsage) -> Double {
        (Double(usage.input) * input + Double(usage.output) * output + Double(usage.cacheWrite) * cacheWrite
            + Double(usage.cacheWriteHour) * cacheWriteHour + Double(usage.cacheRead) * cacheRead) / 1_000_000
    }

    func scaled(by factor: Double) -> ModelPrice {
        ModelPrice(input: input * factor, output: output * factor, cacheWrite: cacheWrite * factor,
                   cacheWriteHour: cacheWriteHour * factor, cacheRead: cacheRead * factor)
    }
}

public enum Pricing {
    public static let verifiedOn = "2026-12-25"
    public static let source = URL(string: "https://platform.claude.com/docs/en/about-claude/pricing")!
    public static let openAISource = URL(string: "https://developers.openai.com/api/docs/pricing")!
    /// Model id prefixes, most specific first. Ids may carry a date suffix, such as `claude-haiku-4-5-20251001`.
    /// Short-context prices: Claude Haiku 5.5 costs more for prompts over 100K tokens, and OpenAI's models for prompts
    /// over 272K tokens, which these leave out.
    private static let table: [(prefix: String, price: ModelPrice)] = [
        ("claude-fable-5-2", .claude(8, 40, cacheRead: 0.2)),
        ("claude-mythos-5-2", .claude(8, 40, cacheRead: 0.2)),
        ("claude-fable-5-1", .claude(10, 50, cacheRead: 0.25)),
        ("claude-mythos-5-1", .claude(10, 50, cacheRead: 0.25)),
        ("claude-fable-5", .claude(10, 50)),
        ("claude-mythos-5", .claude(10, 50)),
        ("claude-opus-5-6", .claude(4, 20, cacheRead: 0.2)),
        ("claude-opus-5-5", .claude(4, 20, cacheRead: 0.2)),
        ("claude-opus-5", .claude(5, 25)),
        ("claude-opus-4-8", .claude(5, 25)),
        ("claude-opus-4-7", .claude(5, 25)),
        ("claude-opus-4-6", .claude(5, 25)),
        ("claude-opus-4-5", .claude(5, 25)),
        ("claude-opus-4-1", .claude(15, 75)),
        ("claude-opus-4", .claude(15, 75)),
        ("claude-3-opus", .claude(15, 75)),
        ("claude-sonnet-5-6", .claude(2, 10, cacheRead: 0.1)),
        ("claude-sonnet-5-5", .claude(2, 10, cacheRead: 0.1)),
        ("claude-sonnet-5", .claude(2, 10)),
        ("claude-sonnet-4-6", .claude(3, 15)),
        ("claude-sonnet-4-5", .claude(3, 15)),
        ("claude-sonnet-4", .claude(3, 15)),
        ("claude-3-7-sonnet", .claude(3, 15)),
        ("claude-3-5-sonnet", .claude(3, 15)),
        ("claude-haiku-5-5", .claude(0.1, 0.5, cacheRead: 0.01)),
        ("claude-haiku-4-5", .claude(1, 5)),
        ("claude-3-5-haiku", .claude(0.8, 4)),
        ("claude-3-haiku", .claude(0.25, 1.25)),
        // Codex's rate card charges 25 credits per dollar of these prices.
        ("gpt-6.3-astra", .openAI(8, cached: 0.4, 40)),
        ("gpt-6.2-astra", .openAI(8, cached: 0.4, 40)),
        ("gpt-6.2-sol", .openAI(2, cached: 0.1, 10)),
        ("gpt-6.1-sol", .openAI(2, cached: 0.1, 10)),
        ("gpt-6.1-terra", .openAI(1, cached: 0.05, 5)),
        ("gpt-6-astra", .openAI(10, cached: 1, 50)),
        ("gpt-6-sol", .openAI(2, cached: 0.2, 10)),
        ("gpt-6-luna", .openAI(0.1, cached: 0.01, 0.5)),
        ("gpt-5.6-sol", .openAI(5, cached: 0.5, 30)),
        ("gpt-5.6-terra", .openAI(2, cached: 0.2, 12)),
        ("gpt-5.6-luna", .openAI(0.2, cached: 0.02, 1.2)),
        // Codex's own safety review, which OpenAI does not count toward plan limits.
        ("codex-auto-review", .openAI(0, cached: 0, 0))
    ]

    /// Nil for a model without a known price, whose cost is then left out rather than guessed.
    public static func price(for model: String) -> ModelPrice? {
        let (id, fast) = variant(of: model)
        let price = table.first { entry in
            if id == entry.prefix || id == entry.prefix + "-latest" { return true }
            guard id.hasPrefix(entry.prefix + "-") else { return false }
            let suffix = id.dropFirst(entry.prefix.count + 1)
            // Dated releases use the same published price. An unknown version must not inherit a family price.
            return suffix.count == 8 && suffix.allSatisfy(\.isNumber)
        }?.price
        // Fast mode costs twice the standard price, with Anthropic and OpenAI alike.
        return fast ? price?.scaled(by: 2) : price
    }

    /// A model id without its variant tags, and whether one of them is Fast mode. Claude Code names a long-context
    /// variant with a suffix, such as "claude-opus-5-5[1m]", and Warden adds "[fast]" for use in Fast mode.
    public static func variant(of model: String) -> (id: String, fast: Bool) {
        var id = model.lowercased()
        var fast = false
        while id.hasSuffix("]"), let bracket = id.lastIndex(of: "[") {
            if id[id.index(after: bracket)..<id.index(before: id.endIndex)] == "fast" { fast = true }
            id = String(id[..<bracket])
        }
        return (id, fast)
    }
}
