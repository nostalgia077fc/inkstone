import Foundation

public struct SSEEvent: Sendable, Equatable {
    public var event: String?
    public var data: String

    public init(event: String? = nil, data: String) {
        self.event = event
        self.data = data
    }
}

/// Line-oriented Server-Sent Events parser (https://html.spec.whatwg.org/multipage/server-sent-events.html).
public struct SSEParser: Sendable {
    private var eventName: String?
    private var dataLines: [String] = []

    public init() {}

    /// Feed one line (without its terminator). Returns an event when a blank line completes one.
    public mutating func feed(line rawLine: String) -> SSEEvent? {
        let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
        if line.isEmpty { return flush() }
        if line.hasPrefix(":") { return nil }

        let field: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.hasPrefix(" ") { value = value.dropFirst() }
        } else {
            field = Substring(line)
            value = ""
        }

        switch field {
        case "event": eventName = String(value)
        case "data": dataLines.append(String(value))
        default: break
        }
        return nil
    }

    /// Emit any event still buffered at end of stream.
    public mutating func flush() -> SSEEvent? {
        defer {
            eventName = nil
            dataLines.removeAll()
        }
        guard !dataLines.isEmpty else { return nil }
        return SSEEvent(event: eventName, data: dataLines.joined(separator: "\n"))
    }
}

/// A per-request decoder that turns SSE events into stream events. It may keep state between events.
protocol SSEStreamDecoder: Sendable {
    mutating func decode(_ event: SSEEvent) throws -> [StreamEvent]
}

enum JSON {
    static func object(_ string: String) -> [String: Any]? {
        guard let data = string.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func body(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    /// Extracts a human-readable error message from the common `{"error": {"message": ...}}` shapes.
    static func errorMessage(from data: Data) -> String {
        if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
                return message
            }
            if let error = object["error"] as? String { return error }
            if let message = object["message"] as? String { return message }
        }
        if let first = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
           let error = first.first?["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        let text = String(decoding: data.prefix(2_000), as: UTF8.self)
        return text.isEmpty ? "（无响应内容）" : text
    }

    /// The error in a JSON body (`{"error": …}`, or an array starting with one), if it carries one.
    static func embeddedError(in data: Data) -> String? {
        let object = try? JSONSerialization.jsonObject(with: data)
        guard let first = (object as? [String: Any]) ?? (object as? [[String: Any]])?.first,
              first["error"] != nil else { return nil }
        return errorMessage(from: data)
    }
}

enum HTTPStreaming {
    static func stream<D: SSEStreamDecoder>(
        _ request: URLRequest,
        session: URLSession,
        decoder initialDecoder: D
    ) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200..<300).contains(status) else {
                        var body = Data()
                        for try await byte in bytes {
                            body.append(byte)
                            if body.count > 64_000 { break }
                        }
                        throw ProviderError.http(status: status, message: JSON.errorMessage(from: body))
                    }

                    var decoder = initialDecoder
                    var parser = SSEParser()
                    var buffer: [UInt8] = []
                    buffer.reserveCapacity(4_096)
                    // The body as received until the first event. A server that ignores `stream: true`
                    // answers with one JSON document instead, which may be an error.
                    var unparsed = Data()
                    var sawEvent = false

                    func handle(_ event: SSEEvent) throws {
                        sawEvent = true
                        for output in try decoder.decode(event) {
                            continuation.yield(output)
                        }
                    }

                    for try await byte in bytes {
                        if !sawEvent, unparsed.count < 64_000 { unparsed.append(byte) }
                        if byte == 0x0A {
                            let line = String(decoding: buffer, as: UTF8.self)
                            buffer.removeAll(keepingCapacity: true)
                            if let event = parser.feed(line: line) { try handle(event) }
                        } else {
                            buffer.append(byte)
                        }
                    }
                    if !buffer.isEmpty, let event = parser.feed(line: String(decoding: buffer, as: UTF8.self)) {
                        try handle(event)
                    }
                    if let event = parser.flush() { try handle(event) }
                    if !sawEvent, let message = JSON.embeddedError(in: unparsed) {
                        throw ProviderError.api(message)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func getJSON(_ request: URLRequest, session: URLSession) async throws -> [String: Any] {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw ProviderError.http(status: status, message: JSON.errorMessage(from: data))
        }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw ProviderError.api("无法解析服务器返回的 JSON")
        }
        return object
    }
}

func int(_ value: Any?) -> Int {
    (value as? NSNumber)?.intValue ?? 0
}
