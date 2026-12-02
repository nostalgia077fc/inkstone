import Foundation

/// Anthropic Messages API over raw HTTP + SSE.
public struct AnthropicProvider: LLMProvider {
    public static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    let endpoint: ProviderEndpoint
    let session: URLSession

    public init(endpoint: ProviderEndpoint, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    /// Models that return `stop_reason: "refusal"` from safety classifiers and accept server-side fallbacks.
    static func supportsServerFallback(_ model: String) -> Bool {
        ["claude-opus-5-5", "claude-opus-5", "claude-fable-5-2", "claude-fable-5-1", "claude-sonnet-5-5"].contains(model)
    }

    /// Claude 4.6+ models take adaptive thinking; older ones (e.g. Haiku 4.5) don't.
    static func supportsAdaptiveThinking(_ model: String) -> Bool {
        let prefixes = ["claude-opus-5", "claude-opus-4-6", "claude-opus-4-7", "claude-opus-4-8",
                        "claude-sonnet-5", "claude-sonnet-4-6", "claude-fable", "claude-mythos", "claude-haiku-5"]
        return prefixes.contains { model.hasPrefix($0) }
    }

    var isFirstParty: Bool {
        let base = endpoint.baseURL.isEmpty ? endpoint.kind.defaultBaseURL : endpoint.baseURL
        return base.contains("api.anthropic.com")
    }

    func makeRequest(_ request: ChatRequest) throws -> URLRequest {
        guard !request.model.isEmpty else { throw ProviderError.missingModel }
        var urlRequest = URLRequest(url: try endpoint.url("/v1/messages"))
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 600
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.setValue(endpoint.apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": request.model,
            "max_tokens": request.maxTokens,
            "stream": true,
            "messages": TranscriptNormalizer.normalize(request.messages).map {
                ["role": $0.role.rawValue, "content": $0.text]
            },
            // Long writing sessions resend the same history every turn: cache the prefix automatically.
            "cache_control": ["type": "ephemeral"],
        ]
        if let system = request.system?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
            body["system"] = system
        }
        if Self.supportsAdaptiveThinking(request.model) {
            body["thinking"] = ["type": "adaptive", "display": "summarized"]
        }
        if let effort = request.effort {
            body["output_config"] = ["effort": effort.rawValue]
        }
        if isFirstParty, Self.supportsServerFallback(request.model) {
            urlRequest.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        urlRequest.httpBody = try JSON.body(body)
        return urlRequest
    }

    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        do {
            return HTTPStreaming.stream(try makeRequest(request), session: session, decoder: AnthropicDecoder())
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
    }

    public func listModels() async throws -> [String] {
        var urlRequest = URLRequest(url: try endpoint.url("/v1/models?limit=1000"))
        urlRequest.setValue(endpoint.apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        let object = try await HTTPStreaming.getJSON(urlRequest, session: session)
        let data = object["data"] as? [[String: Any]] ?? []
        return data.compactMap { $0["id"] as? String }
    }
}

struct AnthropicDecoder: SSEStreamDecoder {
    func decode(_ event: SSEEvent) throws -> [StreamEvent] {
        guard let object = JSON.object(event.data) else { return [] }
        let type = object["type"] as? String ?? event.event ?? ""
        switch type {
        case "message_start":
            let usage = (object["message"] as? [String: Any])?["usage"] as? [String: Any] ?? [:]
            return [.usage(TokenUsage(
                input: int(usage["input_tokens"]),
                output: int(usage["output_tokens"]),
                cacheRead: int(usage["cache_read_input_tokens"]),
                cacheWrite: int(usage["cache_creation_input_tokens"])
            ))]
        case "content_block_delta":
            let delta = object["delta"] as? [String: Any] ?? [:]
            switch delta["type"] as? String {
            case "text_delta": return (delta["text"] as? String).map { [.textDelta($0)] } ?? []
            case "thinking_delta": return (delta["thinking"] as? String).map { [.thinkingDelta($0)] } ?? []
            default: return []
            }
        case "message_delta":
            var out: [StreamEvent] = []
            if let usage = object["usage"] as? [String: Any] {
                out.append(.usage(TokenUsage(
                    input: int(usage["input_tokens"]),
                    output: int(usage["output_tokens"]),
                    cacheRead: int(usage["cache_read_input_tokens"]),
                    cacheWrite: int(usage["cache_creation_input_tokens"])
                )))
            }
            if let reason = (object["delta"] as? [String: Any])?["stop_reason"] as? String {
                out.append(.stopReason(reason))
            }
            return out
        case "error":
            let message = (object["error"] as? [String: Any])?["message"] as? String ?? event.data
            throw ProviderError.api(message)
        default:
            return []
        }
    }
}
