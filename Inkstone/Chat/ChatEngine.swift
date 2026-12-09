import Foundation
import InkstoneKit
import Observation
import SwiftData

/// Owns every tree mutation and every in-flight generation. Views stay declarative and call into this.
@Observable
final class ChatEngine {
    let context: ModelContext

    /// Node the user clicked in the chat or the map — highlighted on the branch map.
    var focusedNodeID: UUID?
    /// Node under the pointer in the chat — lightly highlighted on the branch map.
    var hoveredNodeID: UUID?
    /// Set to ask the transcript to scroll a node into view.
    var scrollTarget: UUID?
    /// Message open in the editor (which then covers the transcript and composer).
    private(set) var editingNodeID: UUID?

    func beginEditing(_ node: MessageNode) {
        guard !isGenerating(node) else { return }
        editingNodeID = node.id
        focusedNodeID = node.id
    }

    /// Leaves the editor. Unless a save already pointed somewhere (the new branch), return to the
    /// message that was being edited.
    func endEditing() {
        if scrollTarget == nil, let id = editingNodeID { scrollTarget = id }
        editingNodeID = nil
    }

    /// Manuscript editor: a block being edited, or a new block being written. Covers the manuscript.
    var manuscriptEditing: ManuscriptEditing?
    /// Block the author clicked in the manuscript: its actions stay visible.
    var focusedBlockID: UUID?
    /// Set to ask the manuscript to scroll a block into view.
    var manuscriptScrollTarget: UUID?
    /// Projects whose manuscript summary is being written.
    var summarizingManuscripts: Set<UUID> = []
    /// Pending (debounced) automatic manuscript summaries, by project.
    @ObservationIgnored var manuscriptSummaryJobs: [UUID: Task<Void, Never>] = [:]
    /// Quiet time after a manuscript change before the automatic summary runs (zero in tests).
    @ObservationIgnored var manuscriptSummaryDelay: Duration = .seconds(4)

    /// Unsent text in each conversation's input box. Kept here rather than in the view, so it survives
    /// whatever hides the box (editing a message, review mode, another conversation). Not saved.
    var drafts: [UUID: String] = [:]
    /// Why the last summary of a message failed, by message. Not saved: the message is left without a
    /// summary, so it can simply be tried again.
    var summaryErrors: [UUID: String] = [:]
    /// Sends waiting for snapshots of the conversations they mention, by conversation: the titles still
    /// to compress (empty while only reusing snapshots).
    var preparingSends: [UUID: [String]] = [:]
    /// Why the last such send failed, by conversation (the draft stays in the box).
    var sendErrors: [UUID: String] = [:]

    private(set) var generating: [UUID: Task<Void, Never>] = [:]
    private(set) var summarizing: Set<UUID> = []

    /// Bumped on every structural change (insert, delete, head/selection move). Views that read a
    /// snapshot depend on it, so they refresh exactly when the tree's shape changes.
    var revision = 0
    @ObservationIgnored private var snapshots: [UUID: TreeSnapshot] = [:]
    /// Asset to open in its editor when its page appears (a new asset starts there).
    var assetEditRequest: UUID?
    /// Asset versions already looked up (see AssetLibrary.swift). Versions never change once saved.
    @ObservationIgnored var assetSnapshots: [UUID: AssetSnapshot] = [:]

    /// Settings store (UserDefaults.standard in the app; a throwaway suite in tests).
    let defaults: UserDefaults
    /// Builds the client for a provider. Tests inject a scripted fake here.
    @ObservationIgnored let makeProvider: (ProviderConfig) -> any LLMProvider
    /// Model ID → price (PriceBook in the app; fixed prices in tests).
    @ObservationIgnored var priceLookup: (String) -> ModelPrice? = { PriceBook.shared.price(for: $0)?.price }

    /// Auxiliary jobs (summaries, titles, suggestions) still running; `settle()` waits for them.
    @ObservationIgnored private var background: [UUID: Task<Void, Never>] = [:]

    init(context: ModelContext, defaults: UserDefaults = .standard,
         makeProvider: @escaping (ProviderConfig) -> any LLMProvider = { $0.makeProvider() }) {
        self.context = context
        self.defaults = defaults
        self.makeProvider = makeProvider
    }

    /// Runs an auxiliary job and keeps track of it until it finishes.
    @discardableResult
    func track(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let id = UUID()
        let task = Task { [weak self] in
            await work()
            self?.background[id] = nil
        }
        background[id] = task
        return task
    }

