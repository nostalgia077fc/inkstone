import Foundation

/// Chat Completions API — works with OpenAI, DeepSeek, OpenRouter, Ollama, LM Studio, vLLM, etc.
public struct OpenAICompatibleProvider: LLMProvider {
    let endpoint: ProviderEndpoint
    let session: URLSession

    public init(endpoint: ProviderEndpoint, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    private func authorize(_ request: inout URLRequest) {
        let key = endpoint.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
    }

    func makeRequest(_ request: ChatRequest) throws -> URLRequest {
        guard !request.model.isEmpty else { throw ProviderError.missingModel }
        var urlRequest = URLRequest(url: try endpoint.url("/chat/completions"))
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 600
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        authorize(&urlRequest)

        var messages: [[String: Any]] = []
        if let system = request.system?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
            messages.append(["role": "system", "content": system])
        }
        messages += TranscriptNormalizer.normalize(request.messages).map {
            ["role": $0.role.rawValue, "content": $0.text]
        }
        // max_tokens is deliberately omitted: OpenAI renamed it and compatible servers disagree on the name.
        var body: [String: Any] = [
            "model": request.model,
            "messages": messages,
            "stream": true,
            "stream_options": ["include_usage": true],
        ]
        if let temperature = request.temperature { body["temperature"] = temperature }
        urlRequest.httpBody = try JSON.body(body)
        return urlRequest
    }

    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        do {
            return HTTPStreaming.stream(try makeRequest(request), session: session, decoder: OpenAIDecoder())
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
    }

    public func listModels() async throws -> [String] {
        var urlRequest = URLRequest(url: try endpoint.url("/models"))
        authorize(&urlRequest)
        let object = try await HTTPStreaming.getJSON(urlRequest, session: session)
        let data = object["data"] as? [[String: Any]] ?? []
        return data.compactMap { $0["id"] as? String }.sorted()
    }
}

struct OpenAIDecoder: SSEStreamDecoder {
    func decode(_ event: SSEEvent) throws -> [StreamEvent] {
        if event.data == "[DONE]" { return [] }
        guard let object = JSON.object(event.data) else { return [] }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.api(error["message"] as? String ?? event.data)
        }
        var out: [StreamEvent] = []
        if let choice = (object["choices"] as? [[String: Any]])?.first {
            let delta = choice["delta"] as? [String: Any] ?? [:]
            // DeepSeek uses `reasoning_content`, OpenRouter uses `reasoning`; some send both, one as null.
            if let reasoning = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String),
               !reasoning.isEmpty {
                out.append(.thinkingDelta(reasoning))
            }
            if let text = delta["content"] as? String, !text.isEmpty {
                out.append(.textDelta(text))
            }
            if let reason = choice["finish_reason"] as? String {
                out.append(.stopReason(reason))
            }
        }
        if let usage = object["usage"] as? [String: Any] {
            let details = usage["prompt_tokens_details"] as? [String: Any]
            // DeepSeek may also (or only) report hits as `prompt_cache_hit_tokens`; never add the two.
            let cached = max(int(details?["cached_tokens"]), int(usage["prompt_cache_hit_tokens"]))
            out.append(.usage(TokenUsage(
                input: max(int(usage["prompt_tokens"]) - cached, 0),
                output: int(usage["completion_tokens"]),
                cacheRead: cached
            )))
        }
        return out
    }
}
