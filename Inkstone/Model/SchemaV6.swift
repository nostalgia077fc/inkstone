import Foundation
import InkstoneKit
import SwiftData

/// Frozen copy of the V6 models (stored properties only). Never edit: SwiftData uses it to recognise
/// stores written by V6 and migrate them. The live models are the top-level classes (latest schema).
enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Project.self, Chapter.self, Asset.self, Conversation.self, MessageNode.self, ProviderConfig.self]
    }

    @Model
    final class Project {
        var id: UUID = UUID()
        var name: String = ""
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var sortIndex: Double = 0
        @Relationship(deleteRule: .cascade, inverse: \SchemaV6.Conversation.project)
        var conversations: [SchemaV6.Conversation]? = []
        @Relationship(deleteRule: .cascade, inverse: \SchemaV6.Chapter.project)
        var chapters: [SchemaV6.Chapter]? = []
        @Relationship(inverse: \SchemaV6.Asset.projects)
        var assets: [SchemaV6.Asset]? = []
        var stylePrompt: String = ""
        var deletedAt: Date?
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
        var project: SchemaV6.Project?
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
        var projects: [SchemaV6.Project]? = []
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
        var project: SchemaV6.Project?
        var deletedAt: Date?
        var auxCost: Double = 0
        var compressionCost: Double = 0
        @Relationship(deleteRule: .cascade, inverse: \SchemaV6.MessageNode.conversation)
        var nodes: [SchemaV6.MessageNode]? = []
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
        var conversation: SchemaV6.Conversation?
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
}