    /// Waits until no reply is generating and no auxiliary job is running.
    func settle() async {
        while let task = generating.values.first ?? background.values.first {
            await task.value
        }
    }

    // MARK: - Reading the tree

    struct TreeSnapshot {
        let revision: Int
        let nodeCount: Int
        let index: TreeIndex
        let lookup: [UUID: MessageNode]
        private let layoutBox = LayoutBox()

        init(revision: Int, nodes: [MessageNode]) {
            self.revision = revision
            self.nodeCount = nodes.count
            self.index = TreeIndex(nodes.map(\.treeInfo))
            self.lookup = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }

        /// Map layout, computed on first use (the transcript never needs it).
        var layout: TreeLayout {
            if let layout = layoutBox.value { return layout }
            let layout = TreeLayout(index)
            layoutBox.value = layout
            return layout
        }

        private final class LayoutBox { var value: TreeLayout? }
    }

    /// Cached tree for a conversation. Rebuilt only when `revision` or the node count changes.
    func snapshot(of conversation: Conversation) -> TreeSnapshot {
        let revision = self.revision
        let nodes = conversation.nodes ?? []
        if let cached = snapshots[conversation.id], cached.revision == revision, cached.nodeCount == nodes.count {
            return cached
        }
        let snapshot = TreeSnapshot(revision: revision, nodes: nodes)
        snapshots[conversation.id] = snapshot
        return snapshot
    }

    /// Call after changing the tree outside the engine (e.g. bulk imports).
    func invalidateTrees() {
        snapshots.removeAll()
        revision += 1
    }

    func nodes(of conversation: Conversation) -> [UUID: MessageNode] {
        snapshot(of: conversation).lookup
    }

    func tree(of conversation: Conversation) -> TreeIndex {
        snapshot(of: conversation).index
    }

    func headID(of conversation: Conversation, in tree: TreeIndex) -> UUID? {
        if let head = conversation.headID, tree.contains(head) { return head }
        return tree.defaultLeaf()
    }

    /// The root→head transcript currently shown.
    func visiblePath(of conversation: Conversation) -> [MessageNode] {
        guard let head = headID(of: conversation, in: tree(of: conversation)) else { return [] }
        return path(to: head, in: conversation)
    }

    /// Root → `id`.
    func path(to id: UUID, in conversation: Conversation) -> [MessageNode] {
        let snapshot = snapshot(of: conversation)
        return snapshot.index.path(to: id).compactMap { snapshot.lookup[$0] }
    }

    func isHead(_ node: MessageNode) -> Bool {
        guard let conversation = node.conversation else { return false }
        return headID(of: conversation, in: tree(of: conversation)) == node.id
    }

    func isGenerating(_ node: MessageNode) -> Bool { generating[node.id] != nil }

    func isGenerating(in conversation: Conversation) -> Bool {
        (conversation.nodes ?? []).contains { generating[$0.id] != nil }
    }

    func provider(for conversation: Conversation) -> ProviderConfig? {
        conversation.providerID.flatMap(provider(id:))
    }

