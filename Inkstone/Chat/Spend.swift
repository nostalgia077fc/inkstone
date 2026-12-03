import Foundation
import InkstoneKit

/// Estimated spend and token use, per model, over a set of conversations.
struct Spend {
    struct Model: Identifiable {
        let model: String
        var replies = 0
        var input = 0
        var output = 0
        var cacheRead = 0
        var cacheWrite = 0
        /// Nil when the model isn't in the price table.
        var cost: Double?
        var id: String { model }
        var tokens: Int { input + output + cacheRead + cacheWrite }
    }

    var models: [Model] = []
    var replyCost = 0.0
    var auxCost = 0.0
    var compressionCost = 0.0
    /// Replies whose model has no price (left out of the total).
    var unpricedReplies = 0
    /// Total per conversation, for ranking a project's conversations.
    var byConversation: [UUID: Double] = [:]

    var total: Double { replyCost + auxCost + compressionCost }

    /// `extraAux`: auxiliary spend outside the conversations (the project's manuscript summaries).
    init(conversations: [Conversation], extraAux: Double = 0, price: (String) -> ModelPrice?) {
        auxCost = extraAux
        var byModel: [String: Model] = [:]
        for conversation in conversations {
            var conversationTotal = conversation.auxCost + conversation.compressionCost
            auxCost += conversation.auxCost
            compressionCost += conversation.compressionCost
            for node in conversation.nodes ?? [] where node.role == .assistant {
                guard let name = node.model, !name.isEmpty, !node.isManualEdit else { continue }
                var entry = byModel[name] ?? Model(model: name)
                entry.replies += 1
                entry.input += node.inputTokens
                entry.output += node.outputTokens
                entry.cacheRead += node.cacheReadTokens
                entry.cacheWrite += node.cacheWriteTokens
                if let price = price(name) {
                    let cost = price.cost(node.usage)
                    entry.cost = (entry.cost ?? 0) + cost
                    replyCost += cost
                    conversationTotal += cost
                } else {
                    unpricedReplies += 1
                }
                byModel[name] = entry
            }
            byConversation[conversation.id] = conversationTotal
        }
        models = byModel.values.sorted { ($0.cost ?? -1, $0.tokens) > ($1.cost ?? -1, $1.tokens) }
    }

    /// Share of each model for the usage bar: by cost when every model is priced, else by tokens.
    func share(of model: Model) -> Double {
        if models.allSatisfy({ $0.cost != nil }), replyCost > 0 { return (model.cost ?? 0) / replyCost }
        let tokens = models.reduce(0) { $0 + $1.tokens }
        return tokens > 0 ? Double(model.tokens) / Double(tokens) : 0
    }
}

enum TokenFormat {
    /// 950 → "950", 42_100 → "42.1K", 1_200_000 → "1.2M".
    static func short(_ value: Int) -> String {
        switch value {
        case ..<1_000: "\(value)"
        case ..<1_000_000: String(format: value < 100_000 ? "%.1fK" : "%.0fK", Double(value) / 1_000)
        default: String(format: "%.1fM", Double(value) / 1_000_000)
        }
    }
}
