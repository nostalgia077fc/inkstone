import Foundation
import InkstoneKit
import SwiftData
import Testing
@testable import Inkstone

/// The bundled tutorial and test data (Tools/make_seed.py → SampleContent.json, SampleTestData.json).
@MainActor
@Suite(.serialized) struct SampleContentTests {
    private func projects(_ h: Harness) throws -> [Project] {
        try h.container.mainContext.fetch(FetchDescriptor<Project>(sortBy: [SortDescriptor(\.sortIndex)]))
    }

    @Test func everyManuscriptStepPointsAtSomethingReal() throws {
        let file = try SampleContent.load()
        #expect(file.projects.filter { $0.tutorial && $0.language == "zh" }.map(\.name) == ["使用指南", "示例：雾港"])
        #expect(file.projects.filter { $0.tutorial && $0.language == "en" }.map(\.name) == ["User Guide", "Sample: Fog Harbor"])
        #expect(file.projects.filter(\.tutorial).allSatisfy { $0.language != nil })
        // Asset names are unique, so the two editions never reuse each other's assets.
        #expect(Set(file.assets.map(\.name)).count == file.assets.count)
        let keys = Set(file.assets.map(\.key))
        for project in file.projects {
            #expect(Set(project.assets).isSubset(of: keys), "\(project.name)")
            var blocks = Set<String>()
            for step in project.manuscript?.steps ?? [] {
                switch step.op {
                case "collect":
                    let conversation = project.conversations[try #require(step.conversation)]
                    let node = conversation.nodes.first { $0.id == step.node }
                    #expect(node?.role == "assistant" && node?.text.isEmpty == false, "\(project.name) \(step.node ?? "")")
                    blocks.insert(try #require(step.key))
                case "write":
                    blocks.insert(try #require(step.key))
                case "edit", "remove":
                    #expect(blocks.contains(step.key ?? ""), "\(project.name) \(step.op)")
                default:
                    #expect(step.op == "milestone")
                }
            }
        }
    }

    @Test func addingTheTutorialKeepsEverythingElseAndAsksNoModel() async throws {
        let h = Harness(aux: true)
        await h.send("我自己的开头")
        let mine = try projects(h)
        let reused = Asset(name: "林砚秋")
        h.container.mainContext.insert(reused)
        h.container.mainContext.insert(AssetVersion(number: 1, title: "林砚秋", text: "作者自己的设定", asset: reused))

        let first = try SampleContent.addTutorial(h.container.mainContext, engine: h.engine, language: "zh")
        await h.engine.settle()

        let all = try projects(h)
        #expect(all.map(\.name) == ["使用指南", "示例：雾港"] + mine.map(\.name))
        #expect(first?.name == "使用指南")
        // The author's own work is untouched.
        #expect(h.path.map(\.text) == ["我自己的开头", "回复1"])
        // Assets are reused by name, not duplicated.
        let assets = try h.container.mainContext.fetch(FetchDescriptor<Asset>())
        #expect(assets.filter { $0.name == "林砚秋" }.count == 1)
        #expect(all[1].assets?.contains { $0.id == reused.id } == true)
        // No requests: the summaries come with the data, and the tutorial adds no spend.
        #expect(h.llm.requests(.manuscriptSummary).isEmpty)
        let guide = try #require(first)
        let spend = Spend(conversations: guide.sortedConversations, extraAux: guide.manuscriptAuxCost, price: h.engine.priceLookup)
        #expect(spend.total == 0 && spend.models.isEmpty)
        // The sample story: a half-written novel whose manuscript has two acts so far.
        #expect(all[1].sortedConversations.count == 9)
        #expect(h.engine.outline(of: all[1]).map { h.engine.text(of: $0) } == ["第一幕　雨夜", "第二幕　码头"])
        // The guide's conversations open at the top; the sample story and the author's own do not.
        let opensAtTop = { (c: Conversation) in ReadingSettings.opensAtTop(c.id, h.defaults) }
        #expect(guide.sortedConversations.count == 13 && guide.sortedConversations.allSatisfy(opensAtTop))
        #expect(!all[1].sortedConversations.contains(where: opensAtTop))
        #expect(!opensAtTop(h.conversation))
        // The asset chapter's sample message references two library assets.
        let assetChapter = try #require(guide.sortedConversations.first { $0.title.hasPrefix("8 ·") })
        let referencing = try #require(assetChapter.nodes?.first { $0.text.contains(AssetMarkers.open) })
        #expect(h.engine.displayText(referencing) == "@林砚秋回到@雾港旧城的第一个晚上，他会先去哪里？")
        #expect(!(assetChapter.nodes ?? []).contains { $0.text.contains("@{") })
        // @ a conversation: the example's snapshot is of conversation 2, current, so a new @ reuses it.
        let tutorial = all.prefix(2).flatMap(\.sortedConversations)
        #expect(!tutorial.contains { ($0.nodes ?? []).contains { $0.text.contains("@{") } })
        let branches = try #require(guide.sortedConversations.first { $0.title.hasPrefix("2 ·") })
        let snapshot = try #require(h.engine.currentSnapshot(of: branches))
        #expect(snapshot.asset?.name == "前情：" + branches.title)
        let mention = try #require(guide.sortedConversations.first { $0.title.hasPrefix("9 ·") })
        #expect(mention.nodes?.contains { $0.text.contains(AssetMarkers.marker(snapshot.id)) } == true)
        // The sample story: five snapshots, chapter four's shared by the clue table and chapter five.
        let story = all[1].sortedConversations
        let four = try #require(story.first { $0.title.hasPrefix("第四章") })
        let fourID = try #require(h.engine.currentSnapshot(of: four)).id
        let sharing = story.filter { ($0.nodes ?? []).contains { $0.text.contains(AssetMarkers.marker(fourID)) } }
        #expect(Set(sharing.map(\.title)) == ["线索表", "第五章：灯塔（还在试）"])
        #expect(story.filter { h.engine.currentSnapshot(of: $0) != nil }.count == 5)
    }

    @Test func theTutorialManuscriptShowsEachFeature() async throws {
        let h = Harness()
        let guide = try #require(try SampleContent.addTutorial(h.container.mainContext, engine: h.engine, language: "zh"))
        let engine = h.engine

        #expect(engine.outline(of: guide).map { engine.text(of: $0) }
                == ["一　开始之前", "二　对话与分支", "三　提示词与长对话", "四　主稿", "五　素材与 @", "六　导出、阅读与设置"])
        let blocks = engine.blocks(of: guide)
        #expect(blocks.count == 21)
        // Collected blocks lead back to their reply.
        let collected = blocks.filter { $0.sourceNodeID != nil }
        #expect(!collected.isEmpty)
        for block in collected {
            #expect(engine.sourceNode(of: block)?.text == engine.versions(of: block).first?.text)
        }
        // One block was edited (two versions, the edit on show), one removed.
        let edited = try #require(blocks.first { engine.versions(of: $0).count == 2 })
        #expect(engine.text(of: edited).contains("改写过"))
        #expect(guide.manuscriptBlocks?.filter { $0.deletedAt != nil }.count == 1)
        // The log, newest first, ends with a milestone; the summary is current.
        let log = engine.events(of: guide)
        #expect(log.first?.kind == .milestone && log.first?.note == "使用指南第一版")
        #expect(Set(log.map(\.kind)) == [.write, .mark, .collect, .edit, .delete, .milestone])
        #expect(guide.manuscriptSummary?.isEmpty == false)
        #expect(!engine.manuscriptSummaryIsStale(guide))
        // The compression example is a checkpoint.
        let compression = try #require(guide.sortedConversations.first { $0.title.hasPrefix("6 ·") })
        let path = engine.visiblePath(of: compression)
        #expect(path.contains { $0.isCheckpoint })
    }

    @Test func theEnglishEditionMirrorsTheChineseOne() async throws {
        let h = Harness()
        let context = h.container.mainContext
        let guide = try #require(try SampleContent.addTutorial(context, engine: h.engine, language: "en"))
        let engine = h.engine

        let all = try projects(h)
        #expect(all.prefix(2).map(\.name) == ["User Guide", "Sample: Fog Harbor"])
        #expect(!all.contains { $0.name == "使用指南" || $0.name == "示例：雾港" })
        // The same thirteen topics, under the same numbers.
        let titles = guide.sortedConversations.map(\.title)
        #expect(titles.count == 13)
        #expect(titles.enumerated().allSatisfy { $1.hasPrefix("\($0 + 1) · ") })
        #expect(engine.blocks(of: guide).count == 21)
        #expect(engine.outline(of: guide).count == 6)
        // It says plainly that the prompts are still Chinese.
        let start = try #require(guide.sortedConversations.first)
        #expect(start.nodes?.contains { $0.text.contains("English support is not complete yet") } == true)
        // Its asset example references the English assets, not the Chinese ones.
        let assetChapter = try #require(guide.sortedConversations.first { $0.title.hasPrefix("8 ·") })
        let referencing = try #require(assetChapter.nodes?.first { $0.text.contains(AssetMarkers.open) })
        #expect(engine.displayText(referencing) == "@Lin Yanqiu goes back to @Fog Harbor Old Town for the first night. Where does he go first?")
        let assets = try context.fetch(FetchDescriptor<Asset>()).map(\.name)
        #expect(!assets.contains("林砚秋") && assets.contains("Lin Yanqiu"))
        // The sample: nine conversations and a manuscript in two acts.
        #expect(all[1].sortedConversations.count == 9)
        #expect(engine.outline(of: all[1]).map { engine.text(of: $0) } == ["Act One: The Rainy Night", "Act Two: The Docks"])
    }

    @Test func testDataReplacesEverything() async throws {
        let h = Harness()
        await h.send("会被替换掉")
        h.engine.collect(h.node("回复1")!)
        try SampleContent.replaceContent(h.container.mainContext, engine: h.engine, language: "zh")

        let context = h.container.mainContext
        let names = try projects(h).map(\.name)
        #expect(names == ["使用指南", "示例：雾港", "测试：边界情况", "测试：盐与星图", "测试：空项目"])
        let texts = try context.fetch(FetchDescriptor<BlockVersion>()).map(\.text)
        #expect(!texts.contains("回复1"))
        let nodes = try context.fetch(FetchDescriptor<MessageNode>())
        #expect(nodes.allSatisfy { $0.text != "会被替换掉" })
        let providers = try context.fetchCount(FetchDescriptor<ProviderConfig>())
        #expect(providers == 1)
    }
}
