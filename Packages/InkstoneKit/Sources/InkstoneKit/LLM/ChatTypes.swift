import Foundation

public enum ProviderKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case anthropic
    case openAICompatible
    case gemini

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .anthropic: "Anthropic"
        case .openAICompatible: "OpenAI 兼容"
        case .gemini: "Google Gemini"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .anthropic: "https://api.anthropic.com"
        case .openAICompatible: "https://api.openai.com/v1"
        case .gemini: "https://generativelanguage.googleapis.com"
        }
    }

    public var suggestedModel: String {
        switch self {
        case .anthropic: "claude-opus-5-5"
        case .openAICompatible: ""
        case .gemini: ""
        }
    }

    /// Whether the provider exposes an effort / reasoning-depth control we can send.
    public var supportsEffort: Bool { self == .anthropic }
}

public enum ChatRole: String, Codable, Sendable {
    case user
    case assistant
}

public struct ChatMessage: Sendable, Hashable {
    public var role: ChatRole
    public var text: String

    public init(role: ChatRole, text: String) {
        self.role = role
        self.text = text
    }
}

public enum ReasoningEffort: String, CaseIterable, Codable, Sendable, Identifiable {
    case low, medium, high, xhigh, max
    public var id: String { rawValue }
}

public struct ChatRequest: Sendable {
    public var model: String
    public var system: String?
    public var messages: [ChatMessage]
    public var maxTokens: Int
    /// Ignored by Anthropic (the current API version rejects sampling parameters).
    public var temperature: Double?
    public var effort: ReasoningEffort?

    public init(
        model: String,
        system: String? = nil,
        messages: [ChatMessage],
        maxTokens: Int = 32_000,
        temperature: Double? = nil,
        effort: ReasoningEffort? = nil
    ) {
        self.model = model
        self.system = system
        self.messages = messages
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.effort = effort
    }
}

/// Token counts, normalised to Anthropic's convention: `input` excludes cached tokens, which are
/// reported separately in `cacheRead` (OpenAI and Gemini include them in the prompt count).
public struct TokenUsage: Sendable, Equatable, Codable {
    public var input: Int = 0
    public var output: Int = 0
    public var cacheRead: Int = 0
    public var cacheWrite: Int = 0

    public init(input: Int = 0, output: Int = 0, cacheRead: Int = 0, cacheWrite: Int = 0) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite = cacheWrite
    }

    /// Merge a partial report: non-zero fields in `other` win.
    public mutating func merge(_ other: TokenUsage) {
        if other.input != 0 { input = other.input }
        if other.output != 0 { output = other.output }
        if other.cacheRead != 0 { cacheRead = other.cacheRead }
        if other.cacheWrite != 0 { cacheWrite = other.cacheWrite }
    }
}

public enum StreamEvent: Sendable, Equatable {
    case textDelta(String)
    case thinkingDelta(String)
    case usage(TokenUsage)
    /// Provider-reported stop reason (e.g. "end_turn", "max_tokens", "refusal", "stop").
    case stopReason(String)
}

public enum ProviderError: LocalizedError, Sendable, Equatable {
    case http(status: Int, message: String)
    case api(String)
    case invalidBaseURL(String)
    case missingModel

    public var errorDescription: String? {
        switch self {
        case let .http(status, message): "HTTP \(status)：\(message)"
        case let .api(message): message
        case let .invalidBaseURL(url): "无效的 Base URL：\(url)"
        case .missingModel: "还没有选择模型"
        }
    }
}

public struct ProviderEndpoint: Sendable {
    public var kind: ProviderKind
    public var baseURL: String
    public var apiKey: String

    public init(kind: ProviderKind, baseURL: String, apiKey: String) {
        self.kind = kind
        self.baseURL = baseURL
        self.apiKey = apiKey
    }

    func url(_ path: String) throws -> URL {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { base = kind.defaultBaseURL }
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + path), url.scheme != nil else {
            throw ProviderError.invalidBaseURL(baseURL)
        }
        return url
    }
}

public protocol LLMProvider: Sendable {
    func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error>
    func listModels() async throws -> [String]
}

public enum ProviderFactory {
    public static func make(_ endpoint: ProviderEndpoint, session: URLSession = .shared) -> any LLMProvider {
        switch endpoint.kind {
        case .anthropic: AnthropicProvider(endpoint: endpoint, session: session)
        case .openAICompatible: OpenAICompatibleProvider(endpoint: endpoint, session: session)
        case .gemini: GeminiProvider(endpoint: endpoint, session: session)
        }
    }
}

/// Turns an arbitrary branch path into a valid alternating transcript:
/// drops empty turns and merges consecutive same-role turns.
public enum TranscriptNormalizer {
    public static func normalize(_ messages: [ChatMessage]) -> [ChatMessage] {
        var result: [ChatMessage] = []
        for message in messages {
            let trimmed = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let last = result.last, last.role == message.role {
                result[result.count - 1].text = last.text + "\n\n" + message.text
            } else {
                result.append(message)
            }
        }
        // Every provider requires the transcript to start with a user turn.
        while let first = result.first, first.role == .assistant {
            result.removeFirst()
        }
        return result
    }
}
