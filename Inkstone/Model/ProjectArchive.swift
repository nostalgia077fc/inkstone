import Foundation

/// The contents of `project.json` in an exported project folder (see docs/export-design.md).
/// Every stored field of the project and what it holds, with UUIDs and texts exactly as stored.
/// Version 1 of the format; a newer version is refused on import.
struct ProjectArchive: Codable {
    static let formatName = "inkstone-project"
    static let currentVersion = 1

    var format: String = formatName
    var version: Int = currentVersion
    /// The data structure the export was made from, e.g. "9.0.0".
    var schemaVersion: String
    var appVersion: String
    var exportedAt: Date

    var project: ProjectRecord
    var conversations: [ConversationRecord]
    var manuscriptBlocks: [BlockRecord]
    var manuscriptEvents: [EventRecord]
    /// Assets the project references (directly or through other assets), with every version.
    var assets: [AssetRecord]
    /// Providers its conversations use. Never any API key.
    var providers: [ProviderRecord]
    var writingPrompt: WritingPromptRecord

    struct ProjectRecord: Codable {
        var id: UUID
        var name: String
        var createdAt: Date
        var updatedAt: Date
        var sortIndex: Double
        var stylePrompt: String
        var manuscriptSummary: String?
        var manuscriptSummaryDate: Date?
        var manuscriptChangedAt: Date?
        var manuscriptAuxCost: Double
    }

    struct ConversationRecord: Codable {
        var id: UUID
        var title: String
        var createdAt: Date
        var updatedAt: Date
        var systemPrompt: String
        var providerID: UUID?
        var model: String
        var effortRaw: String?
        var headID: UUID?
        var auxCost: Double
        var compressionCost: Double
        var nodes: [NodeRecord]
    }

    struct NodeRecord: Codable {
        var id: UUID
        var roleRaw: String
        var text: String
        var thinking: String
        var createdAt: Date
        var parentID: UUID?
        var selectedChildID: UUID?
        var providerName: String?
        var model: String?
        var inputTokens: Int
        var outputTokens: Int
        var cacheReadTokens: Int
        var cacheWriteTokens: Int
        var stopReason: String?
        var errorMessage: String?
        var systemPromptUsed: String?
        var effortUsed: String?
        var durationSeconds: Double
        var firstTokenSeconds: Double
        var pathSummary: String?
        var contextSummary: String?
        var contextSummaryDate: Date?
        var contextCheckpointID: UUID?
        var contextRawCount: Int
        var label: String?
        var summary: String?
        var isStarred: Bool
    }

    struct BlockRecord: Codable {
        var id: UUID
        var sortIndex: Double
        var createdAt: Date
        var updatedAt: Date
        var isStructure: Bool
        var sourceNodeID: UUID?
        var sourceConversationID: UUID?
        var sourceConversationTitle: String
        var sourceModel: String
        var sourceDate: Date?
        var selectedVersionID: UUID?
        var versions: [BlockVersionRecord]
    }

    struct BlockVersionRecord: Codable {
        var id: UUID
        var text: String
        var createdAt: Date
    }

    struct EventRecord: Codable {
        var id: UUID
        var date: Date
        var kindRaw: String
        var blockID: UUID?
        var preview: String
        var note: String
    }

    struct AssetRecord: Codable {
        var id: UUID
        var name: String
        var createdAt: Date
        var updatedAt: Date
        var deletedAt: Date?
        var sourceConversationID: UUID?
        var versions: [AssetVersionRecord]
    }

    struct AssetVersionRecord: Codable, Equatable {
        var id: UUID
        var number: Int
        var title: String
        var text: String
        var createdAt: Date
        var sourceNodeID: UUID?
    }

    struct ProviderRecord: Codable {
        var id: UUID
        var name: String
        var kindRaw: String
        var baseURL: String
        var defaultModel: String
        var modelsRaw: String
        var sortIndex: Double
        var createdAt: Date
    }

    /// Settings ▸ 通用 ▸ 写作提示词, as they were at export.
    struct WritingPromptRecord: Codable {
        var baseEnabled: Bool
        /// The author's own guidelines; empty = the built-in ones.
        var baseText: String
        var familyNotes: Bool
    }

    // MARK: Coding

