import Foundation
import InkstoneKit
import SwiftData
import Testing
@testable import Inkstone

@MainActor
@Suite struct ProjectExportTests {
    /// A project with two branches, an asset reference, a conversation snapshot and a manuscript.
    private func sample(_ h: Harness) async throws -> (chen: Asset, snapshot: Asset) {
        let chen = h.engine.createAsset(title: "陈默", text: "码头搬运工。")
        _ = h.engine.saveAssetVersion(chen, title: "陈默", text: "码头搬运工，左手有疤。")
        h.conversation.title = "第一章"
        await h.send("@陈默出场")
        h.engine.regenerate(try #require(h.head))
        await h.engine.settle()
        let other = Conversation(project: h.project, providerID: h.provider.id, model: "")
        h.container.mainContext.insert(other)
        try await h.engine.sendWithConversationReferences("接着@第一章写", in: other)
        await h.engine.settle()
        other.title = "第二章"
        let snapshot = try #require(h.engine.snapshotAsset(of: h.conversation))

        let heading = try #require(h.engine.write("第一章 雨夜", in: h.project))
        h.engine.toggleStructure(heading)
        _ = h.engine.collect(try #require(h.head))
        let removed = try #require(h.engine.write("删掉的一段", in: h.project))
        h.engine.remove(removed)
        let mine = try #require(h.engine.write("我写的**一段**。", in: h.project))
        h.engine.edit(mine, newText: "我写的**一段**，改过。")
        h.project.manuscriptSummary = "陈默回到雾港。"
        return (chen, snapshot)
    }

    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "inkstone-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func manuscriptDocumentUsesShownVersionsAndSkipsRemovedBlocks() async throws {
        let h = Harness()
        _ = try await sample(h)
        let markdown = h.engine.manuscriptDocument(of: h.project, format: .markdown, includeSummary: true, includeSources: true)
        #expect(markdown.hasPrefix("# 测试项目\n\n> 陈默回到雾港。\n\n---\n\n## 第一章 雨夜\n\n> 作者撰写\n\n回复2\n\n> 来源：「第一章」"))
        #expect(markdown.hasSuffix("我写的**一段**，改过。\n\n> 作者撰写\n"))
        #expect(!markdown.contains("删掉的一段"))

        let plain = h.engine.manuscriptDocument(of: h.project, format: .plainText, includeSummary: false, includeSources: false)
        #expect(plain == "测试项目\n\n\n第一章 雨夜\n\n\n回复2\n\n我写的一段，改过。\n")
    }

    @Test func aProjectExportsAsAFolder() async throws {
        let h = Harness()
        let (chen, snapshot) = try await sample(h)
        let folder = try h.engine.exportProject(h.project, into: try temporaryFolder())
        #expect(folder.lastPathComponent == "测试项目")
        let files = FileManager.default
        #expect(files.fileExists(atPath: folder.appending(path: "主稿.md").path))
        let branch1 = try String(contentsOf: folder.appending(path: "对话/第一章/分支 1.md"), encoding: .utf8)
        let branch2 = try String(contentsOf: folder.appending(path: "对话/第一章/分支 2.md"), encoding: .utf8)
        #expect(branch1.contains("@陈默出场") && branch1.contains("回复1") && !branch1.contains("（当前分支）"))
        #expect(branch2.contains("回复2") && branch2.contains("（当前分支）"))
        #expect(files.fileExists(atPath: folder.appending(path: "对话/第二章/分支 1.md").path))
        let asset = try String(contentsOf: folder.appending(path: "素材/陈默.md"), encoding: .utf8)
        #expect(asset == "# 陈默\n\n码头搬运工，左手有疤。\n")

        let archive = try ChatEngine.readArchive(at: folder)
        #expect(archive.format == "inkstone-project" && archive.version == 1 && archive.schemaVersion == "9.0.0")
        #expect(archive.conversations.map(\.title) == ["第一章", "第二章"])
        #expect(archive.manuscriptBlocks.count == 3)
        #expect(Set(archive.assets.map(\.id)) == [chen.id, snapshot.id])
        #expect(archive.assets.first { $0.id == chen.id }?.versions.count == 2)
        #expect(archive.providers.map(\.id) == [h.provider.id])
        // Dates come back exactly.
        let node = try #require(h.head)
        #expect(archive.conversations[0].nodes.first { $0.id == node.id }?.createdAt == node.createdAt)
    }

    @Test func thinkingGoesIntoBranchMarkdownOnlyWhenAsked() async throws {
        let h = Harness()
        await h.send("开头")
        let reply = try #require(h.head)
        reply.thinking = "先想天气。\n\n再想@人物"
        let without = try h.engine.exportProject(h.project, into: try temporaryFolder())
        let with = try h.engine.exportProject(h.project, into: try temporaryFolder(), includeThinking: true)
        let name = "对话/\(h.conversation.displayTitle)/分支 1.md"
        let plain = try String(contentsOf: without.appending(path: name), encoding: .utf8)
        let full = try String(contentsOf: with.appending(path: name), encoding: .utf8)
        #expect(!plain.contains("思考过程") && !plain.contains("先想天气"))
        #expect(full.contains("> **思考过程**\n>\n> 先想天气。\n>\n> 再想@人物\n\n\(reply.text)"))
        // project.json has the thinking either way.
        let archive = try ChatEngine.readArchive(at: without)
        #expect(archive.conversations[0].nodes.contains { $0.thinking == reply.thinking })
    }

    @Test func importingOnTheSameMacMakesACopyAndReusesAssets() async throws {
        let h = Harness()
        let (chen, _) = try await sample(h)
        let folder = try h.engine.exportProject(h.project, into: try temporaryFolder())
        let assetsBefore = try h.container.mainContext.fetchCount(FetchDescriptor<Asset>())

        let result = try h.engine.importProject(from: folder)
        let copy = result.project
        #expect(copy.id != h.project.id && copy.name == "测试项目")
        #expect(result.conversations == 2)
        #expect(Set(result.reused) == ["陈默", "前情：第一章"] && result.added.isEmpty && result.renamed.isEmpty)
        #expect(result.providersAdded.isEmpty)
        #expect(try h.container.mainContext.fetchCount(FetchDescriptor<Asset>()) == assetsBefore)

        let original = try #require(h.engine.exportedConversations(of: h.project).first)
        let imported = try #require(h.engine.exportedConversations(of: copy).first)
        #expect(imported.id != original.id)
        #expect(h.engine.visiblePath(of: imported).map(\.text) == h.engine.visiblePath(of: original).map(\.text))
        #expect(h.engine.tree(of: imported).leaves.count == 2)
        #expect(Set((imported.nodes ?? []).map(\.id)).isDisjoint(with: (original.nodes ?? []).map(\.id)))
        #expect(AssetMarkers.references(in: h.engine.visiblePath(of: imported)[0].text) == [chen.currentVersion!.id])

        // The collected block points at the copy's reply; the events at the copy's blocks.
        let block = try #require(h.engine.blocks(of: copy).first { $0.sourceNodeID != nil })
        #expect(h.engine.sourceNode(of: block)?.conversation?.id == imported.id)
        #expect(h.engine.text(of: try #require(h.engine.blocks(of: copy).last)) == "我写的**一段**，改过。")
        let blockIDs = Set(h.engine.blocks(of: copy).map(\.id))
        #expect(h.engine.events(of: copy).contains { $0.blockID.map(blockIDs.contains) == true })
        #expect(h.engine.manuscriptDocument(of: copy, format: .markdown, includeSummary: true, includeSources: true)
            == h.engine.manuscriptDocument(of: h.project, format: .markdown, includeSummary: true, includeSources: true))
    }

