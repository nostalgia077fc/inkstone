import Foundation
import InkstoneKit
import SwiftData

// All models follow CloudKit's SwiftData rules so iCloud sync can be switched on later:
// every attribute has a default, every relationship is optional, nothing is @Attribute(.unique).

/// A writing project (a book, a series, a screenplay…). Holds one manuscript (its blocks) and
/// any number of flat conversations.
@Model
final class Project {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var sortIndex: Double = 0

    @Relationship(deleteRule: .cascade, inverse: \Conversation.project)
    var conversations: [Conversation]? = []

    @Relationship(deleteRule: .cascade, inverse: \Chapter.project)
    var chapters: [Chapter]? = []

    /// Library assets this project references (many-to-many).
    @Relationship(inverse: \Asset.projects)
    var assets: [Asset]? = []

    /// Project-level style notes (POV, tense, tone…) sent with every conversation in the project.
    var stylePrompt: String = ""
    /// In the trash since this date (V4). Conversations inside come back with the project.
    var deletedAt: Date?

    /// The manuscript (V7): its blocks and its operation log. One manuscript per project.
    @Relationship(deleteRule: .cascade, inverse: \ManuscriptBlock.project)
    var manuscriptBlocks: [ManuscriptBlock]? = []
    @Relationship(deleteRule: .cascade, inverse: \ManuscriptEvent.project)
    var manuscriptEvents: [ManuscriptEvent]? = []
    /// Auxiliary-model summary of the whole manuscript, shown above it (V7).
    var manuscriptSummary: String?
    var manuscriptSummaryDate: Date?
    /// Last change to the manuscript itself (conversation activity also moves `updatedAt`).
    var manuscriptChangedAt: Date?
    /// Estimated spend (USD) on manuscript summaries (V7).
    var manuscriptAuxCost: Double = 0

    init(name: String) {
        self.name = name
    }

    /// Conversations not in the trash, newest first.
    var sortedConversations: [Conversation] {
        (conversations ?? []).filter { $0.deletedAt == nil }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

/// Unused since V3. The manuscript is made of `ManuscriptBlock`s instead (see docs/manuscript-design.md);
/// kept so existing stores keep opening.
@Model
final class Chapter {
    var id: UUID = UUID()
    var title: String = ""
    var body: String = ""
    var sortIndex: Double = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var project: Project?

    init(title: String, project: Project?) {
        self.title = title
        self.project = project
    }
}

/// One block of a project's manuscript: a reply collected from a conversation, or text the author wrote.
/// Blocks never merge or move. Editing adds a `BlockVersion`; the first version (the collected
/// original) and the source never change.
@Model
final class ManuscriptBlock {
    var id: UUID = UUID()
    var sortIndex: Double = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// Starred: a structure marker. The block is a heading boundary and appears in the table of contents.
    var isStructure: Bool = false
    /// Removed from the manuscript (for a collected block: the reference to the reply is withdrawn).
    var deletedAt: Date?
    /// Source snapshot, taken when the reply was collected. All nil / empty for text the author wrote.
    var sourceNodeID: UUID?
    var sourceConversationID: UUID?
    var sourceConversationTitle: String = ""
    var sourceModel: String = ""
    var sourceDate: Date?
    /// The version shown (nil = the newest).
    var selectedVersionID: UUID?
    var project: Project?

    @Relationship(deleteRule: .cascade, inverse: \BlockVersion.block)
    var versions: [BlockVersion]? = []

    init(project: Project?) {
        self.project = project
    }
}

/// One version of a block's text. The oldest is the original.
@Model
final class BlockVersion {
    var id: UUID = UUID()
    var text: String = ""
    var createdAt: Date = Date()
    var block: ManuscriptBlock?

    init(text: String, block: ManuscriptBlock) {
        self.text = text
        self.block = block
    }
}

enum ManuscriptEventKind: String, CaseIterable {
    case collect, write, edit, delete, mark, unmark, milestone
}

/// The manuscript's operation log. Append-only.
@Model
final class ManuscriptEvent {
    var id: UUID = UUID()
    var date: Date = Date()
    var kindRaw: String = "write"
    var blockID: UUID?
    /// First words of the block at the time, so the entry still reads after later edits.
    var preview: String = ""
    /// Milestone note (⌘S).
    var note: String = ""
    var project: Project?

    init(kind: ManuscriptEventKind, project: Project) {
        self.kindRaw = kind.rawValue
        self.project = project
    }

    var kind: ManuscriptEventKind { ManuscriptEventKind(rawValue: kindRaw) ?? .write }
}

/// Unused since V8 (assets have no fixed kinds; authors title them as they like). Kept so `kindRaw`
/// keeps its stored default.
enum AssetKind: String, CaseIterable, Codable {
    case character, place, setting, note
}

/// A library asset: one document of any length (a character, a place, world-building, notes…),
/// shared by every project. Its text lives in versions; a reference in a message pins one version
/// (see docs/asset-design.md).
@Model
final class Asset {
    var id: UUID = UUID()
    var kindRaw: String = AssetKind.note.rawValue
    /// The current title (the newest version's).
    var name: String = ""
    /// The text before V8, when assets had no versions. Moved into the first version on launch.
    var body: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// Unused since V8: the library is shared by all projects.
    var projects: [Project]? = []
    /// In the trash since this date (V8).
    var deletedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \AssetVersion.asset)
    var versions: [AssetVersion]? = []
    /// For a conversation snapshot (「前情：…」, V9): the conversation it was made from. Such an asset
    /// is read-only; a new @ of the conversation adds its versions.
    var sourceConversationID: UUID?

    init(name: String) {
        self.name = name
    }

    /// Versions, oldest first.
    var sortedVersions: [AssetVersion] {
        (versions ?? []).sorted { $0.number < $1.number }
    }

    var currentVersion: AssetVersion? {
        (versions ?? []).max { $0.number < $1.number }
    }
}

/// One saved version of an asset (V8). Never changes once saved: references point at it.
@Model
final class AssetVersion {
    var id: UUID = UUID()
    /// 1, 2, 3… in the order saved.
    var number: Int = 1
    var title: String = ""
    var text: String = ""
    var createdAt: Date = Date()
    var asset: Asset?
    /// For a conversation snapshot (V9): the message the snapshot was compressed up to.
    var sourceNodeID: UUID?

