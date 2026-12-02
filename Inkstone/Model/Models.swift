import Foundation
import InkstoneKit
import SwiftData

// All models follow CloudKit's SwiftData rules so iCloud sync can be switched on later:
// every attribute has a default, every relationship is optional, nothing is @Attribute(.unique).

/// A writing project (a book, a series, a screenplay…). Holds chapters and conversations.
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

    init(name: String) {
        self.name = name
    }

    /// Conversations not in the trash, newest first.
    var sortedConversations: [Conversation] {
        (conversations ?? []).filter { $0.deletedAt == nil }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

/// A manuscript chapter inside a project. (Editor UI lands in a later iteration.)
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

enum AssetKind: String, CaseIterable, Codable {
    case character, place, setting, note
}

/// Cross-project library material: characters, places, world-building, notes.
@Model
final class Asset {
    var id: UUID = UUID()
    var kindRaw: String = AssetKind.note.rawValue
    var name: String = ""
    var body: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var projects: [Project]? = []

    var kind: AssetKind {
        get { AssetKind(rawValue: kindRaw) ?? .note }
        set { kindRaw = newValue.rawValue }
    }

    init(kind: AssetKind, name: String) {
        self.kindRaw = kind.rawValue
        self.name = name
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
    static let untitled = "新对话"

    /// The model a request from this conversation uses: its own choice, else the provider's default.
    func resolvedModel(_ provider: ProviderConfig?) -> String {
        model.isEmpty ? (provider?.defaultModel ?? "") : model
    }
}

extension MessageNode {
    /// `providerName` of a reply the author wrote by hand (edited, not generated).
    static let manualEdit = "手动编辑"

    var isManualEdit: Bool { providerName == Self.manualEdit }

    /// A compression checkpoint: requests send `contextSummary` instead of everything up to here.
    var isCheckpoint: Bool { contextSummary?.isEmpty == false }

    /// Cut off by the output length limit (each provider names it differently).
    var isTruncated: Bool { ["max_tokens", "length", "MAX_TOKENS"].contains(stopReason ?? "") }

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
}

// MARK: - Schema versions

/// Every change to the models gets a new schema version. To change the models later:
/// 1. copy the current stored properties into a frozen `SchemaVn` file (see SchemaV1.swift),
/// 2. bump `SchemaLatest` to a new version listing the top-level classes,
/// 3. add a migration stage to `InkstoneMigrationPlan`.
/// The store is backed up automatically before a new version first opens it (see `StoreBackup`).
enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Project.self, Chapter.self, Asset.self, Conversation.self, MessageNode.self, ProviderConfig.self]
    }
}

typealias SchemaLatest = SchemaV6

enum InkstoneMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self] }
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
        ]
    }
}
