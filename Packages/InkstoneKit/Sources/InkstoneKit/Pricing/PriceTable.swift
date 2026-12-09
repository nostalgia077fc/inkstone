import Foundation

/// Prices for one model, in US dollars per token.
public struct ModelPrice: Codable, Sendable, Equatable {
    public var input: Double
    public var output: Double
    /// Nil: billed like normal input.
    public var cacheRead: Double?
    public var cacheWrite: Double?
    public var contextWindow: Int?
    /// Long-context pricing: above `threshold` prompt tokens, the whole request is billed at these.
    public var tier: Tier?

    public struct Tier: Codable, Sendable, Equatable {
        public var threshold: Int
        public var input: Double
        public var output: Double
        public var cacheRead: Double?
        public var cacheWrite: Double?
    }

    public init(input: Double, output: Double, cacheRead: Double? = nil, cacheWrite: Double? = nil,
                contextWindow: Int? = nil, tier: Tier? = nil) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite = cacheWrite
        self.contextWindow = contextWindow
        self.tier = tier
    }

    /// Estimated cost of one request. `usage` follows the Anthropic convention (input excludes cache).
    public func cost(_ usage: TokenUsage) -> Double {
        let prompt = usage.input + usage.cacheRead + usage.cacheWrite
        if let tier, prompt > tier.threshold {
            return Double(usage.input) * tier.input + Double(usage.output) * tier.output
                + Double(usage.cacheRead) * (tier.cacheRead ?? cacheRead ?? tier.input)
                + Double(usage.cacheWrite) * (tier.cacheWrite ?? cacheWrite ?? tier.input)
        }
        return Double(usage.input) * input + Double(usage.output) * output
            + Double(usage.cacheRead) * (cacheRead ?? input)
            + Double(usage.cacheWrite) * (cacheWrite ?? input)
    }
}

/// Model prices from LiteLLM's community-maintained table
/// (github.com/BerriAI/litellm, model_prices_and_context_window.json), reduced to chat models.
public struct PriceTable: Codable, Sendable, Equatable {
    public static let sourceURL = URL(string:
        "https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json")!

    /// LiteLLM key (e.g. "claude-opus-5-5", "gemini/gemini-3.1-pro-preview") → price.
    public var models: [String: ModelPrice]
    public var fetchedAt: Date

    public init(models: [String: ModelPrice] = [:], fetchedAt: Date = .now) {
        self.models = models
        self.fetchedAt = fetchedAt
    }

    /// Parses the raw LiteLLM file. Throws if it isn't the expected shape.
    public static func parseLiteLLM(_ data: Data, fetchedAt: Date = .now) throws -> PriceTable {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderError.api("价格表格式不对")
        }
        func number(_ value: Any?) -> Double? {
            (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
        }
        var models: [String: ModelPrice] = [:]
        for (key, value) in root {
            guard let entry = value as? [String: Any],
                  (entry["mode"] as? String).map({ $0 == "chat" || $0 == "responses" }) ?? false,
                  let input = number(entry["input_cost_per_token"]),
                  let output = number(entry["output_cost_per_token"]) else { continue }
            var price = ModelPrice(
                input: input, output: output,
                cacheRead: number(entry["cache_read_input_token_cost"]),
                cacheWrite: number(entry["cache_creation_input_token_cost"]).flatMap { $0 > 0 ? $0 : nil },
                contextWindow: (entry["max_input_tokens"] as? NSNumber)?.intValue)
            // Long-context tier: "input_cost_per_token_above_200k_tokens" (no batch / priority suffix).
            // Only one tier is kept: with several, the lowest threshold (where the price first changes),
            // whatever order the keys come in.
            for field in entry.keys where field.hasPrefix("input_cost_per_token_above_") && field.hasSuffix("k_tokens") {
                let middle = field.dropFirst("input_cost_per_token_above_".count).dropLast("k_tokens".count)
                guard let thousands = Int(middle), let tierInput = number(entry[field]) else { continue }
                if let kept = price.tier, kept.threshold <= thousands * 1_000 { continue }
                let suffix = "above_\(middle)k_tokens"
                price.tier = ModelPrice.Tier(
                    threshold: thousands * 1_000, input: tierInput,
                    output: number(entry["output_cost_per_token_\(suffix)"]) ?? output,
                    cacheRead: number(entry["cache_read_input_token_cost_\(suffix)"]),
                    cacheWrite: number(entry["cache_creation_input_token_cost_\(suffix)"]))
            }
            models[key] = price
        }
        guard !models.isEmpty else { throw ProviderError.api("价格表是空的") }
        return PriceTable(models: models, fetchedAt: fetchedAt)
    }

    /// First-party providers win when only a "provider/model" key matches.
    private static let preferredPrefixes = ["anthropic", "openai", "deepseek", "gemini", "xai", "mistral", "openrouter"]

    /// The best entry for a model ID as the app knows it ("deepseek-v4-pro", "models/gemini-3.5-flash").
    public func price(for model: String) -> (key: String, price: ModelPrice)? {
        var id = model.trimmingCharacters(in: .whitespaces).lowercased()
        if id.hasPrefix("models/") { id.removeFirst("models/".count) }
        guard !id.isEmpty else { return nil }
        if let exact = models[id] { return (id, exact) }
        for prefix in Self.preferredPrefixes {
            let key = "\(prefix)/\(id)"
            if let match = models[key] { return (key, match) }
        }
        // Any other "something/model" key, deterministic order.
        if let key = models.keys.filter({ $0.hasSuffix("/\(id)") }).sorted().first {
            return (key, models[key]!)
        }
        return nil
    }
}
