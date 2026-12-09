import Foundation
import InkstoneKit
import SwiftData

/// `@对话标题`: referencing another conversation of the same project (docs/asset-design.md). What gets
/// referenced is a snapshot of that conversation as compression leaves it, the assets it referenced
/// followed by its story so far, saved in the library as a read-only asset 「前情：…」. The snapshot
/// is made when the message is sent, and reused while the conversation has nothing new.
extension ChatEngine {
    /// Something an `@` in the composer can name.
    enum Mention: Identifiable {
        case asset(Asset)
        case conversation(Conversation)

        var id: UUID {
            switch self {
            case let .asset(asset): asset.id
            case let .conversation(conversation): conversation.id
            }
        }

        var name: String {
            switch self {
            case let .asset(asset): asset.name
            case let .conversation(conversation): conversation.displayTitle
            }
        }
    }

    /// What a draft will reference once sent.
    enum PendingReference: Identifiable {
        /// An asset version (pinned now, as sending would).
        case version(UUID)
        /// A conversation: its snapshot is reused when it is still current, else made when sending.
        case conversation(Conversation, current: AssetVersion?)

        var id: UUID {
            switch self {
            case let .version(id): id
            case let .conversation(conversation, _): conversation.id
            }
        }
    }

    // MARK: Reading

    /// The other conversations of the same project that have something to reference.
    func referenceableConversations(from conversation: Conversation) -> [Conversation] {
        (conversation.project?.sortedConversations ?? []).filter { other in
            other.id != conversation.id && !(other.nodes ?? []).isEmpty
        }
    }

    /// What the `@…` being typed could mean: assets, then conversations; names starting with it first.
    func mentionCompletions(for typed: String, in conversation: Conversation) -> [Mention] {
        let mentions = referenceableAssets().map(Mention.asset)
            + referenceableConversations(from: conversation).map(Mention.conversation)
        guard !typed.isEmpty else { return mentions }
        let matching = mentions.filter { $0.name.localizedCaseInsensitiveContains(typed) }
        return matching.filter { $0.name.hasPrefix(typed) } + matching.filter { !$0.name.hasPrefix(typed) }
    }

