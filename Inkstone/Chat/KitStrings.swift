import Foundation
import InkstoneKit

/// InkstoneKit carries no localized resources (it will be shared with an iOS app), so its few
/// user-facing strings are Chinese literals; they are translated here, on the app side.
enum KitStrings {
    /// An error as shown to the author.
    static func describe(_ error: Error) -> String {
        guard let error = error as? ProviderError else { return error.localizedDescription }
        switch error {
        case let .http(status, message): return String(localized: "HTTP \(status)：\(lookup(message))")
        case let .api(message): return lookup(message)
        case let .invalidBaseURL(url): return String(localized: "无效的接口地址：\(url)")
        case .missingModel: return String(localized: "还没有选择模型")
        }
    }

    /// Kit's fixed messages; anything else (a server's own message) passes through unchanged.
    static func lookup(_ message: String) -> String {
        switch message {
        case "（无响应内容）": String(localized: "（无响应内容）")
        case "无法解析服务器返回的 JSON": String(localized: "无法解析服务器返回的 JSON")
        case "价格表格式不对": String(localized: "价格表格式不对")
        case "价格表是空的": String(localized: "价格表是空的")
        default: message
        }
    }
}

extension ProviderKind {
    var localizedName: String {
        switch self {
        case .anthropic: "Anthropic"
        case .openAICompatible: String(localized: "OpenAI 兼容")
        case .gemini: "Google Gemini"
        }
    }
}

extension ReasoningEffort {
    var localizedName: String {
        switch self {
        case .low: String(localized: "低", comment: "Thinking effort level")
        case .medium: String(localized: "中", comment: "Thinking effort level")
        case .high: String(localized: "高", comment: "Thinking effort level")
        case .xhigh: String(localized: "很高", comment: "Thinking effort level")
        case .max: String(localized: "最高", comment: "Thinking effort level")
        }
    }

    /// A stored raw value (e.g. a reply's `effortUsed`) as shown in the UI.
    static func displayName(_ raw: String) -> String {
        ReasoningEffort(rawValue: raw)?.localizedName ?? raw
    }
}
