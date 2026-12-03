import Foundation
import InkstoneKit
import SwiftData
@testable import Inkstone

/// A scripted model: no network, no cost, deterministic. Records every request it receives.
final class FakeLLM: LLMProvider, @unchecked Sendable {
    struct Reply: Sendable {
        var events: [StreamEvent] = []
        /// Thrown after the events.
        var error: ProviderError?
        /// Before the first event.
        var delay: Duration = .zero
        /// After the events, wait until cancelled (to test the stop button).
        var hang = false
    }

    enum Kind: Equatable { case main, nodeSummary, pathSummary, title, suggestions, compression, manuscriptSummary }

    private let lock = NSLock()
    private var log: [(Kind, ChatRequest)] = []
    private let respond: @Sendable (Kind, ChatRequest, Int) -> Reply

    /// `respond` gets the request kind, the request and how many requests of that kind came before.
    init(respond: @escaping @Sendable (Kind, ChatRequest, Int) -> Reply = FakeLLM.standard) {
        self.respond = respond
    }

    var requests: [(Kind, ChatRequest)] { lock.withLock { log } }
    func requests(_ kind: Kind) -> [ChatRequest] { requests.filter { $0.0 == kind }.map(\.1) }

    static func kind(of request: ChatRequest) -> Kind {
        let system = request.system ?? ""
        if request.messages.last?.text.contains("<context_compression>") == true { return .compression }
        if system.contains("进度概要") { return .pathSummary }
        if system.contains("给自己的稿件写摘要") { return .manuscriptSummary }
        if system.contains("用一句话") { return .nodeSummary }
        if system.contains("起一个简短的标题") { return .title }
        if system.contains("下一句可以对 AI 说什么") { return .suggestions }
        return .main
    }

    static func text(_ text: String, stop: String = "end_turn") -> Reply {
        Reply(events: [.textDelta(text), .usage(TokenUsage(input: 100, output: 20, cacheRead: 30)), .stopReason(stop)])
    }

    @Sendable static func standard(_ kind: Kind, _ request: ChatRequest, _ count: Int) -> Reply {
        switch kind {
        case .main: text("回复\(count + 1)")
        case .nodeSummary: text("节点摘要\(count + 1)")
        case .pathSummary: text("路径摘要\(count + 1)")
        case .title: text("「雨夜旧书店」")
        case .suggestions: text("1. 继续写\n2. 加一段对白\n3. 放慢节奏")
        case .compression: text("前情提要\(count + 1)")
        case .manuscriptSummary: text("摘要：稿件摘要\(count + 1)")
        }
    }

    func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        let kind = Self.kind(of: request)
        let reply: Reply = lock.withLock {
            let count = log.filter { $0.0 == kind }.count
            log.append((kind, request))
            return respond(kind, request, count)
        }
        return AsyncThrowingStream { continuation in
            let task = Task {
                if reply.delay > .zero { try? await Task.sleep(for: reply.delay) }
                for event in reply.events { continuation.yield(event) }
                if reply.hang {
                    while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
                    continuation.finish(throwing: CancellationError())
                    return
                }
                if let error = reply.error { continuation.finish(throwing: error) } else { continuation.finish() }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func listModels() async throws -> [String] { ["fake-model"] }
}

/// An engine over an in-memory store and a throwaway settings suite, wired to a FakeLLM.
@MainActor
final class Harness {
    let container: ModelContainer
    let defaults: UserDefaults
    let suiteName = "inkstone.tests.\(UUID().uuidString)"
    let llm: FakeLLM
    let engine: ChatEngine
    let provider: ProviderConfig
    let project: Project
    let conversation: Conversation

    init(aux: Bool = false, llm: FakeLLM = FakeLLM()) {
        container = try! ModelContainer(for: Schema(versionedSchema: SchemaLatest.self),
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        defaults = UserDefaults(suiteName: suiteName)!
        self.llm = llm
        engine = ChatEngine(context: container.mainContext, defaults: defaults, makeProvider: { _ in llm })
        engine.manuscriptSummaryDelay = .zero
        // $1 / $2 per million tokens, 1M window: easy numbers, independent of the real price table.
        engine.priceLookup = { _ in ModelPrice(input: 1e-6, output: 2e-6, contextWindow: 1_000_000) }
        provider = ProviderConfig(kind: .anthropic, name: "Fake")
        provider.defaultModel = "claude-opus-5-5"
        project = Project(name: "测试项目")
        conversation = Conversation(project: project, providerID: provider.id, model: "")
        let context = container.mainContext
        context.insert(provider)
        context.insert(project)
        context.insert(conversation)
        if aux {
            defaults.set(provider.id.uuidString, forKey: AuxSettings.providerKey)
            defaults.set("aux-model", forKey: AuxSettings.modelKey)
        }
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    var path: [MessageNode] { engine.visiblePath(of: conversation) }
    var head: MessageNode? { path.last }
    var allNodes: [MessageNode] { conversation.nodes ?? [] }

    func node(_ text: String) -> MessageNode? { allNodes.first { $0.text == text } }

    /// Sends and waits for the reply and every auxiliary job.
    func send(_ text: String) async {
        engine.send(text, in: conversation)
        await engine.settle()
    }

    func waitUntil(_ condition: () -> Bool, timeout: Duration = .seconds(3)) async {
        let deadline = ContinuousClock.now + timeout
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}