    init(number: Int, title: String, text: String, asset: Asset) {
        self.number = number
        self.title = title
        self.text = text
        self.asset = asset
    }
}

/// A branching conversation. `headID` is the node the user is currently "at";
/// the visible transcript is the root→head path.
@Model
final class Conversation {
    var id: UUID = UUID()
    var title: String = "新对话"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var systemPrompt: String = ""
    var providerID: UUID?
    var model: String = ""
    var effortRaw: String?
    var headID: UUID?
    var project: Project?
    /// In the trash since this date (V4).
    var deletedAt: Date?
    /// Estimated spend (USD) on auxiliary requests (summaries, titles, suggestions) and on context
    /// compression (V6). Priced when they ran; replies are priced from their own token counts.
    var auxCost: Double = 0
    var compressionCost: Double = 0

    @Relationship(deleteRule: .cascade, inverse: \MessageNode.conversation)
    var nodes: [MessageNode]? = []

    init(project: Project?, providerID: UUID?, model: String) {
        self.project = project
        self.providerID = providerID
        self.model = model
    }

    var effort: ReasoningEffort? {
        get { effortRaw.flatMap(ReasoningEffort.init(rawValue:)) }
        set { effortRaw = newValue?.rawValue }
    }
}

/// One message in the tree. Parent links are stored as IDs (simpler and sync-friendly).
@Model
final class MessageNode {
    var id: UUID = UUID()
    var roleRaw: String = ChatRole.user.rawValue
    var text: String = ""
    var thinking: String = ""
    var createdAt: Date = Date()
    var parentID: UUID?
    /// Remembers which child branch the user last viewed, so switching back restores it.
    var selectedChildID: UUID?

    var providerName: String?
    var model: String?
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheReadTokens: Int = 0
    /// Prompt-cache writes (V5), billed above the normal input price by Anthropic.
    var cacheWriteTokens: Int = 0
    var stopReason: String?
    var errorMessage: String?