    /// The library asset holding a conversation's snapshots.
    func snapshotAsset(of source: Conversation) -> Asset? {
        let id = source.id
        return try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.sourceConversationID == id })).first
    }

    /// The conversation a snapshot asset was made from.
    func sourceConversation(of asset: Asset) -> Conversation? {
        guard let id = asset.sourceConversationID else { return nil }
        return try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.id == id })).first
    }

    /// The newest snapshot, if the conversation has had nothing new since it was made.
    func currentSnapshot(of source: Conversation) -> AssetVersion? {
        guard let version = snapshotAsset(of: source)?.currentVersion,
              let head = visiblePath(of: source).last, version.sourceNodeID == head.id else { return nil }
        return version
    }

    /// The names an `@` in a draft of this conversation can reference (for showing references as such).
    func mentionNames(in conversation: Conversation) -> [String] {
        mentionCandidates(in: conversation).map(\.name)
    }

    /// Asset names and conversation titles, for matching `@…` (a conversation is keyed by its own id
    /// until its snapshot exists). An asset wins over a conversation with the same title.
    private func mentionCandidates(in conversation: Conversation) -> [AssetMarkers.Candidate] {
        let assets = libraryAssets().compactMap { asset -> AssetMarkers.Candidate? in
            asset.currentVersion.map { AssetMarkers.Candidate(name: asset.name, versionID: $0.id) }
        }
        let names = Set(assets.map(\.name))
        let conversations = referenceableConversations(from: conversation)
            .filter { !names.contains($0.displayTitle) }
            .map { AssetMarkers.Candidate(name: $0.displayTitle, versionID: $0.id) }
        return assets + conversations
    }

    /// What a draft would reference if sent now, in order, without repeats.
    func pendingReferences(in text: String, from conversation: Conversation) -> [PendingReference] {
        guard text.contains("@") else { return [] }
        let conversations = Dictionary(referenceableConversations(from: conversation).map { ($0.id, $0) },
                                       uniquingKeysWith: { a, _ in a })
        var seen: Set<UUID> = []
        return AssetMarkers.references(in: AssetMarkers.resolve(text, candidates: mentionCandidates(in: conversation)))
            .filter { seen.insert($0).inserted }
            .map { id in
                if let source = conversations[id] { .conversation(source, current: currentSnapshot(of: source)) } else { .version(id) }
            }
    }

    /// The conversations a draft mentions.
    func mentionedConversations(in text: String, from conversation: Conversation) -> [Conversation] {
        pendingReferences(in: text, from: conversation).compactMap {
            if case let .conversation(source, _) = $0 { source } else { nil }
        }
    }

    // MARK: Sending

    /// Sends the conversation's draft (`drafts`). A draft that mentions conversations first waits for
    /// their snapshots (`preparingSends`) and stays in the box until it is sent; a failure is kept in
    /// `sendErrors` and sends nothing.
    func sendDraft(in conversation: Conversation) {
        let id = conversation.id
        let text = drafts[id] ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, preparingSends[id] == nil else { return }
        sendErrors[id] = nil
        let sources = mentionedConversations(in: text, from: conversation)
        guard !sources.isEmpty else {
            drafts[id] = nil
            send(text, in: conversation)
            return
        }
        preparingSends[id] = sources.filter { currentSnapshot(of: $0) == nil }.map(\.displayTitle)
        track { [weak self] in
            guard let self else { return }
            defer { self.preparingSends[id] = nil }
            do {
                try await self.sendWithConversationReferences(text, in: conversation)
                // Unless the author already started on something else.
                if self.drafts[id] == text { self.drafts[id] = nil }
            } catch {
                self.sendErrors[id] = KitStrings.describe(error)
            }
        }
    }

    /// Sends a draft that mentions conversations: makes (or reuses) each one's snapshot first, then
    /// sends with every mention pinned. Nothing is sent if a snapshot fails.
    func sendWithConversationReferences(_ text: String, in conversation: Conversation) async throws {
        let sources = mentionedConversations(in: text, from: conversation)
        var snapshots: [UUID: UUID] = [:]
        for source in sources {
            snapshots[source.id] = try await conversationSnapshot(of: source).id
        }
        let resolved = AssetMarkers.resolve(text, candidates: mentionCandidates(in: conversation))
        let pinned = AssetMarkers.replacing(resolved) { AssetMarkers.marker(snapshots[$0] ?? $0) }
        send(pinned, in: conversation)
    }

    /// The conversation's snapshot as of its current head: the newest one if nothing changed since,
    /// else a new version, compressed by the conversation's own model (an existing checkpoint at the
    /// head is reused). The conversation itself is not changed.
    func conversationSnapshot(of source: Conversation) async throws -> AssetVersion {
        let path = visiblePath(of: source)
        guard let head = path.last else { throw SnapshotError.empty(source.displayTitle) }
        if let current = currentSnapshot(of: source) {
            // Restoring may retitle it (a new version of the same snapshot): pin what it is called now.
            if let asset = current.asset, asset.deletedAt != nil { restore(asset); return asset.currentVersion ?? current }
            return current
        }
        guard !compressing.contains(source.id) else { throw SnapshotError.busy(source.displayTitle) }

        let summary: String
        if let existing = head.contextSummary {
            summary = existing
        } else {
            guard let config = provider(for: source) else { throw SnapshotError.noProvider(source.displayTitle) }
            let model = source.resolvedModel(config)
            let request = compressionRequest(source, path: path, through: path.count - 1, config: config)
            compressing.insert(source.id)
            defer { compressing.remove(source.id) }
            let result = try await collect(makeProvider(config).stream(request))
            if let price = priceLookup(model) { source.compressionCost += price.cost(result.usage) }
            summary = Prompts.cleanParagraph(result.text)
            guard !summary.isEmpty else { throw ProviderError.api(String(localized: "模型没有返回前情提要")) }
        }

        let references = requestContext(path, includeLast: true).assets.filter { $0.parentID == nil }.map(\.versionID)
        let text = Prompts.conversationSnapshot(references: references, summary: summary)
        let wanted = String(localized: "前情：\(source.displayTitle)")
        let asset: Asset
        if let existing = snapshotAsset(of: source) {
            asset = existing
            asset.deletedAt = nil
        } else {
            asset = Asset(name: availableAssetTitle(wanted))
            asset.sourceConversationID = source.id
            context.insert(asset)
        }
        asset.name = availableAssetTitle(wanted, except: asset)
        asset.updatedAt = .now
        let version = AssetVersion(number: (asset.currentVersion?.number ?? 0) + 1, title: asset.name, text: text, asset: asset)
        version.sourceNodeID = head.id
        context.insert(version)
        revision += 1
        try? context.save()
        return version
    }

    enum SnapshotError: LocalizedError {
        case empty(String)
        case busy(String)
        case noProvider(String)

        var errorDescription: String? {
            switch self {
            case let .empty(title): String(localized: "对话「\(title)」还是空的，没有可以引用的内容。")
            case let .busy(title): String(localized: "对话「\(title)」正在压缩，等它完成再发送。")
            case let .noProvider(title): String(localized: "对话「\(title)」还没有配置服务商，没法压缩它。")
            }
        }
    }
}