    private func provider(id: UUID) -> ProviderConfig? {
        try? context.fetch(FetchDescriptor<ProviderConfig>(predicate: #Predicate { $0.id == id })).first
    }

    /// Deletes a provider (its API key is the caller's to remove). Settings that named it, the utility
    /// model and the default for new conversations, are cleared rather than left pointing at nothing;
    /// conversations that used it say so when they next send.
    func deleteProvider(_ provider: ProviderConfig) {
        let id = provider.id.uuidString
        if defaults.string(forKey: AuxSettings.providerKey) == id {
            defaults.removeObject(forKey: AuxSettings.providerKey)
            defaults.removeObject(forKey: AuxSettings.modelKey)
        }
        if defaults.string(forKey: NewConversationSettings.providerKey) == id {
            defaults.removeObject(forKey: NewConversationSettings.providerKey)
            defaults.removeObject(forKey: NewConversationSettings.modelKey)
        }
        context.delete(provider)
        try? context.save()
    }

    // MARK: - Moving around

    /// Makes `id` the head and remembers the chosen child at every fork along the way.
    func setHead(_ conversation: Conversation, to id: UUID) {
        let tree = tree(of: conversation)
        let path = tree.path(to: id)
        let lookup = nodes(of: conversation)
        for (parent, child) in zip(path, path.dropFirst()) where lookup[parent]?.selectedChildID != child {
            lookup[parent]?.selectedChildID = child
        }
        conversation.headID = id
        revision += 1
    }

    /// Rollback: the head moves back to `node`; everything after it stays in the tree as a branch.
    func rollback(to node: MessageNode) {
        guard let conversation = node.conversation else { return }
        setHead(conversation, to: node.id)
        focusedNodeID = node.id
        scrollTarget = node.id
    }

    /// Jumps to a node from the map: shows the branch it belongs to, continuing to its remembered leaf.
    func focus(_ node: MessageNode) {
        guard let conversation = node.conversation else { return }
        let tree = tree(of: conversation)
        setHead(conversation, to: node.id)
        setHead(conversation, to: tree.leaf(from: node.id))
        focusedNodeID = node.id
        scrollTarget = node.id
    }

    func siblings(of node: MessageNode) -> [UUID] {
        guard let conversation = node.conversation else { return [node.id] }
        return tree(of: conversation).siblings(of: node.id)
    }

    func switchSibling(of node: MessageNode, by offset: Int) {
        guard let conversation = node.conversation else { return }
        let tree = tree(of: conversation)
        let siblings = tree.siblings(of: node.id)
        guard let index = siblings.firstIndex(of: node.id) else { return }
        let target = siblings[(index + offset + siblings.count) % siblings.count]
        setHead(conversation, to: tree.leaf(from: target))
        focusedNodeID = target
    }

    // MARK: - Writing

    func send(_ text: String, in conversation: Conversation) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        clearSuggestions(conversation)
        let tree = tree(of: conversation)
        let parent = headID(of: conversation, in: tree)
        if conversation.title == Conversation.untitled, (conversation.nodes ?? []).isEmpty {
            conversation.title = Prompts.localTitle(from: displayText(trimmed))
        }
        // `@名称` becomes a reference pinned to the asset's current version.
        let user = MessageNode(role: .user, text: resolveReferences(trimmed), parentID: parent, conversation: conversation)
        context.insert(user)
        generateReply(to: user)
    }

    /// Head is a user message with no reply (after a rollback or a failed request): answer it.
    func generateReply(in conversation: Conversation) {
        let tree = tree(of: conversation)
        guard let head = headID(of: conversation, in: tree),
              let node = nodes(of: conversation)[head], node.role == .user else { return }
        generateReply(to: node)
    }

    /// New sibling of an assistant message, optionally with a different provider/model.
    func regenerate(_ node: MessageNode, provider: ProviderConfig? = nil, model: String? = nil) {
        guard node.role == .assistant, let conversation = node.conversation,
              let parentID = node.parentID, let parent = nodes(of: conversation)[parentID] else { return }
        generateReply(to: parent, provider: provider, model: model)
    }

    /// Editing never overwrites: the edited text becomes a sibling branch and gets a fresh reply.
    func editAndFork(_ node: MessageNode, newText: String) {
        var trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        // The editor shows references as `@名称`; the same asset keeps the version it pinned before.
        if node.role == .user { trimmed = resolveReferences(trimmed, keeping: AssetMarkers.references(in: node.text)) }
        guard let conversation = node.conversation, !trimmed.isEmpty, trimmed != node.text else { return }
        let edited = MessageNode(role: node.role, text: trimmed, parentID: node.parentID, conversation: conversation)
        context.insert(edited)
        if node.role == .user {
            generateReply(to: edited)
        } else {
            // An edited assistant message is a hand-written alternative; no generation needed.
            edited.providerName = MessageNode.manualEdit
            setHead(conversation, to: edited.id)
            touch(conversation)
        }
        // Land on the edited version (the original is no longer on the visible path).
        focusedNodeID = edited.id
        scrollTarget = edited.id
    }

    /// Permanently deletes one message and relinks the tree: its children are attached to its parent
    /// (or become roots), so nothing after it is lost. Consecutive same-role turns that may result are
    /// merged when sent to a model (TranscriptNormalizer).
    func deleteMessage(_ node: MessageNode) {
        guard let conversation = node.conversation else { return }
        generating[node.id]?.cancel()
        let tree = tree(of: conversation)
        let lookup = nodes(of: conversation)
        let children = tree.children(of: node.id)
        let continuation = node.selectedChildID.flatMap { children.contains($0) ? $0 : nil } ?? children.last
        let wasHead = headID(of: conversation, in: tree) == node.id

        for child in children { lookup[child]?.parentID = node.parentID }
        if let parentID = node.parentID, let parent = lookup[parentID], parent.selectedChildID == node.id {
            parent.selectedChildID = continuation
        }
        context.delete(node)
        revision += 1

        let remaining = self.tree(of: conversation)
        if wasHead || conversation.headID.map({ !remaining.contains($0) }) == true {
            // Stay on the same line of the story: continue into what followed it, else step back.
            let target = continuation.map { remaining.leaf(from: $0) } ?? node.parentID.flatMap { remaining.contains($0) ? $0 : nil }
            conversation.headID = target ?? remaining.defaultLeaf()
        }
        if focusedNodeID == node.id { focusedNodeID = nil }
        if editingNodeID == node.id { editingNodeID = nil }
        touch(conversation)
        try? context.save()
    }

    func stop(_ conversation: Conversation) {
        for node in conversation.nodes ?? [] { generating[node.id]?.cancel() }
    }

    func toggleStar(_ node: MessageNode) {
        node.isStarred.toggle()
    }

    // MARK: - Generation

    private func generateReply(to user: MessageNode, provider overrideProvider: ProviderConfig? = nil, model overrideModel: String? = nil) {
        guard let conversation = user.conversation else { return }
        let reply = MessageNode(role: .assistant, text: "", parentID: user.id, conversation: conversation)
        context.insert(reply)
        setHead(conversation, to: reply.id)
        focusedNodeID = reply.id
        scrollTarget = reply.id
        touch(conversation)

        guard let config = overrideProvider ?? provider(for: conversation) else {
            reply.errorMessage = conversation.providerID == nil
                ? String(localized: "还没有配置服务商。打开「设置」(⌘,) 添加一个。")
                : String(localized: "这个对话用的服务商已经删除了。在输入框下方的模型菜单里换一个。")
            return
        }
        let model = overrideModel ?? conversation.resolvedModel(config)
        reply.providerName = config.name
        reply.model = model

        let context = requestContext(path(to: user.id, in: conversation), includeLast: false)
        reply.contextCheckpointID = context.checkpoint?.id
        reply.contextRawCount = context.rawCount
        let prompt = assembledPrompt(for: conversation, kind: config.kind, model: model)
        let delivered = WritingPrompt.apply(prompt, to: context.messages)
        reply.systemPromptUsed = prompt.text ?? ""
        reply.effortUsed = config.kind.supportsEffort ? conversation.effort?.rawValue : nil
        let request = ChatRequest(
            model: model,
            system: delivered.system,
            messages: delivered.messages,
            effort: config.kind.supportsEffort ? conversation.effort : nil
        )
        let llm = makeProvider(config)
        let replyID = reply.id

        generating[replyID] = Task { [weak self] in
            await self?.run(llm.stream(request), into: reply)
            self?.generating[replyID] = nil
            try? self?.context.save()
            if reply.errorMessage == nil, reply.stopReason != "cancelled", !reply.text.isEmpty {
                self?.afterReply(reply)
                self?.autoCompressIfNeeded(after: reply)
            }
        }
    }

    private func run(_ stream: AsyncThrowingStream<StreamEvent, Error>, into reply: MessageNode) async {
        var text = ""
        var thinking = ""
        var usage = TokenUsage()
        var lastFlush = ContinuousClock.now
        let started = ContinuousClock.now
        var firstToken: Duration?

        func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }

        func flush() {
            reply.text = text
            reply.thinking = thinking
            reply.inputTokens = usage.input
            reply.outputTokens = usage.output
            reply.cacheReadTokens = usage.cacheRead
            reply.cacheWriteTokens = usage.cacheWrite
            reply.durationSeconds = seconds(ContinuousClock.now - started)
            if let firstToken { reply.firstTokenSeconds = seconds(firstToken) }
        }

        do {
            for try await event in stream {
                if firstToken == nil {
                    switch event {
                    case .textDelta, .thinkingDelta: firstToken = ContinuousClock.now - started
                    default: break
                    }
                }
                switch event {
                case let .textDelta(delta): text += delta
                case let .thinkingDelta(delta): thinking += delta
                case let .usage(partial): usage.merge(partial)
                case let .stopReason(reason): reply.stopReason = reason
                }
                // Streaming tokens straight into SwiftData on every delta is wasteful; ~20 fps is plenty.
                if ContinuousClock.now - lastFlush > .milliseconds(50) {
                    flush()
                    lastFlush = .now
                }
            }
            flush()
            // A cancelled task ends the stream quietly (no error is thrown), so check for it here.
            if Task.isCancelled {
                reply.stopReason = "cancelled"
                reply.conversation.map(touch)
                return
            }
            switch reply.stopReason {
            case "refusal":
                reply.errorMessage = String(localized: "模型拒绝了这次请求。可以改写提示后重试，或换一个模型。")
            case let reason? where reply.isFiltered:
                reply.errorMessage = String(localized: "请求被服务商的安全过滤拦截（\(reason)）。")
            default:
                if reply.isTruncated {
                    reply.errorMessage = String(localized: "回复达到长度上限，被截断了。")
                } else if text.isEmpty {
                    // The stream ended normally with nothing in it: say so rather than show a blank reply.
                    reply.errorMessage = Self.emptyReplyMessage
                }
            }
        } catch is CancellationError {
            flush()
            reply.stopReason = "cancelled"
        } catch let error as URLError where error.code == .cancelled {
            flush()
            reply.stopReason = "cancelled"
        } catch {
            flush()
            reply.errorMessage = KitStrings.describe(error)
        }
        reply.conversation.map(touch)
    }

