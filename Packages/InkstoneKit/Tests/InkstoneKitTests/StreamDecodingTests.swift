import Foundation
import Testing
@testable import InkstoneKit

private func parse(_ raw: String) -> [SSEEvent] {
    var parser = SSEParser()
    var events: [SSEEvent] = []
    // Split on the LF code unit like the byte-level reader does ("\r\n" is one Swift Character).
    for line in raw.components(separatedBy: "\n") {
        if let event = parser.feed(line: line) { events.append(event) }
    }
    if let event = parser.flush() { events.append(event) }
    return events
}

private func decodeAll<D: SSEStreamDecoder>(_ decoder: D, _ raw: String) throws -> [StreamEvent] {
    var decoder = decoder
    return try parse(raw).flatMap { try decoder.decode($0) }
}

@Suite struct SSEParserTests {
    @Test func parsesEventsAndComments() {
        let events = parse("""
        : keep-alive
        event: ping
        data: {"a":1}

        data: line1\r
        data: line2

        data:no-space
        """)
        #expect(events == [
            SSEEvent(event: "ping", data: #"{"a":1}"#),
            SSEEvent(event: nil, data: "line1\nline2"),
            SSEEvent(event: nil, data: "no-space"),
        ])
    }
}

@Suite struct DecoderTests {
    @Test func anthropic() throws {
        let raw = """
        event: message_start
        data: {"type":"message_start","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":7,"output_tokens":1}}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hmm"}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Hello"}}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":12}}

        event: message_stop
        data: {"type":"message_stop"}
        """
        let events = try decodeAll(AnthropicDecoder(), raw)
        #expect(events == [
            .usage(TokenUsage(input: 10, output: 1, cacheRead: 7)),
            .thinkingDelta("hmm"),
            .textDelta("Hello"),
            .usage(TokenUsage(output: 12)),
            .stopReason("end_turn"),
        ])
    }

    @Test func anthropicErrorEventThrows() {
        let raw = """
        event: error
        data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}
        """
        #expect(throws: ProviderError.api("Overloaded")) { try decodeAll(AnthropicDecoder(), raw) }
    }

    /// Some gateways send both fields, with `reasoning_content` null.
    @Test func openAIReasoningFallsBackPastNull() throws {
        let raw = """
        data: {"choices":[{"delta":{"reasoning_content":null,"reasoning":"think"}}]}
        """
        #expect(try decodeAll(OpenAIDecoder(), raw) == [.thinkingDelta("think")])
    }

    @Test func openAI() throws {
        let raw = """
        data: {"choices":[{"delta":{"reasoning_content":"think"}}]}

        data: {"choices":[{"delta":{"content":"Hi"}}]}

        data: {"choices":[{"delta":{},"finish_reason":"stop"}]}

        data: {"choices":[],"usage":{"prompt_tokens":5,"completion_tokens":2,"prompt_tokens_details":{"cached_tokens":3}}}

        data: [DONE]
        """
        let events = try decodeAll(OpenAIDecoder(), raw)
        #expect(events == [
            .thinkingDelta("think"),
            .textDelta("Hi"),
            .stopReason("stop"),
            .usage(TokenUsage(input: 2, output: 2, cacheRead: 3)),  // 5 prompt tokens, 3 of them cached
        ])
    }

    @Test func gemini() throws {
        let raw = """
        data: {"candidates":[{"content":{"parts":[{"text":"plan","thought":true},{"text":"Once"}],"role":"model"}}]}

        data: {"candidates":[{"content":{"parts":[{"text":" upon"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":4,"candidatesTokenCount":3,"thoughtsTokenCount":2}}
        """
        let events = try decodeAll(GeminiDecoder(), raw)
        #expect(events == [
            .thinkingDelta("plan"),
            .textDelta("Once"),
            .textDelta(" upon"),
            .stopReason("STOP"),
            .usage(TokenUsage(input: 4, output: 5)),
        ])
    }
}

@Suite struct RequestBuildingTests {
    private func body(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func anthropicRequest() throws {
        let provider = AnthropicProvider(endpoint: .init(kind: .anthropic, baseURL: "", apiKey: "k"))
        let request = try provider.makeRequest(ChatRequest(
            model: "claude-opus-5-5", system: "sys",
            messages: [.init(role: .user, text: "hi")], temperature: 0.9, effort: .high
        ))
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
        let json = try body(request)
        #expect(json["temperature"] == nil)
        #expect(json["system"] as? String == "sys")
        #expect(json["fallbacks"] as? String == "default")
        #expect((json["output_config"] as? [String: Any])?["effort"] as? String == "high")
        #expect((json["thinking"] as? [String: Any])?["type"] as? String == "adaptive")
        #expect((json["cache_control"] as? [String: Any])?["type"] as? String == "ephemeral")
    }

    @Test func anthropicProxyOmitsFallbacks() throws {
        let provider = AnthropicProvider(endpoint: .init(kind: .anthropic, baseURL: "https://proxy.example.com/", apiKey: "k"))
        let request = try provider.makeRequest(ChatRequest(model: "claude-haiku-4-5", messages: [.init(role: .user, text: "hi")]))
        #expect(request.url?.absoluteString == "https://proxy.example.com/v1/messages")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == nil)
        let json = try body(request)
        #expect(json["fallbacks"] == nil)
        #expect(json["thinking"] == nil)
    }

    @Test func openAIRequestPutsSystemFirst() throws {
        let provider = OpenAICompatibleProvider(endpoint: .init(kind: .openAICompatible, baseURL: "http://localhost:11434/v1", apiKey: ""))
        let request = try provider.makeRequest(ChatRequest(model: "llama", system: "s", messages: [.init(role: .user, text: "hi")]))
        #expect(request.url?.absoluteString == "http://localhost:11434/v1/chat/completions")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let messages = try #require(try body(request)["messages"] as? [[String: Any]])
        #expect(messages.first?["role"] as? String == "system")
    }

    @Test func geminiRequestMapsRoles() throws {
        let provider = GeminiProvider(endpoint: .init(kind: .gemini, baseURL: "", apiKey: "k"))
        let request = try provider.makeRequest(ChatRequest(model: "models/gemini-x", messages: [
            .init(role: .user, text: "a"), .init(role: .assistant, text: "b"),
        ]))
        #expect(request.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models/gemini-x:streamGenerateContent?alt=sse")
        let contents = try #require(try body(request)["contents"] as? [[String: Any]])
        #expect(contents.map { $0["role"] as? String } == ["user", "model"])
    }

    @Test func missingModelThrows() {
        let provider = AnthropicProvider(endpoint: .init(kind: .anthropic, baseURL: "", apiKey: "k"))
        #expect(throws: ProviderError.missingModel) {
            try provider.makeRequest(ChatRequest(model: "", messages: []))
        }
    }
}