    @Test func importingElsewhereAddsAssetsProvidersAndMissingSettings() async throws {
        let h = Harness()
        let (chen, snapshot) = try await sample(h)
        h.defaults.set("自己的写作规范", forKey: PromptSettings.textKey)
        h.defaults.set(false, forKey: PromptSettings.familyNotesKey)
        let folder = try h.engine.exportProject(h.project, into: try temporaryFolder())

        let other = Harness()
        other.defaults.set("这台 Mac 的规范", forKey: PromptSettings.textKey)
        let result = try other.engine.importProject(from: folder)
        #expect(Set(result.added) == ["陈默", "前情：第一章"])
        #expect(result.providersAdded == ["Fake"])
        #expect(result.promptSettings == ["按模型系列调整：关闭"])
        #expect(other.defaults.string(forKey: PromptSettings.textKey) == "这台 Mac 的规范")
        #expect(other.engine.asset(id: chen.id)?.sortedVersions.map(\.id) == chen.sortedVersions.map(\.id))
        let copiedSnapshot = try #require(other.engine.asset(id: snapshot.id))
        let second = try #require(other.engine.exportedConversations(of: result.project).first { $0.title == "第一章" })
        #expect(copiedSnapshot.sourceConversationID == second.id)
        #expect(other.engine.snapshotAsset(of: second)?.id == snapshot.id)
    }

