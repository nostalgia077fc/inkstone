#if DEBUG
import AppKit
import Foundation
import InkstoneKit
import SwiftData

/// Debug-only: replaces all writing content with the bundled test data (see Tools/make_seed.py).
/// Providers and their Keychain API keys are never touched.
enum SeedLoader {
    struct File: Decodable {
        var assets: [SeedAsset]
        var projects: [SeedProject]
    }

    struct SeedAsset: Decodable {
        var key: String
        var kind: String
        var name: String
        var body: String
    }

    struct SeedProject: Decodable {
        var name: String
        var assets: [String]
        var conversations: [SeedConversation]
    }

    struct SeedConversation: Decodable {
        var title: String
        var systemPrompt: String
        var effort: String?
        var ageHours: Double
        var head: String?
        var nodes: [SeedNode]
    }

    struct SeedNode: Decodable {
        var id: String
        var parent: String?
        var role: String
        var text: String
        var thinking: String?
        var model: String?
        var provider: String?
        var label: String?
        var summary: String?
        var starred: Bool?
        var error: String?
        var stop: String?
        var tokens: [Int]?
    }

    /// Deletes every project, conversation, message, chapter and asset. Providers stay.
    static func clearContent(_ context: ModelContext, engine: ChatEngine) throws {
        for conversation in try context.fetch(FetchDescriptor<Conversation>()) {
            engine.stop(conversation)
        }
        engine.focusedNodeID = nil
        engine.hoveredNodeID = nil
        try context.delete(model: MessageNode.self)
        try context.delete(model: Conversation.self)
        try context.delete(model: Chapter.self)
        try context.delete(model: Project.self)
        try context.delete(model: Asset.self)
        try context.save()
        engine.invalidateTrees()
    }

    static func replaceContent(_ context: ModelContext, engine: ChatEngine) throws {
        guard let url = Bundle.main.url(forResource: "SeedData", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        try clearContent(context, engine: engine)

        let provider = try context.fetch(FetchDescriptor<ProviderConfig>(sortBy: [SortDescriptor(\.sortIndex)])).first

        var assets: [String: Asset] = [:]
        for seed in file.assets {
            let asset = Asset(kind: AssetKind(rawValue: seed.kind) ?? .note, name: seed.name)
            asset.body = seed.body
            context.insert(asset)
            assets[seed.key] = asset
        }

        for (projectIndex, seedProject) in file.projects.enumerated() {
            let project = Project(name: seedProject.name)
            project.sortIndex = Double(projectIndex)
            context.insert(project)
            project.assets = seedProject.assets.compactMap { assets[$0] }

            for seedConversation in seedProject.conversations {
                insert(seedConversation, into: project, provider: provider, context: context)
            }
        }
        try context.save()
        engine.invalidateTrees()
    }

    private static func insert(_ seed: SeedConversation, into project: Project, provider: ProviderConfig?, context: ModelContext) {
        let conversation = Conversation(project: project, providerID: provider?.id, model: provider?.defaultModel ?? "")
        conversation.title = seed.title
        conversation.systemPrompt = seed.systemPrompt
        conversation.effortRaw = seed.effort
        let start = Date.now.addingTimeInterval(-seed.ageHours * 3_600)
        conversation.createdAt = start
        context.insert(conversation)

        // Nodes are listed in creation order; space them a minute apart so sibling order is stable.
        var ids: [String: UUID] = [:]
        var parents: [String: String] = [:]
        var created: [String: MessageNode] = [:]
        for (index, seedNode) in seed.nodes.enumerated() {
            let node = MessageNode(
                role: ChatRole(rawValue: seedNode.role) ?? .user,
                text: seedNode.text,
                parentID: seedNode.parent.flatMap { ids[$0] },
                conversation: conversation
            )
            node.createdAt = start.addingTimeInterval(Double(index) * 60)
            node.thinking = seedNode.thinking ?? ""
            node.model = seedNode.model
            node.providerName = seedNode.provider
            node.label = seedNode.label
            node.summary = seedNode.summary
            node.isStarred = seedNode.starred ?? false
            node.errorMessage = seedNode.error
            node.stopReason = seedNode.stop
            if let tokens = seedNode.tokens, tokens.count == 3 {
                node.inputTokens = tokens[0]
                node.outputTokens = tokens[1]
                node.cacheReadTokens = tokens[2]
            }
            context.insert(node)
            ids[seedNode.id] = node.id
            created[seedNode.id] = node
            if let parent = seedNode.parent { parents[seedNode.id] = parent }
        }

        // Point the head at the requested node and remember that choice at every fork above it.
        if let head = seed.head, let headID = ids[head] {
            conversation.headID = headID
            var child = head
            while let parent = parents[child] {
                created[parent]?.selectedChildID = ids[child]
                child = parent
            }
        }
        conversation.updatedAt = start.addingTimeInterval(Double(seed.nodes.count) * 60)
    }

    /// Asks for confirmation, then runs `action`; shows any error in an alert.
    @MainActor
    static func confirmAndRun(title: String, message: String, action: () throws -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "继续")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try action()
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
#endif
