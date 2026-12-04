import Foundation
import InkstoneKit
import Observation

/// Model prices for cost estimates: LiteLLM's public table (fetched weekly, cached in the sandbox)
/// plus prices the user typed in by hand, which always win.
@Observable
final class PriceBook {
    static let shared = PriceBook()

    private(set) var table: PriceTable?
    private(set) var isUpdating = false
    private(set) var lastError: String?
    /// Lower-cased model ID → manual price (per token).
    private(set) var overrides: [String: ModelPrice] = [:]

    static let refreshInterval: TimeInterval = 7 * 24 * 3600
    private static let overridesKey = "priceOverrides"

    private var cacheURL: URL? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return support.appending(path: "Inkstone/prices.json")
    }

    private init() {
        if let url = cacheURL, let data = try? Data(contentsOf: url) {
            table = try? JSONDecoder().decode(PriceTable.self, from: data)
        }
        if let data = UserDefaults.standard.data(forKey: Self.overridesKey) {
            overrides = (try? JSONDecoder().decode([String: ModelPrice].self, from: data)) ?? [:]
        }
    }

    enum Source: Equatable {
        case manual
        case litellm(key: String)
    }

    struct Match {
        let price: ModelPrice
        let source: Source
    }

    func price(for model: String) -> Match? {
        let id = model.trimmingCharacters(in: .whitespaces).lowercased()
        if let manual = overrides[id] { return Match(price: manual, source: .manual) }
        return table?.price(for: model).map { Match(price: $0.price, source: .litellm(key: $0.key)) }
    }

    func setOverride(_ price: ModelPrice?, for model: String) {
        let id = model.trimmingCharacters(in: .whitespaces).lowercased()
        overrides[id] = price
        if let data = try? JSONEncoder().encode(overrides) {
            UserDefaults.standard.set(data, forKey: Self.overridesKey)
        }
    }

    func refreshIfStale() {
        guard table.map({ Date.now.timeIntervalSince($0.fetchedAt) > Self.refreshInterval }) ?? true else { return }
        Task { await refresh() }
    }

    func refresh() async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: PriceTable.sourceURL)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw ProviderError.http(status: http.statusCode, message: String(localized: "下载价格表失败"))
            }
            let parsed = try PriceTable.parseLiteLLM(data)
            table = parsed
            lastError = nil
            if let url = cacheURL {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? JSONEncoder().encode(parsed).write(to: url, options: .atomic)
            }
        } catch {
            lastError = KitStrings.describe(error)
        }
    }
}

// MARK: - Formatting

enum PriceFormat {
    /// "$0.0042" — enough digits to be meaningful for small amounts.
    static func dollars(_ amount: Double) -> String {
        if amount == 0 { return "$0" }
        if amount < 0.01 { return String(format: "$%.4f", amount) }
        if amount < 1 { return String(format: "$%.3f", amount) }
        return String(format: "$%.2f", amount)
    }

    /// Per-token price as dollars per million tokens: "$4", "$0.28".
    static func perMillion(_ perToken: Double) -> String {
        let value = perToken * 1_000_000
        var text = String(format: "%.4f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return "$" + text
    }

    static func unitLine(_ price: ModelPrice) -> String {
        var parts = [String(localized: "输入 \(perMillion(price.input))"), String(localized: "输出 \(perMillion(price.output))")]
        if let read = price.cacheRead { parts.append(String(localized: "缓存读 \(perMillion(read))")) }
        if let write = price.cacheWrite { parts.append(String(localized: "缓存写 \(perMillion(write))")) }
        return parts.joined(separator: " · ") + String(localized: " / 百万 tokens")

    }
}