    @Test func aDivergedAssetIsImportedAsARenamedCopy() async throws {
        let h = Harness()
        let (chen, snapshot) = try await sample(h)
        let folder = try h.engine.exportProject(h.project, into: try temporaryFolder())

        // The other Mac has 陈默's first version, then its own second one.
        let other = Harness()
        let local = Asset(name: "陈默")
        local.id = chen.id
        other.container.mainContext.insert(local)
        let v1 = try #require(chen.sortedVersions.first)
        let mine = AssetVersion(number: 1, title: v1.title, text: v1.text, asset: local)
        mine.id = v1.id
        other.container.mainContext.insert(mine)
        _ = other.engine.saveAssetVersion(local, title: "陈默", text: "另一台 Mac 上改的")

        let result = try other.engine.importProject(from: folder)
        #expect(result.renamed.map(\.from) == ["陈默"] && result.renamed.map(\.to) == ["陈默 2"])
        // The snapshot's title isn't taken here, so it keeps it (under new UUIDs, see below).
        #expect(result.added == ["前情：第一章"])
        let copy = try #require(other.engine.libraryAssets().first { $0.name == "陈默 2" })
        let imported = Array(copy.sortedVersions.prefix(chen.sortedVersions.count))
        #expect(copy.id != chen.id && imported.map(\.text) == chen.sortedVersions.map(\.text))
        #expect(Set(copy.sortedVersions.map(\.id)).isDisjoint(with: chen.sortedVersions.map(\.id)))
        // The new title is a version of its own, so new references read 「陈默 2」.
        #expect(copy.sortedVersions.count == chen.sortedVersions.count + 1)
        #expect(copy.currentVersion?.title == "陈默 2" && copy.currentVersion?.text == chen.currentVersion?.text)
        // The snapshot referenced 陈默, so it had to be renumbered too; the text still reads the same.
        #expect(other.engine.asset(id: snapshot.id) == nil)
        let user = try #require(other.engine.exportedConversations(of: result.project).first { $0.title == "第一章" }
            .flatMap { other.engine.visiblePath(of: $0).first })
        #expect(AssetMarkers.references(in: user.text) == [imported.last!.id])
        #expect(other.engine.displayText(user) == "@陈默出场")
        #expect(local.sortedVersions.count == 2)
    }

    @Test func anAssetThisMacIsBehindOnGetsTheMissingVersions() async throws {
        let h = Harness()
        let (chen, _) = try await sample(h)
        let folder = try h.engine.exportProject(h.project, into: try temporaryFolder())

        let other = Harness()
        let local = Asset(name: "陈默")
        local.id = chen.id
        other.container.mainContext.insert(local)
        let v1 = try #require(chen.sortedVersions.first)
        let mine = AssetVersion(number: 1, title: v1.title, text: v1.text, asset: local)
        mine.id = v1.id
        mine.createdAt = v1.createdAt
        other.container.mainContext.insert(mine)

        let result = try other.engine.importProject(from: folder)
        #expect(result.extended == ["陈默"])
        #expect(local.sortedVersions.map(\.id) == chen.sortedVersions.map(\.id))
    }

    @Test func aNameAloneDoesNotMakeTheSameAsset() async throws {
        let h = Harness()
        let (chen, _) = try await sample(h)
        let folder = try h.engine.exportProject(h.project, into: try temporaryFolder())

        let other = Harness()
        let unrelated = other.engine.createAsset(title: "陈默", text: "同名的另一个人")
        let result = try other.engine.importProject(from: folder)
        #expect(result.renamed.map(\.to) == ["陈默 2"])
        #expect(other.engine.asset(id: chen.id)?.name == "陈默 2")
        #expect(unrelated.sortedVersions.map(\.text) == ["同名的另一个人"])
    }

    @Test func newerFormatsAndOtherFilesAreRefused() throws {
        let folder = try temporaryFolder()
        let file = folder.appending(path: "project.json")
        try Data(#"{"format":"inkstone-project","version":2}"#.utf8).write(to: file)
        #expect(throws: ProjectImportError.self) { try ChatEngine.readArchive(at: folder) }
        do { _ = try ChatEngine.readArchive(at: folder) } catch let ProjectImportError.newerFormat(version) {
            #expect(version == 2)
        } catch { Issue.record("unexpected \(error)") }

        try Data(#"{"hello":1}"#.utf8).write(to: file)
        #expect(throws: ProjectImportError.self) { try ChatEngine.readArchive(at: folder) }
        #expect(throws: ProjectImportError.self) { try ChatEngine.readArchive(at: try temporaryFolder()) }
    }

    @Test func aFailedImportLeavesEverythingAsItWas() async throws {
        let h = Harness()
        _ = try await sample(h)
        var archive = h.engine.projectArchive(of: h.project)
        // Corrupt: the same asset twice, with different text under the same version UUIDs.
        var twin = archive.assets[0]
        twin.id = UUID()
        twin.versions = twin.versions.map { var v = $0; v.text += "（篡改）"; return v }
        archive.assets.append(twin)

        let other = Harness()
        let projects = try other.container.mainContext.fetchCount(FetchDescriptor<Project>())
        #expect(throws: ProjectImportError.self) { try other.engine.importProject(archive) }
        #expect(try other.container.mainContext.fetchCount(FetchDescriptor<Project>()) == projects)
        #expect(try other.container.mainContext.fetchCount(FetchDescriptor<Asset>()) == 0)
        #expect(try other.container.mainContext.fetchCount(FetchDescriptor<MessageNode>()) == 0)
        #expect(try other.container.mainContext.fetchCount(FetchDescriptor<ProviderConfig>()) == 1)
    }
}