    /// A request that ended normally without any text.
    static var emptyReplyMessage: String {
        String(localized: "模型没有返回任何正文。如果每次都这样，可能是这个服务不支持流式输出，或者接口地址不对。")
    }

    // MARK: - System prompt

    /// The full writing prompt for a conversation (base guidelines → model-family notes → project
    /// style → conversation instructions). Settings live in UserDefaults (see PromptSettings).
    func assembledPrompt(for conversation: Conversation, kind: ProviderKind, model: String) -> WritingPrompt.Assembled {
        WritingPrompt.assemble(.init(
            base: PromptSettings.base(defaults),
            familyNotesEnabled: PromptSettings.familyNotes(defaults),
            projectName: conversation.project?.name ?? "",
            projectStyle: conversation.project?.stylePrompt ?? "",
            conversationInstructions: conversation.systemPrompt,
            model: model,
            kind: kind
        ))
    }

    /// Prompt for the conversation's current provider/model (previews in the composer).
    func assembledPrompt(for conversation: Conversation) -> WritingPrompt.Assembled {
        let config = provider(for: conversation)
        return assembledPrompt(for: conversation, kind: config?.kind ?? .openAICompatible, model: conversation.resolvedModel(config))
    }

    // MARK: - Auxiliary model: summaries, titles, suggestions

