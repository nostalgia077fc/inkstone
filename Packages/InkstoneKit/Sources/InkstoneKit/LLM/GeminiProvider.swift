import Foundation

/// Google Gemini API (`streamGenerateContent` with `alt=sse`).
public struct GeminiProvider: LLMProvider {
    let endpoint: ProviderEndpoint
    let session: URLSession

    public init(endpoint: ProviderEndpoint, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    static func modelPath(_ model: String) -> String {
        let name = model.hasPrefix("models/") ? String(model.dropFirst("models/".count)) : model
        return name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
    }

    func makeRequest(_ request: ChatRequest) throws -> URLRequest {
        guard !request.model.isEmpty else { throw ProviderError.missingModel }
        let path = "/v1beta/models/\(Self.modelPath(request.model)):streamGenerateContent?alt=sse"
        var urlRequest = URLRequest(url: try endpoint.url(path))
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 600
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(endpoint.apiKey, forHTTPHeaderField: "x-goog-api-key")

        var generationConfig: [String: Any] = [
            "maxOutputTokens": request.maxTokens,
            "thinkingConfig": ["includeThoughts": true],
        ]
        if let temperature = request.temperature { generationConfig["temperature"] = temperature }

        var body: [String: Any] = [
            "contents": TranscriptNormalizer.normalize(request.messages).map {
                ["role": $0.role == .user ? "user" : "model", "parts": [["text": $0.text]]]
            },
            "generationConfig": generationConfig,
        ]
        if let system = request.system?.trimmingCharacters(in: .whitespacesAndNewlines), !system.isEmpty {
            body["systemInstruction"] = ["parts": [["text": system]]]
        }
        urlRequest.httpBody = try JSON.body(body)
        return urlRequest
    }

    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        do {
            return HTTPStreaming.stream(try makeRequest(request), session: session, decoder: GeminiDecoder())
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
    }

    public func listModels() async throws -> [String] {
        var urlRequest = URLRequest(url: try endpoint.url("/v1beta/models?pageSize=1000"))
        urlRequest.setValue(endpoint.apiKey, forHTTPHeaderField: "x-goog-api-key")
        let object = try await HTTPStreaming.getJSON(urlRequest, session: session)
        let models = object["models"] as? [[String: Any]] ?? []
        return models.compactMap { model -> String? in
            let methods = model["supportedGenerationMethods"] as? [String] ?? []
            guard methods.contains("generateContent"), let name = model["name"] as? String else { return nil }
            return name.hasPrefix("models/") ? String(name.dropFirst("models/".count)) : name
        }
    }
}

struct GeminiDecoder: SSEStreamDecoder {
    func decode(_ event: SSEEvent) throws -> [StreamEvent] {
        guard let object = JSON.object(event.data) else { return [] }
        if let error = object["error"] as? [String: Any] {
            throw ProviderError.api(error["message"] as? String ?? event.data)
        }
        var out: [StreamEvent] = []
        if let candidate = (object["candidates"] as? [[String: Any]])?.first {
            let parts = (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            for part in parts {
                guard let text = part["text"] as? String, !text.isEmpty else { continue }
                out.append((part["thought"] as? Bool) == true ? .thinkingDelta(text) : .textDelta(text))
            }
            if let reason = candidate["finishReason"] as? String {
                out.append(.stopReason(reason))
            }
        }
        if let blockReason = (object["promptFeedback"] as? [String: Any])?["blockReason"] as? String {
            out.append(.stopReason("blocked: \(blockReason)"))
        }
        if let usage = object["usageMetadata"] as? [String: Any] {
            let cached = int(usage["cachedContentTokenCount"])
            out.append(.usage(TokenUsage(
                input: max(int(usage["promptTokenCount"]) - cached, 0),
                output: int(usage["candidatesTokenCount"]) + int(usage["thoughtsTokenCount"]),
                cacheRead: cached
            )))
        }
        return out
    }
}