    /// The full system prompt this reply was generated with (nil for replies made before it was recorded).
    var systemPromptUsed: String?
    /// Generation parameters and timing (V2). 0 / nil = not recorded.
    var effortUsed: String?
    var durationSeconds: Double = 0
    var firstTokenSeconds: Double = 0
    /// Path summary (V3): where the story / discussion stands from the root up to this node.
    /// (`summary` is the node summary: one line about this message alone.)
    var pathSummary: String?
    /// Context compression (V6). On a checkpoint node: the "story so far" that replaces the original
    /// messages from the root up to and including this node when later requests are sent.
    var contextSummary: String?
    var contextSummaryDate: Date?
    /// On a reply: which checkpoint its request started from (nil = from the root) and how many
    /// original messages followed it. -1 = not recorded (older replies).
    var contextCheckpointID: UUID?
    var contextRawCount: Int = -1

    /// Branch metadata: a user-given label, an AI summary, and a star.
    var label: String?
    var summary: String?
    var isStarred: Bool = false

    var conversation: Conversation?

    init(role: ChatRole, text: String, parentID: UUID?, conversation: Conversation) {
        self.roleRaw = role.rawValue
        self.text = text
        self.parentID = parentID
        self.conversation = conversation
    }

    var role: ChatRole { ChatRole(rawValue: roleRaw) ?? .user }

    var treeInfo: TreeNodeInfo {
        TreeNodeInfo(id: id, parentID: parentID, createdAt: createdAt, selectedChildID: selectedChildID)
    }
}

// MARK: - Derived facts (not stored)

extension Conversation {
    /// Matches the stored default of `title` (kept as a literal there: model defaults are part of the schema).
    /// Stored data, kept in Chinese whatever the UI language; show titles through `displayTitle`.
    static let untitled = "新对话"

    /// The title as shown in the UI: the untitled marker is translated.
    var displayTitle: String { title == Self.untitled ? String(localized: "新对话") : title }


    /// The model a request from this conversation uses: its own choice, else the provider's default.
    func resolvedModel(_ provider: ProviderConfig?) -> String {
        model.isEmpty ? (provider?.defaultModel ?? "") : model
    }
}

extension MessageNode {
    /// `providerName` of a reply the author wrote by hand (edited, not generated).
    /// Stored data, kept in Chinese whatever the UI language; show it through `displaySource(_:)`.
    static let manualEdit = "手动编辑"

    /// A model name or the manual-edit marker, as shown in the UI.
    static func displaySource(_ source: String) -> String {
        source == manualEdit ? String(localized: "手动编辑") : source
    }


    var isManualEdit: Bool { providerName == Self.manualEdit }

    /// A compression checkpoint: requests send `contextSummary` instead of everything up to here.
    var isCheckpoint: Bool { contextSummary?.isEmpty == false }

    /// Cut off by the output length limit (each provider names it differently).
    var isTruncated: Bool { ["max_tokens", "length", "MAX_TOKENS"].contains(stopReason ?? "") }

    /// The one-line summary, if there is a real one. Before 0.4.4 a failed summary was stored in its
    /// place (「（摘要失败：…）」, or "(summary failed: …)" in English); that counts as none.
    var validSummary: String? {
        guard let summary, !summary.isEmpty,
              !summary.hasPrefix("（摘要失败："), !summary.hasPrefix("(summary failed: ") else { return nil }
        return summary
    }

    /// Stopped by the provider's content filters: OpenAI's `content_filter`, Gemini's finish reasons
    /// (`SAFETY`, `PROHIBITED_CONTENT`…) and blocked prompts (`blocked: …`).
    var isFiltered: Bool {
        guard let reason = stopReason else { return false }
        return reason.hasPrefix("blocked")
            || ["content_filter", "SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII", "RECITATION", "IMAGE_SAFETY"]
                .contains(reason)
    }

    var usage: TokenUsage {
        TokenUsage(input: inputTokens, output: outputTokens, cacheRead: cacheReadTokens, cacheWrite: cacheWriteTokens)
    }