    /// Model used for one auxiliary job.
    struct AuxModel {
        let provider: ProviderConfig
        let model: String
    }

    /// The configured auxiliary model, if any (Settings ▸ 通用 ▸ 辅助模型).
    func auxModel() -> AuxModel? {
        let settings = AuxSettings(defaults: defaults)
        guard !settings.model.isEmpty, let provider = settings.providerID.flatMap(provider(id:)) else { return nil }
        return AuxModel(provider: provider, model: settings.model)
    }

    /// For manual actions: the auxiliary model, else the conversation's own model.
    func defaultSummaryModel(for conversation: Conversation) -> AuxModel? {
        if let aux = auxModel() { return aux }
        guard let provider = provider(for: conversation) else { return nil }
        return AuxModel(provider: provider, model: conversation.resolvedModel(provider))
    }

    private func runAux(_ body: ChatRequest.Body, with aux: AuxModel, for conversation: Conversation?) async throws -> String {
        try await runAux(body, with: aux) { conversation?.auxCost += $0 }
    }

    /// Runs one auxiliary request and hands its estimated cost to `charge`.
    func runAux(_ body: ChatRequest.Body, with aux: AuxModel, charge: (Double) -> Void) async throws -> String {
        let result = try await collect(makeProvider(aux.provider).stream(ChatRequest(model: aux.model, body: body)))
        if let price = priceLookup(aux.model) { charge(price.cost(result.usage)) }
        return result.text
    }

    /// Text and usage of a non-streamed (background) request.
    func collect(_ stream: AsyncThrowingStream<StreamEvent, Error>) async throws -> (text: String, usage: TokenUsage) {
        var text = ""
        var usage = TokenUsage()
        for try await event in stream {
            switch event {
            case let .textDelta(delta): text += delta
            case let .usage(partial): usage.merge(partial)
            default: break
            }
        }
        return (text, usage)
    }

    /// Runs after a reply finishes successfully.
    private func afterReply(_ reply: MessageNode) {
        guard let aux = auxModel(), let conversation = reply.conversation else { return }
        let settings = AuxSettings(defaults: defaults)
        if settings.autoSummaries { summarize(reply, with: aux) }
        if settings.autoTitles { autoTitle(conversation, after: reply, with: aux) }
        if settings.suggestions, isHead(reply) {
            refreshSuggestions(conversation, with: aux)
        }
    }