    /// Dates are written as seconds since 2001-01-01 (Foundation's own reference date) so they come
    /// back exactly: branch order and version order depend on them.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .deferredToDate
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        return decoder
    }

    /// Only the marker and version, read before the rest so a newer format is refused cleanly.
    struct Header: Decodable {
        var format: String?
        var version: Int?
    }
}

// MARK: - Records from models

extension ProjectArchive.ProjectRecord {
    init(_ p: Project) {
        self.init(id: p.id, name: p.name, createdAt: p.createdAt, updatedAt: p.updatedAt, sortIndex: p.sortIndex,
                  stylePrompt: p.stylePrompt, manuscriptSummary: p.manuscriptSummary,
                  manuscriptSummaryDate: p.manuscriptSummaryDate, manuscriptChangedAt: p.manuscriptChangedAt,
                  manuscriptAuxCost: p.manuscriptAuxCost)
    }
}

extension ProjectArchive.ConversationRecord {
    init(_ c: Conversation) {
        let nodes = (c.nodes ?? []).sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        self.init(id: c.id, title: c.title, createdAt: c.createdAt, updatedAt: c.updatedAt, systemPrompt: c.systemPrompt,
                  providerID: c.providerID, model: c.model, effortRaw: c.effortRaw, headID: c.headID,
                  auxCost: c.auxCost, compressionCost: c.compressionCost, nodes: nodes.map(ProjectArchive.NodeRecord.init))
    }
}

extension ProjectArchive.NodeRecord {
    init(_ n: MessageNode) {
        self.init(id: n.id, roleRaw: n.roleRaw, text: n.text, thinking: n.thinking, createdAt: n.createdAt,
                  parentID: n.parentID, selectedChildID: n.selectedChildID, providerName: n.providerName, model: n.model,
                  inputTokens: n.inputTokens, outputTokens: n.outputTokens, cacheReadTokens: n.cacheReadTokens,
                  cacheWriteTokens: n.cacheWriteTokens, stopReason: n.stopReason, errorMessage: n.errorMessage,
                  systemPromptUsed: n.systemPromptUsed, effortUsed: n.effortUsed, durationSeconds: n.durationSeconds,
                  firstTokenSeconds: n.firstTokenSeconds, pathSummary: n.pathSummary, contextSummary: n.contextSummary,
                  contextSummaryDate: n.contextSummaryDate, contextCheckpointID: n.contextCheckpointID,
                  contextRawCount: n.contextRawCount, label: n.label, summary: n.summary, isStarred: n.isStarred)
    }
}

extension ProjectArchive.BlockRecord {
    init(_ b: ManuscriptBlock) {
        let versions = (b.versions ?? []).sorted { $0.createdAt < $1.createdAt }
        self.init(id: b.id, sortIndex: b.sortIndex, createdAt: b.createdAt, updatedAt: b.updatedAt,
                  isStructure: b.isStructure, sourceNodeID: b.sourceNodeID, sourceConversationID: b.sourceConversationID,
                  sourceConversationTitle: b.sourceConversationTitle, sourceModel: b.sourceModel, sourceDate: b.sourceDate,
                  selectedVersionID: b.selectedVersionID,
                  versions: versions.map { .init(id: $0.id, text: $0.text, createdAt: $0.createdAt) })
    }
}

extension ProjectArchive.EventRecord {
    init(_ e: ManuscriptEvent) {
        self.init(id: e.id, date: e.date, kindRaw: e.kindRaw, blockID: e.blockID, preview: e.preview, note: e.note)
    }
}

extension ProjectArchive.AssetRecord {
    init(_ a: Asset) {
        self.init(id: a.id, name: a.name, createdAt: a.createdAt, updatedAt: a.updatedAt, deletedAt: a.deletedAt,
                  sourceConversationID: a.sourceConversationID,
                  versions: a.sortedVersions.map(ProjectArchive.AssetVersionRecord.init))
    }
}

extension ProjectArchive.AssetVersionRecord {
    init(_ v: AssetVersion) {
        self.init(id: v.id, number: v.number, title: v.title, text: v.text, createdAt: v.createdAt,
                  sourceNodeID: v.sourceNodeID)
    }
}

extension ProjectArchive.ProviderRecord {
    init(_ p: ProviderConfig) {
        self.init(id: p.id, name: p.name, kindRaw: p.kindRaw, baseURL: p.baseURL, defaultModel: p.defaultModel,
                  modelsRaw: p.modelsRaw, sortIndex: p.sortIndex, createdAt: p.createdAt)
    }
}
