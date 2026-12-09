import Foundation
import Testing
@testable import InkstoneKit

@Suite struct PriceTableTests {
    private let sample = """
    {
      "sample_spec": {"mode": "chat", "input_cost_per_token": 0},
      "claude-opus-5-5": {"mode": "chat", "litellm_provider": "anthropic", "input_cost_per_token": 4e-06,
        "output_cost_per_token": 2e-05, "cache_read_input_token_cost": 2e-07,
        "cache_creation_input_token_cost": 5e-06, "max_input_tokens": 1000000},
      "deepseek/deepseek-v4-pro": {"mode": "chat", "input_cost_per_token": 1.32e-06,
        "output_cost_per_token": 3.96e-06, "cache_read_input_token_cost": 4.4e-08,
        "cache_creation_input_token_cost": 0.0},
      "openrouter/deepseek/deepseek-v4-pro": {"mode": "chat", "input_cost_per_token": 9,
        "output_cost_per_token": 9},
      "gemini/gemini-3.1-pro-preview": {"mode": "chat", "input_cost_per_token": 2e-06,
        "output_cost_per_token": 1.2e-05, "cache_read_input_token_cost": 2e-07,
        "input_cost_per_token_above_200k_tokens": 4e-06, "output_cost_per_token_above_200k_tokens": 1.8e-05,
        "input_cost_per_token_above_200k_tokens_priority": 99},
      "text-embedding-x": {"mode": "embedding", "input_cost_per_token": 1e-07, "output_cost_per_token": 0}
    }
    """

    private func table() throws -> PriceTable { try PriceTable.parseLiteLLM(Data(sample.utf8)) }

    @Test func keepsOnlyPricedChatModels() throws {
        let table = try table()
        #expect(Set(table.models.keys) == ["claude-opus-5-5", "deepseek/deepseek-v4-pro",
                                            "openrouter/deepseek/deepseek-v4-pro", "gemini/gemini-3.1-pro-preview"])
        #expect(table.models["deepseek/deepseek-v4-pro"]?.cacheWrite == nil)   // 0 means "not billed separately"
        #expect(table.models["claude-opus-5-5"]?.contextWindow == 1_000_000)
    }

    @Test func parsesTheLongContextTierButNotItsVariants() throws {
        let tier = try #require(try table().models["gemini/gemini-3.1-pro-preview"]?.tier)
        #expect(tier.threshold == 200_000)
        #expect(tier.input == 4e-06)
        #expect(tier.output == 1.8e-05)
    }

    @Test func withSeveralTiersTheLowestThresholdIsKept() throws {
        let json = """
        {"m": {"mode": "chat", "input_cost_per_token": 1e-06, "output_cost_per_token": 2e-06,
               "input_cost_per_token_above_256k_tokens": 4e-06, "output_cost_per_token_above_256k_tokens": 8e-06,
               "input_cost_per_token_above_128k_tokens": 3e-06, "output_cost_per_token_above_128k_tokens": 6e-06,
               "input_cost_per_token_above_512k_tokens": 5e-06}}
        """
        // Dictionary order varies from run to run; the answer mustn't.
        for _ in 0..<20 {
            let tier = try #require(try PriceTable.parseLiteLLM(Data(json.utf8)).models["m"]?.tier)
            #expect(tier.threshold == 128_000 && tier.input == 3e-06 && tier.output == 6e-06)
        }
    }

    @Test func lookupPrefersExactThenFirstParty() throws {
        let table = try table()
        #expect(table.price(for: "claude-opus-5-5")?.key == "claude-opus-5-5")
        #expect(table.price(for: "DeepSeek-V4-Pro")?.key == "deepseek/deepseek-v4-pro")
        #expect(table.price(for: "models/gemini-3.1-pro-preview")?.key == "gemini/gemini-3.1-pro-preview")
        #expect(table.price(for: "unknown-model") == nil)
    }

    @Test func costUsesCacheAndTierPrices() throws {
        let table = try table()
        let opus = try #require(table.models["claude-opus-5-5"])
        let usage = TokenUsage(input: 1_000, output: 500, cacheRead: 10_000, cacheWrite: 2_000)
        let expected = 1_000 * 4e-06 + 500 * 2e-05 + 10_000 * 2e-07 + 2_000 * 5e-06
        #expect(abs(opus.cost(usage) - expected) < 1e-12)

        let gemini = try #require(table.models["gemini/gemini-3.1-pro-preview"])
        let long = TokenUsage(input: 250_000, output: 1_000)
        #expect(abs(gemini.cost(long) - (250_000 * 4e-06 + 1_000 * 1.8e-05)) < 1e-12)
        let short = TokenUsage(input: 100_000, output: 1_000)
        #expect(abs(gemini.cost(short) - (100_000 * 2e-06 + 1_000 * 1.2e-05)) < 1e-12)
    }

    @Test func roundTripsThroughCodable() throws {
        let table = try table()
        let decoded = try JSONDecoder().decode(PriceTable.self, from: JSONEncoder().encode(table))
        #expect(decoded == table)
    }

    @Test func parsesTheRealFileIfPresent() throws {
        // Optional smoke test against a downloaded copy (not committed).
        let path = ProcessInfo.processInfo.environment["LITELLM_PRICES"] ?? ""
        guard !path.isEmpty, let data = FileManager.default.contents(atPath: path) else { return }
        let table = try PriceTable.parseLiteLLM(data)
        #expect(table.price(for: "deepseek-v4-flash") != nil)
        #expect(table.price(for: "claude-opus-5-5") != nil)
        #expect(table.price(for: "gemini-3.1-pro-preview")?.price.tier != nil)
    }
}