    /// Node summary (this message) then path summary (root → here, built incrementally).
    func summarize(_ node: MessageNode, with chosen: AuxModel? = nil) {
        guard let conversation = node.conversation, !summarizing.contains(node.id),
              let aux = chosen ?? defaultSummaryModel(for: conversation) else { return }
        let path = self.path(to: node.id, in: conversation)
        let request = node.role == .assistant && path.count > 1 ? displayText(path[path.count - 2]) : nil
        summarizing.insert(node.id)
        summaryErrors[node.id] = nil

        track { [weak self] in
            guard let self else { return }
            defer { self.summarizing.remove(node.id) }
            do {
                let nodeLine = try await self.runAux(
                    Prompts.nodeSummary(request: request, message: ChatMessage(role: node.role, text: self.displayText(node))), with: aux,
                    for: conversation)
                let line = String(Prompts.cleanLine(nodeLine).prefix(60))
                guard !line.isEmpty else { throw ProviderError.api(Self.emptyReplyMessage) }
                node.summary = line

                // Incremental path summary: nearest ancestor that has one, plus the steps after it.
                let ancestors = path.dropLast()
                let base = ancestors.last { $0.pathSummary?.isEmpty == false }
                let stepsFrom = base.flatMap { b in path.firstIndex { $0.id == b.id } }.map { $0 + 1 } ?? 0
                let steps = path[stepsFrom...].map { step -> String in
                    let who = step.role == .user ? "作者：" : "AI："
                    if let summary = step.validSummary, step.role == .assistant { return who + summary }
                    return who + String(self.displayText(step).prefix(step.role == .user ? 120 : 200))
                }
                let pathText = try await self.runAux(Prompts.pathSummary(previous: base?.pathSummary, steps: steps), with: aux,
                                                     for: conversation)
                let paragraph = Prompts.cleanParagraph(pathText)
                guard !paragraph.isEmpty else { throw ProviderError.api(Self.emptyReplyMessage) }
                node.pathSummary = paragraph
            } catch {
                self.summaryErrors[node.id] = KitStrings.describe(error)
            }
            try? self.context.save()
        }
    }

    /// Replaces the locally derived title (never one the user typed) after the first reply.
    private func autoTitle(_ conversation: Conversation, after reply: MessageNode, with aux: AuxModel) {
        guard let parentID = reply.parentID, let first = nodes(of: conversation)[parentID], first.parentID == nil
        else { return }
        // Only while the title is still the placeholder or the one derived locally (never one the user typed).
        func isAutomatic() -> Bool {
            conversation.title == Conversation.untitled || conversation.title == Prompts.localTitle(from: first.text)
                || conversation.title == Prompts.localTitle(from: displayText(first))
        }
        guard isAutomatic() else { return }
        track { [weak self] in
            guard let self else { return }
            if let raw = try? await self.runAux(Prompts.title(firstRequest: self.displayText(first), firstReply: reply.text), with: aux,
                                                   for: conversation) {
                let title = Prompts.cleanLine(raw)
                // Only if the user hasn't renamed it meanwhile.
                if !title.isEmpty, isAutomatic() {
                    conversation.title = String(title.prefix(20))
                }
            }
        }
    }

    /// Next-step ideas for the composer: never saved, tied to the head they were made for.
    struct Suggestions: Equatable {
        var nodeID: UUID
        var items: [String] = []
        var loading = true
    }

    private(set) var suggestions: [UUID: Suggestions] = [:]

    func refreshSuggestions(_ conversation: Conversation, with chosen: AuxModel? = nil) {
        guard let aux = chosen ?? auxModel() else { return }
        let path = visiblePath(of: conversation)
        guard let head = path.last, !head.text.isEmpty else { return }
        let conversationID = conversation.id
        suggestions[conversationID] = Suggestions(nodeID: head.id)
        let recent = path.map { ChatMessage(role: $0.role, text: displayText($0)) }
        track { [weak self] in
            guard let self else { return }
            let items = (try? await self.runAux(Prompts.suggestions(recent: recent), with: aux, for: conversation)).map { Prompts.parseSuggestions($0) } ?? []
            // Drop the result if the user moved on in the meantime.
            guard self.suggestions[conversationID]?.nodeID == head.id else { return }
            self.suggestions[conversationID] = items.isEmpty ? nil : Suggestions(nodeID: head.id, items: items, loading: false)
        }
    }

    func clearSuggestions(_ conversation: Conversation) {
        suggestions[conversation.id] = nil
    }

    // MARK: - Context compression

