import Foundation
import InkstoneKit
import SwiftData

/// Frozen copy of the V7 models (stored properties only). Never edit: SwiftData uses it to recognise
/// stores written by V7 and migrate them. The live models are the top-level classes (latest schema).
enum SchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Project.self, Chapter.self, Asset.self, Conversation.self, MessageNode.self, ProviderConfig.self,
         ManuscriptBlock.self, BlockVersion.self, ManuscriptEvent.self]
    }

    @Model
    final class Project {
        var id: UUID = UUID()
        var name: String = ""
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var sortIndex: Double = 0
        @Relationship(deleteRule: .cascade, inverse: \SchemaV7.Conversation.project)
        var conversations: [SchemaV7.Conversation]? = []
        @Relationship(deleteRule: .cascade, inverse: \SchemaV7.Chapter.project)
        var chapters: [SchemaV7.Chapter]? = []
        @Relationship(inverse: \SchemaV7.Asset.projects)
        var assets: [SchemaV7.Asset]? = []
        var stylePrompt: String = ""
        var deletedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \SchemaV7.ManuscriptBlock.project)
        var manuscriptBlocks: [SchemaV7.ManuscriptBlock]? = []
        @Relationship(deleteRule: .cascade, inverse: \SchemaV7.ManuscriptEvent.project)
        var manuscriptEvents: [SchemaV7.ManuscriptEvent]? = []
        var manuscriptSummary: String?
        var manuscriptSummaryDate: Date?
        var manuscriptChangedAt: Date?
        var manuscriptAuxCost: Double = 0
        init() {}
    }

    @Model
    final class Chapter {
        var id: UUID = UUID()
        var title: String = ""
        var body: String = ""
        var sortIndex: Double = 0
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var project: SchemaV7.Project?
        init() {}
    }

    @Model
    final class Asset {
        var id: UUID = UUID()
        var kindRaw: String = "note"
        var name: String = ""
        var body: String = ""
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var projects: [SchemaV7.Project]? = []
        init() {}
    }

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
        var project: SchemaV7.Project?
        var deletedAt: Date?
        var auxCost: Double = 0
        var compressionCost: Double = 0
        @Relationship(deleteRule: .cascade, inverse: \SchemaV7.MessageNode.conversation)
        var nodes: [SchemaV7.MessageNode]? = []
        init() {}
    }

    @Model
    final class MessageNode {
        var id: UUID = UUID()
        var roleRaw: String = "user"
        var text: String = ""
        var thinking: String = ""
        var createdAt: Date = Date()
        var parentID: UUID?
        var selectedChildID: UUID?
        var providerName: String?
        var model: String?
        var inputTokens: Int = 0
        var outputTokens: Int = 0
        var cacheReadTokens: Int = 0
        var cacheWriteTokens: Int = 0
        var stopReason: String?
        var errorMessage: String?
        var systemPromptUsed: String?
        var effortUsed: String?
        var durationSeconds: Double = 0
        var firstTokenSeconds: Double = 0
        var pathSummary: String?
        var contextSummary: String?
        var contextSummaryDate: Date?
        var contextCheckpointID: UUID?
        var contextRawCount: Int = -1
        var label: String?
        var summary: String?
        var isStarred: Bool = false
        var conversation: SchemaV7.Conversation?
        init() {}
    }

    @Model
    final class ProviderConfig {
        var id: UUID = UUID()
        var name: String = ""
        var kindRaw: String = "anthropic"
        var baseURL: String = ""
        var defaultModel: String = ""
        var modelsRaw: String = ""
        var sortIndex: Double = 0
        var createdAt: Date = Date()
        init() {}
    }

    @Model
    final class ManuscriptBlock {
        var id: UUID = UUID()
        var sortIndex: Double = 0
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isStructure: Bool = false
        var deletedAt: Date?
        var sourceNodeID: UUID?
        var sourceConversationID: UUID?
        var sourceConversationTitle: String = ""
        var sourceModel: String = ""
        var sourceDate: Date?
        var selectedVersionID: UUID?
        var project: SchemaV7.Project?
        @Relationship(deleteRule: .cascade, inverse: \SchemaV7.BlockVersion.block)
        var versions: [SchemaV7.BlockVersion]? = []
        init() {}
    }

    @Model
    final class BlockVersion {
        var id: UUID = UUID()
        var text: String = ""
        var createdAt: Date = Date()
        var block: SchemaV7.ManuscriptBlock?
        init() {}
    }

    @Model
    final class ManuscriptEvent {
        var id: UUID = UUID()
        var date: Date = Date()
        var kindRaw: String = "write"
        var blockID: UUID?
        var preview: String = ""
        var note: String = ""
        var project: SchemaV7.Project?
        init() {}
    }
}