    /// Everything the request and reply occupied in the context window.
    var contextTokens: Int { inputTokens + cacheReadTokens + cacheWriteTokens + outputTokens }
}

/// A configured API endpoint. The API key lives in the Keychain, keyed by `id`.
@Model
final class ProviderConfig {
    var id: UUID = UUID()
    var name: String = ""
    var kindRaw: String = ProviderKind.anthropic.rawValue
    var baseURL: String = ""
    var defaultModel: String = ""
    /// Newline-separated model IDs, fetched from the provider or typed in.
    var modelsRaw: String = ""
    var sortIndex: Double = 0
    var createdAt: Date = Date()

    init(kind: ProviderKind, name: String) {
        self.kindRaw = kind.rawValue
        self.name = name
        self.baseURL = kind.defaultBaseURL
        self.defaultModel = kind.suggestedModel
    }

    var kind: ProviderKind {
        get { ProviderKind(rawValue: kindRaw) ?? .anthropic }
        set { kindRaw = newValue.rawValue }
    }

    var models: [String] {
        get {
            var list = modelsRaw.split(whereSeparator: \.isNewline).map(String.init)
            if !defaultModel.isEmpty, !list.contains(defaultModel) { list.insert(defaultModel, at: 0) }
            return list
        }
        set { modelsRaw = newValue.joined(separator: "\n") }
    }

    var endpoint: ProviderEndpoint {
        ProviderEndpoint(kind: kind, baseURL: baseURL, apiKey: Keychain.apiKey(for: id) ?? "")
    }

    /// The provider to send requests with. If the saved key can't be read, every request fails with
    /// that reason instead of going out without a key (which the server answers with a bare 401).
    func makeProvider() -> any LLMProvider {
        if case let .failed(status) = Keychain.lookup(for: id) {
            return UnavailableProvider(error: APIKeyUnreadable(status: status))
        }
        return ProviderFactory.make(endpoint)
    }
}

struct APIKeyUnreadable: LocalizedError, Equatable {
    let status: OSStatus

    var errorDescription: String? {
        String(localized: "读不到钥匙串里的 API 密钥（错误 \(String(status))），请求没有发出。如果系统弹出钥匙串授权，请点「始终允许」；也可以在 设置 ▸ 服务商 里重新填写密钥。")
    }
}

/// Fails every request with one error.
struct UnavailableProvider: LLMProvider {
    let error: any Error & Sendable

    func stream(_ request: ChatRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { $0.finish(throwing: error) }
    }

    func listModels() async throws -> [String] { throw error }
}

// MARK: - Schema versions

/// Every change to the models gets a new schema version. To change the models later:
/// 1. copy the current stored properties into a frozen `SchemaVn` file (see SchemaV1.swift),
/// 2. bump `SchemaLatest` to a new version listing the top-level classes,
/// 3. add a migration stage to `InkstoneMigrationPlan`.
/// The store is backed up automatically before a new version first opens it (see `StoreBackup`).
enum SchemaV9: VersionedSchema {
    static let versionIdentifier = Schema.Version(9, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Project.self, Chapter.self, Asset.self, Conversation.self, MessageNode.self, ProviderConfig.self,
         ManuscriptBlock.self, BlockVersion.self, ManuscriptEvent.self, AssetVersion.self]
    }
}

typealias SchemaLatest = SchemaV9

enum InkstoneMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self, SchemaV7.self, SchemaV8.self, SchemaV9.self] }
    static var stages: [MigrationStage] {
        [
            // V2: per-reply generation stats (effort, duration, first-token time).
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            // V3: path summaries.
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            // V4: trash (deletedAt on projects and conversations).
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            // V5: cache-write token counts (for cost estimates).
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            // V6: context compression checkpoints; auxiliary / compression spend per conversation.
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
            // V7: the manuscript (blocks, block versions, operation log; summary and spend on the project).
            .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
            // V8: asset versions and asset trash (text before V8 moves into a first version on launch).
            .lightweight(fromVersion: SchemaV7.self, toVersion: SchemaV8.self),
            // V9: conversation snapshots (an asset's source conversation, a version's source message).
            .lightweight(fromVersion: SchemaV8.self, toVersion: SchemaV9.self),
        ]
    }
}