    /// What a request is built from: the deepest checkpoint's summary (if any), then the original
    /// messages after it. `includeLast`: may the last node itself be the checkpoint (compression
    /// requests); a reply's request always sends its user message verbatim.
    struct RequestContext {
        var messages: [ChatMessage]
        var checkpoint: MessageNode?
        var rawCount: Int
        /// Asset versions the request carries, in order (docs/asset-design.md).
        var assets: [AssetExpansion.Introduced] = []
        /// Assets placed ahead of the story so far (introduced before the checkpoint).
        var assetPreamble: String?
    }

    /// Referenced assets are expanded where they first appear; with a checkpoint, the ones referenced
    /// before it go verbatim ahead of the story so far instead of into the summary.
    func requestContext(_ path: [MessageNode], includeLast: Bool) -> RequestContext {
        let limit = includeLast ? path.count : max(path.count - 1, 0)
        let checkpointIndex = path[..<limit].lastIndex(where: \.isCheckpoint)
        func chat(_ nodes: ArraySlice<MessageNode>) -> [ChatMessage] {
            nodes.filter { $0.errorMessage == nil || !$0.text.isEmpty }.map { ChatMessage(role: $0.role, text: $0.text) }
        }
        let before = checkpointIndex.map { chat(path[...$0]) } ?? []
        let raw = chat(path[((checkpointIndex ?? -1) + 1)...])
        let expanded = AssetExpansion.expand(before: before, after: raw) { assetSnapshot($0) }
        var messages: [ChatMessage] = []
        let checkpoint = checkpointIndex.map { path[$0] }
        if let summary = checkpoint?.contextSummary {
            let story = Prompts.storySoFar(summary)
            messages.append(ChatMessage(role: .user, text: expanded.preamble.map { $0 + "\n\n" + story } ?? story))
        }
        return RequestContext(messages: messages + expanded.messages, checkpoint: checkpoint, rawCount: raw.count,
                              assets: expanded.introduced, assetPreamble: expanded.preamble)
    }

    /// The checkpoint the next request from the current head would start from.
    func activeCheckpoint(of conversation: Conversation) -> MessageNode? {
        visiblePath(of: conversation).last(where: \.isCheckpoint)
    }

    /// Conversations with a compression request in flight, and the last failure per conversation.
    var compressing: Set<UUID> = []
    private(set) var compressionErrors: [UUID: String] = [:]

    /// The token limit compression aims to stay under: the budget, or the model's window if smaller.
    func contextLimit(for conversation: Conversation) -> Int {
        let budget = CompressionSettings(defaults: defaults).budget
        let window = priceLookup(conversation.resolvedModel(provider(for: conversation)))?.contextWindow ?? Int.max
        return min(budget, window)
    }

    /// Summarises everything up to and including `node` into a checkpoint on `node`. The request
    /// repeats the conversation as it is sent (so the prefix comes from the prompt cache) and asks
    /// the conversation's own model for the summary.
    func compress(upTo node: MessageNode) {
        guard let conversation = node.conversation, !compressing.contains(conversation.id) else { return }
        guard let config = provider(for: conversation) else {
            compressionErrors[conversation.id] = String(localized: "还没有配置服务商")
            return
        }
        let headPath = visiblePath(of: conversation)
        // Through the head when the node is on the current path (cache reuse), else through the node.
        let path = headPath.contains { $0.id == node.id } ? headPath : self.path(to: node.id, in: conversation)
        guard let index = path.firstIndex(where: { $0.id == node.id }) else { return }
        if let current = path.lastIndex(where: \.isCheckpoint), current > index { return }

        let model = conversation.resolvedModel(config)
        let request = compressionRequest(conversation, path: path, through: index, config: config)
        let llm = makeProvider(config)
        compressing.insert(conversation.id)
        compressionErrors[conversation.id] = nil

        track { [weak self] in
            guard let self else { return }
            defer { self.compressing.remove(conversation.id) }
            do {
                let result = try await self.collect(llm.stream(request))
                if let price = self.priceLookup(model) { conversation.compressionCost += price.cost(result.usage) }
                let summary = Prompts.cleanParagraph(result.text)
                guard !summary.isEmpty else { throw ProviderError.api(String(localized: "模型没有返回前情提要")) }

                node.contextSummary = summary
                node.contextSummaryDate = .now
                self.revision += 1
            } catch {
                self.compressionErrors[conversation.id] = KitStrings.describe(error)
            }
            try? self.context.save()
        }
    }

