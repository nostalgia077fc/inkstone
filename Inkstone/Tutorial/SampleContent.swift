import AppKit
import Foundation
import InkstoneKit
import SwiftData

/// The bundled sample content (Tools/make_seed.py writes SampleContent.json and SampleTestData.json).
/// - Every build: 帮助 ▸ 添加使用指南 adds the tutorial projects next to the author's own work, in the edition
///   (Chinese or English) that matches the interface language.
/// - Debug builds: 开发 ▸ 载入测试数据 replaces all writing content with the test data and that edition.
/// Providers and their Keychain API keys are never touched.
enum SampleContent {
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
        var tutorial: Bool
        /// Which edition of the tutorial it belongs to: "zh" or "en" (nil for test data).
        var language: String?
        /// Its conversations open at the first message (the guide is read from the top).
        var readFromTop: Bool?
        var stylePrompt: String
        var assets: [String]
        var conversations: [SeedConversation]
        var manuscript: SeedManuscript?
        /// Conversation snapshots (「前情：…」) as if the conversation had been @-ed: `@{key}` in a message
        /// of this project references one.
        var snapshots: [SeedSnapshot]?
    }

    struct SeedSnapshot: Decodable {
        var key: String
        var name: String
        /// Index into the project's conversations; the snapshot is of its current head.
        var conversation: Int
        /// Library assets the snapshot starts with (seed keys).
        var assets: [String]
        var summary: String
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
        var contextSummary: String?
        var tokens: [Int]?
    }

    /// Replayed in order. `key` names a block for later steps; `conversation` indexes the project's list.
    struct SeedManuscript: Decodable {
        var steps: [Step]
        var summary: String?

        struct Step: Decodable {
            var op: String
            var key: String?
            var text: String?
            var conversation: Int?
            var node: String?
            var structure: Bool?
        }
    }

    /// The tutorial (SampleContent.json); Debug builds add the test data (SampleTestData.json, which
    /// project.yml leaves out of Release builds).
    static func load() throws -> File {
        var file = try load("SampleContent")
        #if DEBUG
        let tests = try load("SampleTestData")
        let keys = Set(file.assets.map(\.key))
        file.assets += tests.assets.filter { !keys.contains($0.key) }
        file.projects += tests.projects
        #endif
        return file
    }

    private static func load(_ name: String) throws -> File {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
    }

    /// The tutorial edition for the interface language: Chinese for a Chinese interface, English otherwise.
    static var interfaceLanguage: String {
        (Bundle.main.preferredLocalizations.first ?? "en").hasPrefix("zh") ? "zh" : "en"
    }

    /// Adds the tutorial projects of one edition above the existing ones. Nothing is deleted or changed;
    /// library assets with the same name are reused. Returns the first project added.
    @discardableResult
    static func addTutorial(_ context: ModelContext, engine: ChatEngine,
                            language: String = interfaceLanguage) throws -> Project? {
        let file = try load()
        let existing = try context.fetch(FetchDescriptor<Asset>())
        let top = try context.fetch(FetchDescriptor<Project>()).map(\.sortIndex).min() ?? 0
        let tutorial = file.projects.filter { $0.tutorial && $0.language == language }
        let added = insert(tutorial, assets: file.assets, reusing: existing, firstSortIndex: top - Double(tutorial.count),
                           context: context, defaults: engine.defaults)
        try context.save()
        engine.invalidateTrees()
        return added.first
    }

    /// Inserts projects with their conversations, manuscripts and the library assets they use.
    @discardableResult
    static func insert(_ projects: [SeedProject], assets seedAssets: [SeedAsset], reusing existing: [Asset] = [],
                       firstSortIndex: Double = 0, context: ModelContext,
                       defaults: UserDefaults = .standard) -> [Project] {
        let provider = try? context.fetch(FetchDescriptor<ProviderConfig>(sortBy: [SortDescriptor(\.sortIndex)])).first
        let needed = Set(projects.flatMap(\.assets))
        var assets: [String: Asset] = [:]
        for seed in seedAssets where needed.contains(seed.key) {
            if let match = existing.first(where: { $0.name == seed.name && $0.deletedAt == nil }) {
                assets[seed.key] = match
                continue
            }
            let asset = Asset(name: seed.name)
            context.insert(asset)
            context.insert(AssetVersion(number: 1, title: seed.name, text: seed.body, asset: asset))
            assets[seed.key] = asset
        }
        // `@{key}` in a seed message becomes a reference to the asset's current version.
        let references = assets.compactMapValues { $0.currentVersion?.id }
        var takenNames = Set(existing.filter { $0.deletedAt == nil }.map(\.name))
        takenNames.formUnion(assets.values.map(\.name))

        return projects.enumerated().map { index, seed in
            let project = Project(name: seed.name)
            project.sortIndex = firstSortIndex + Double(index)
            project.stylePrompt = seed.stylePrompt
            context.insert(project)
            project.assets = seed.assets.compactMap { assets[$0] }
            let conversations = seed.conversations.map {
                insert($0, into: project, provider: provider, references: references, context: context)
            }
            if seed.readFromTop == true {
                ReadingSettings.markOpensAtTop(conversations.map(\.conversation.id), defaults)
            }
            if let snapshots = seed.snapshots, !snapshots.isEmpty {
                insert(snapshots, of: conversations, references: references, taken: &takenNames, context: context)
            }
            if let manuscript = seed.manuscript {
                build(manuscript, in: project, conversations: conversations, context: context)
            }
            return project
        }
    }

    private struct Inserted {
        var conversation: Conversation
        var nodes: [String: MessageNode]
    }

    private static func insert(_ seed: SeedConversation, into project: Project, provider: ProviderConfig?,
                               references: [String: UUID], context: ModelContext) -> Inserted {
        let conversation = Conversation(project: project, providerID: provider?.id, model: provider?.defaultModel ?? "")
        conversation.title = seed.title
        conversation.systemPrompt = seed.systemPrompt
        conversation.effortRaw = seed.effort
        let start = Date.now.addingTimeInterval(-seed.ageHours * 3_600)
        conversation.createdAt = start
        context.insert(conversation)

        // Nodes are listed in creation order; space them a minute apart so sibling order is stable.
        var created: [String: MessageNode] = [:]
        var parents: [String: String] = [:]
        for (index, seedNode) in seed.nodes.enumerated() {
            let node = MessageNode(
                role: ChatRole(rawValue: seedNode.role) ?? .user,
                text: withReferences(seedNode.text, references),
                parentID: seedNode.parent.flatMap { created[$0]?.id },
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
            if let summary = seedNode.contextSummary {
                node.contextSummary = summary
                node.contextSummaryDate = node.createdAt
            }
            if let tokens = seedNode.tokens, tokens.count == 3 {
                node.inputTokens = tokens[0]
                node.outputTokens = tokens[1]
                node.cacheReadTokens = tokens[2]
            }
            context.insert(node)
            created[seedNode.id] = node
            if let parent = seedNode.parent { parents[seedNode.id] = parent }
        }

        // Point the head at the requested node and remember that choice at every fork above it.
        if let head = seed.head, let headNode = created[head] {
            conversation.headID = headNode.id
            var child = head
            while let parent = parents[child] {
                created[parent]?.selectedChildID = created[child]?.id
                child = parent
            }
        }
        conversation.updatedAt = start.addingTimeInterval(Double(seed.nodes.count) * 60)
        return Inserted(conversation: conversation, nodes: created)
    }

    /// Makes each snapshot as `ChatEngine.conversationSnapshot(of:)` would at the conversation's head, then
    /// points the project's `@{key}` references at them.
    private static func insert(_ snapshots: [SeedSnapshot], of conversations: [Inserted], references: [String: UUID],
                               taken: inout Set<String>, context: ModelContext) {
        var made: [String: UUID] = [:]
        for seed in snapshots where conversations.indices.contains(seed.conversation) {
            let source = conversations[seed.conversation].conversation
            var name = seed.name
            var number = 2
            while taken.contains(name) {
                name = "\(seed.name) \(number)"
                number += 1
            }
            taken.insert(name)
            let asset = Asset(name: name)
            asset.sourceConversationID = source.id
            context.insert(asset)
            let text = Prompts.conversationSnapshot(references: seed.assets.compactMap { references[$0] },
                                                    summary: seed.summary)
            let version = AssetVersion(number: 1, title: name, text: text, asset: asset)
            version.sourceNodeID = source.headID
            context.insert(version)
            made[seed.key] = version.id
        }
        for inserted in conversations {
            for node in inserted.nodes.values where node.text.contains("@{") {
                node.text = withReferences(node.text, made)
            }
        }
    }

    /// Replaces each `@{key}` with a reference marker for that seed asset.
    static func withReferences(_ text: String, _ references: [String: UUID]) -> String {
        guard text.contains("@{") else { return text }
        var result = text
        for (key, id) in references {
            result = result.replacingOccurrences(of: "@{\(key)}", with: AssetMarkers.marker(id))
        }
        return result
    }

    /// Builds the manuscript as if the steps had been done a minute apart, ending now. Written directly
    /// (not through ChatEngine) so no summary request goes out; the summary comes with the data.
    private static func build(_ seed: SeedManuscript, in project: Project, conversations: [Inserted], context: ModelContext) {
        var blocks: [String: ManuscriptBlock] = [:]
        var order = 0.0
        var date = Date.now.addingTimeInterval(-Double(seed.steps.count + 1) * 60)

        func log(_ kind: ManuscriptEventKind, _ block: ManuscriptBlock?, _ text: String = "") {
            let event = ManuscriptEvent(kind: kind, project: project)
            event.date = date
            event.blockID = block?.id
            if kind == .milestone {
                event.note = text
            } else {
                event.preview = String(text.replacingOccurrences(of: "\n", with: " ").prefix(40))
            }
            context.insert(event)
        }

        func newBlock(_ text: String) -> ManuscriptBlock {
            let block = ManuscriptBlock(project: project)
            order += 1
            block.sortIndex = order
            block.createdAt = date
            block.updatedAt = date
            context.insert(block)
            let version = BlockVersion(text: text, block: block)
            version.createdAt = date
            context.insert(version)
            return block
        }

        for step in seed.steps {
            date += 60
            let text = step.text ?? ""
            switch step.op {
            case "write":
                let block = newBlock(text)
                log(.write, block, text)
                if step.structure == true {
                    block.isStructure = true
                    log(.mark, block, text)
                }
                if let key = step.key { blocks[key] = block }
            case "collect":
                guard let index = step.conversation, conversations.indices.contains(index),
                      let id = step.node, let node = conversations[index].nodes[id] else { continue }
                let conversation = conversations[index].conversation
                let block = newBlock(node.text)
                block.sourceNodeID = node.id
                block.sourceConversationID = conversation.id
                block.sourceConversationTitle = conversation.title
                block.sourceModel = node.model ?? ""
                block.sourceDate = node.createdAt
                block.isStructure = step.structure == true
                log(.collect, block, node.text)
                if let key = step.key { blocks[key] = block }
            case "edit":
                guard let key = step.key, let block = blocks[key] else { continue }
                let version = BlockVersion(text: text, block: block)
                version.createdAt = date
                context.insert(version)
                block.selectedVersionID = version.id
                block.updatedAt = date
                log(.edit, block, text)
            case "remove":
                guard let key = step.key, let block = blocks[key] else { continue }
                block.deletedAt = date
                log(.delete, block, block.versions?.first?.text ?? "")
            case "milestone":
                log(.milestone, nil, text)
            default:
                continue
            }
        }
        project.manuscriptChangedAt = date
        if let summary = seed.summary {
            project.manuscriptSummary = summary
            project.manuscriptSummaryDate = date.addingTimeInterval(30)
        }
    }

    #if DEBUG
    /// Deletes every project, conversation, message, manuscript, chapter and asset. Providers stay.
    static func clearContent(_ context: ModelContext, engine: ChatEngine) throws {
        for conversation in try context.fetch(FetchDescriptor<Conversation>()) {
            engine.stop(conversation)
        }
        engine.focusedNodeID = nil
        engine.hoveredNodeID = nil
        engine.manuscriptEditing = nil
        engine.focusedBlockID = nil
        for job in engine.manuscriptSummaryJobs.values { job.cancel() }
        engine.manuscriptSummaryJobs = [:]
        try context.delete(model: ManuscriptEvent.self)
        try context.delete(model: BlockVersion.self)
        try context.delete(model: ManuscriptBlock.self)
        try context.delete(model: MessageNode.self)
        try context.delete(model: Conversation.self)
        try context.delete(model: Chapter.self)
        try context.delete(model: Project.self)
        try context.delete(model: AssetVersion.self)
        try context.delete(model: Asset.self)
        try context.save()
        engine.assetSnapshots = [:]
        engine.defaults.removeObject(forKey: ReadingSettings.fromTopKey)
        engine.invalidateTrees()
    }

    /// Backs the store up, then replaces all writing content with the test data and one tutorial edition.
    static func replaceContent(_ context: ModelContext, engine: ChatEngine,
                               language: String = interfaceLanguage) throws {
        let file = try load()
        try context.save()
        if let url = context.container.configurations.first?.url, url.path != "/dev/null" {
            try StoreBackup.backUp(storeURL: url, label: "before-test-data")
        }
        try clearContent(context, engine: engine)
        let projects = file.projects.filter { !$0.tutorial || $0.language == language }
        insert(projects, assets: file.assets, context: context, defaults: engine.defaults)
        try context.save()
        engine.invalidateTrees()
    }
    #endif

    /// Asks for confirmation, then runs `action`; shows any error in an alert.
    @MainActor
    static func confirmAndRun(title: LocalizedStringResource, message: LocalizedStringResource,
                              confirm: LocalizedStringResource = "继续", action: () throws -> Void) {
        let alert = NSAlert()
        alert.messageText = String(localized: title)
        alert.informativeText = String(localized: message)
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: confirm))
        alert.addButton(withTitle: String(localized: "取消"))

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try action()
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
