import Foundation
import InkstoneKit
import SwiftData
import Testing
@testable import Inkstone

@MainActor
@Suite(.serialized) struct ManuscriptTests {
    /// Two replies in the conversation: 回复1, 回复2.
    private func twoReplies(aux: Bool = false) async -> (Harness, MessageNode, MessageNode) {
        let h = Harness(aux: aux)
        await h.send("写开头")
        await h.send("接着写")
        return (h, h.node("回复1")!, h.node("回复2")!)
    }

    private func texts(_ h: Harness) -> [String] {
        h.engine.blocks(of: h.project).map { h.engine.text(of: $0) }
    }

    @Test func collectingCopiesTheReplyToTheEndWithItsSource() async {
        let (h, first, second) = await twoReplies()
        h.engine.collect(second)
        let block = h.engine.collect(first)
        #expect(texts(h) == ["回复2", "回复1"])
        #expect(block?.sourceNodeID == first.id)
        #expect(block?.sourceConversationID == h.conversation.id)
        #expect(block?.sourceConversationTitle == h.conversation.title)
        #expect(block?.sourceModel == "claude-opus-5-5")
        // The conversation is not touched.
        #expect(h.path.map(\.text) == ["写开头", "回复1", "接着写", "回复2"])
    }

    @Test func onlyRepliesCanBeCollectedAndOnlyOnce() async {
        let (h, first, _) = await twoReplies()
        #expect(h.engine.collect(h.node("写开头")!) == nil)
        let block = h.engine.collect(first)
        #expect(block != nil)
        #expect(h.engine.collect(first) == nil)
        #expect(!h.engine.canCollect(first))
        // Removing the block withdraws the reference: the reply can be collected again.
        h.engine.remove(block!)
        #expect(h.engine.canCollect(first))
        #expect(h.engine.collect(first) != nil)
        #expect(texts(h) == ["回复1"])
    }

    @Test func ownBlocksGoAnywhereButCollectedOnesOnlyAtTheEnd() async {
        let (h, first, second) = await twoReplies()
        let a = h.engine.collect(first)!
        h.engine.write("尾声", in: h.project)
        h.engine.write("衔接一句", in: h.project, at: .after(a.id))
        h.engine.write("第一幕", in: h.project, at: .start)
        h.engine.collect(second)
        #expect(texts(h) == ["第一幕", "回复1", "衔接一句", "尾声", "回复2"])
        // Blank text makes no block.
        #expect(h.engine.write("  \n ", in: h.project) == nil)
    }

    @Test func editingAddsVersionsAndKeepsTheOriginalAndSource() async {
        let (h, first, _) = await twoReplies()
        let block = h.engine.collect(first)!
        h.engine.edit(block, newText: "回复1（改）")
        h.engine.edit(block, newText: "回复1（再改）")
        h.engine.edit(block, newText: "回复1（再改）")          // unchanged: no version
        #expect(h.engine.versions(of: block).map(\.text) == ["回复1", "回复1（改）", "回复1（再改）"])
        #expect(h.engine.text(of: block) == "回复1（再改）")
        #expect(block.sourceNodeID == first.id)
        #expect(first.text == "回复1")

        h.engine.switchVersion(of: block, by: 1)                // wraps to the original
        #expect(h.engine.text(of: block) == "回复1")
        h.engine.switchVersion(of: block, by: -1)
        #expect(h.engine.text(of: block) == "回复1（再改）")
    }

    @Test func starredBlocksFormTheOutline() async {
        let (h, first, second) = await twoReplies()
        let act1 = h.engine.write("第一幕", in: h.project)!
        h.engine.collect(first)
        let act2 = h.engine.write("第二幕", in: h.project)!
        h.engine.collect(second)
        h.engine.toggleStructure(act1)
        h.engine.toggleStructure(act2)
        #expect(h.engine.outline(of: h.project).map { h.engine.text(of: $0) } == ["第一幕", "第二幕"])
        h.engine.toggleStructure(act1)
        #expect(h.engine.outline(of: h.project).map(\.id) == [act2.id])
        // The conversation's own stars are a separate thing.
        #expect(!first.isStarred && !second.isStarred)
    }