    /// The request that summarises `path[...index]`: the conversation as it is sent (so the prefix comes
    /// from the prompt cache), then the compression instruction, for the conversation's own model.
    func compressionRequest(_ conversation: Conversation, path: [MessageNode], through index: Int,
                            config: ProviderConfig) -> ChatRequest {
        let model = conversation.resolvedModel(config)
        let context = requestContext(path, includeLast: true)
        let delivered = WritingPrompt.apply(assembledPrompt(for: conversation, kind: config.kind, model: model),
                                            to: context.messages)
        let keepFrom = index + 1 < path.count ? displayText(path[index + 1]) : nil
        return ChatRequest(
            model: model, system: delivered.system,
            messages: delivered.messages + [ChatMessage(role: .user, text: Prompts.compression(keepFrom: keepFrom, hasAssets: !context.assets.isEmpty))],
            maxTokens: 8_000, effort: config.kind.supportsEffort ? .low : nil)
    }

    /// Removes a checkpoint: later requests send the original messages again.
    func removeCompression(_ node: MessageNode) {
        node.contextSummary = nil
        node.contextSummaryDate = nil
        revision += 1
        try? context.save()
    }

    /// After a reply: if the context it used is past 80% of the limit, compress so the newest ~30%
    /// stays verbatim. Big steps, rarely: every compression invalidates the prompt cache once.
    private func autoCompressIfNeeded(after reply: MessageNode) {
        guard CompressionSettings(defaults: defaults).auto, let conversation = reply.conversation else { return }
        let limit = contextLimit(for: conversation)
        guard Double(reply.contextTokens) >= Double(limit) * CompressionSettings.triggerRatio else { return }
        let path = visiblePath(of: conversation)
        guard let end = path.firstIndex(where: { $0.id == reply.id }) else { return }
        let current = path[...end].lastIndex(where: \.isCheckpoint) ?? -1

        // Walk back from the newest message until the kept tail is big enough.
        let keep = Int(Double(limit) * CompressionSettings.keepRatio)
        var tail = 0
        var cut = end
        for index in stride(from: end, to: current, by: -1) {
            tail += estimatedTokens(path[index])
            if tail >= keep { cut = index - 1; break }
        }
        // The kept tail starts with the author's message.
        while cut > current, path[cut].role != .assistant { cut -= 1 }
        if cut <= current { cut = end }
        guard cut > current else { return }
        compress(upTo: path[cut])
    }

    private func estimatedTokens(_ node: MessageNode) -> Int {
        node.role == .assistant && node.outputTokens > 0 ? node.outputTokens : TokenEstimate.tokens(node.text)
    }

    /// How full the next request will be. Parts are estimated from text and, when the head reply
    /// reported real usage for the same starting point, scaled to match it.
    struct ContextUsage {
        var system = 0
        var summary = 0
        var raw = 0
        var rawCount = 0
        var limit = 0
        var checkpoint: MessageNode?
        /// Real count reported for the head reply (input + cache + output), when comparable.
        var measured: Int?
        var total: Int { system + summary + raw }
    }

    func contextUsage(of conversation: Conversation) -> ContextUsage {
        let path = visiblePath(of: conversation)
        let context = requestContext(path, includeLast: true)
        var usage = ContextUsage(limit: contextLimit(for: conversation), checkpoint: context.checkpoint)
        usage.system = TokenEstimate.tokens(assembledPrompt(for: conversation).text ?? "")
        usage.summary = context.checkpoint?.contextSummary.map { TokenEstimate.tokens(Prompts.storySoFar($0)) } ?? 0
        usage.summary += context.assetPreamble.map(TokenEstimate.tokens) ?? 0
        let checkpointIndex = context.checkpoint.flatMap { cp in path.firstIndex { $0.id == cp.id } } ?? -1
        usage.raw = path[(checkpointIndex + 1)...].reduce(0) { $0 + estimatedTokens($1) }
        // Assets expanded in the messages after the checkpoint (`estimatedTokens` only counts what was typed).
        usage.raw += context.assets.filter { !$0.beforeCheckpoint && $0.parentID == nil }
            .reduce(0) { $0 + TokenEstimate.tokens($1.expanded) }
        usage.rawCount = context.rawCount
        if let head = path.last, head.role == .assistant, head.contextRawCount >= 0,
           head.contextCheckpointID == context.checkpoint?.id {
            let measured = head.contextTokens
            if measured > 0, usage.total > 0 {
                usage.measured = measured
                let scale = Double(measured) / Double(usage.total)
                usage.system = Int(Double(usage.system) * scale)
                usage.summary = Int(Double(usage.summary) * scale)
                usage.raw = measured - usage.system - usage.summary
            }
        }
        return usage
    }

    // MARK: - Helpers

    private func touch(_ conversation: Conversation) {
        conversation.updatedAt = .now
        conversation.project?.updatedAt = .now
    }
}
