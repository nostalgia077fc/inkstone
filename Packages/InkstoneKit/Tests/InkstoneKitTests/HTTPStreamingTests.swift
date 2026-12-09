import Foundation
import Testing
@testable import InkstoneKit

/// Answers every request with a fixed status and body, by URL path.
private final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var responses: [String: (status: Int, body: String)] = [:]
    private static let lock = NSLock()

    static func set(_ path: String, status: Int = 200, body: String) {
        lock.withLock { responses[path] = (status, body) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let stub = Self.lock.withLock { Self.responses[url.path] } ?? (404, "")
        let response = HTTPURLResponse(url: url, statusCode: stub.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(stub.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite struct HTTPStreamingTests {
    private func events(_ path: String, body: String) async throws -> [StreamEvent] {
        StubProtocol.set(path, body: body)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let session = URLSession(configuration: configuration)
        let request = URLRequest(url: URL(string: "https://stub.invalid\(path)")!)
        var out: [StreamEvent] = []
        for try await event in HTTPStreaming.stream(request, session: session, decoder: OpenAIDecoder()) {
            out.append(event)
        }
        return out
    }

    @Test func aStreamIsDecoded() async throws {
        let body = "data: {\"choices\":[{\"delta\":{\"content\":\"你好\"}}]}\n\ndata: [DONE]\n\n"
        #expect(try await events("/ok", body: body) == [.textDelta("你好")])
    }

    /// Some gateways ignore `stream: true` and answer 200 with a plain JSON error.
    @Test func aJSONErrorInsteadOfAStreamThrows() async {
        await #expect(throws: ProviderError.api("model not found")) {
            _ = try await events("/json-error", body: #"{"error":{"message":"model not found"}}"#)
        }
        await #expect(throws: ProviderError.api("quota exceeded")) {
            _ = try await events("/json-array", body: #"[{"error":{"message":"quota exceeded"}}]"#)
        }
    }

    /// A whole (non-streamed) answer isn't an error here; the app reports the empty reply.
    @Test func aPlainJSONAnswerYieldsNothing() async throws {
        let body = #"{"choices":[{"message":{"content":"你好"}}]}"#
        #expect(try await events("/json", body: body).isEmpty)
        #expect(try await events("/empty", body: "").isEmpty)
    }
}