    @Test func everyChangeIsLoggedNewestFirst() async {
        let (h, first, _) = await twoReplies()
        let block = h.engine.collect(first)!
        h.engine.write("自己写的", in: h.project)
        h.engine.edit(block, newText: "改过")
        h.engine.toggleStructure(block)
        h.engine.remove(block)
        h.engine.addMilestone(to: h.project, note: " 初稿完成 ")
        let log = h.engine.events(of: h.project)
        #expect(log.map(\.kind) == [.milestone, .delete, .mark, .edit, .write, .collect])
        #expect(log.first?.note == "初稿完成")
        #expect(log.last?.preview == "回复1")
        #expect(log.last?.blockID == block.id)
        // Removed blocks stay in the store, out of the manuscript.
        #expect(h.engine.blocks(of: h.project).map { h.engine.text(of: $0) } == ["自己写的"])
        #expect(h.project.manuscriptBlocks?.count == 2)
    }

    @Test func summaryNeedsAnAuxModel() async {
        let (h, first, _) = await twoReplies()
        h.engine.collect(first)
        await h.engine.settle()
        #expect(h.llm.requests(.manuscriptSummary).isEmpty)
        #expect(h.project.manuscriptSummary == nil)
    }

    @Test func summaryFollowsChangesAndIsChargedToTheProject() async {
        let (h, first, second) = await twoReplies(aux: true)
        let act = h.engine.write("第一幕", in: h.project)!
        h.engine.toggleStructure(act)
        h.engine.collect(first)
        h.engine.collect(second)
        await h.engine.settle()
        // A burst of changes costs one request (each change restarts the wait).
        #expect(h.llm.requests(.manuscriptSummary).count == 1)
        let sent = h.llm.requests(.manuscriptSummary).first?.messages.last?.text ?? ""
        #expect(sent.contains("【标题】第一幕"))
        #expect(sent.contains("回复1") && sent.contains("回复2"))
        #expect(h.project.manuscriptSummary == "稿件摘要1")       // label stripped
        #expect(!h.engine.manuscriptSummaryIsStale(h.project))
        #expect(h.project.manuscriptAuxCost > 0)
        let spend = Spend(conversations: [h.conversation], extraAux: h.project.manuscriptAuxCost, price: h.engine.priceLookup)
        #expect(spend.auxCost == h.conversation.auxCost + h.project.manuscriptAuxCost)
    }
}

/// Stores written by the previous version open with the manuscript models added.
@MainActor
@Suite struct ManuscriptMigrationTests {
    @Test func aV6StoreOpensAsV7() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "inkstone-migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "store.sqlite")

        do {
            let old = try ModelContainer(for: Schema(versionedSchema: SchemaV6.self),
                                         configurations: ModelConfiguration(url: url))
            let project = SchemaV6.Project()
            project.name = "雾港"
            let conversation = SchemaV6.Conversation()
            conversation.title = "第三章：房东登场"
            conversation.project = project
            old.mainContext.insert(project)
            old.mainContext.insert(conversation)
            try old.mainContext.save()
        }

        let container = try ModelContainer(for: Schema(versionedSchema: SchemaLatest.self),
                                           migrationPlan: InkstoneMigrationPlan.self,
                                           configurations: ModelConfiguration(url: url))
        let project = try #require(try container.mainContext.fetch(FetchDescriptor<Project>()).first)
        #expect(project.name == "雾港")
        #expect(project.sortedConversations.map(\.title) == ["第三章：房东登场"])
        #expect(project.manuscriptBlocks?.isEmpty != false)
        #expect(project.manuscriptSummary == nil)
        #expect(project.manuscriptAuxCost == 0)

        // And the new models work in the migrated store.
        let block = ManuscriptBlock(project: project)
        container.mainContext.insert(block)
        container.mainContext.insert(BlockVersion(text: "第一幕", block: block))
        try container.mainContext.save()
        #expect(project.manuscriptBlocks?.count == 1)
    }
}
