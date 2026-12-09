import Foundation
import InkstoneKit
import SwiftData
import Testing
@testable import Inkstone

@MainActor
@Suite struct AssetLibraryTests {
    private func lastMain(_ h: Harness) -> String {
        h.llm.requests(.main).last?.messages.map(\.text).joined(separator: "\n---\n") ?? ""
    }

    @Test func atNameBecomesAPinnedReferenceAndIsExpandedOnce() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "码头搬运工，不爱说话。")
        await h.send("让@陈默在码头出场")

        let user = try #require(h.path.first)
        #expect(AssetMarkers.references(in: user.text) == [chen.currentVersion!.id])
        #expect(h.engine.displayText(user) == "让@陈默在码头出场")
        #expect(lastMain(h).contains("让@陈默在码头出场\n\n【素材：陈默 · 第 1 版】\n码头搬运工，不爱说话。\n【素材结束】"))

        // The same version again: not repeated.
        await h.send("@陈默接着说话")
        let request = lastMain(h)
        #expect(request.components(separatedBy: "【素材：陈默 · 第 1 版】").count == 2)
        #expect(request.contains("@陈默接着说话\n\n（素材「陈默」第 1 版，见前文）"))
        // Nothing the model sees contains the raw marker.
        #expect(!request.contains(AssetMarkers.open))
    }

    @Test func eachReferenceKeepsTheVersionCurrentWhenItWasMade() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "第一版的陈默。")
        await h.send("@陈默出场")
        #expect(h.engine.saveAssetVersion(chen, title: "陈默", text: "第二版的陈默，左手有旧伤。"))
        await h.send("@陈默受伤了")

        let versions = chen.sortedVersions.map(\.id)
        let users = h.path.filter { $0.role == .user }
        #expect(AssetMarkers.references(in: users[0].text) == [versions[0]])
        #expect(AssetMarkers.references(in: users[1].text) == [versions[1]])
        let request = lastMain(h)
        #expect(request.contains("【素材：陈默 · 第 1 版】\n第一版的陈默。"))
        #expect(request.contains("【素材：陈默 · 第 2 版】\n第二版的陈默，左手有旧伤。"))
    }

    @Test func editingKeepsAReferenceAfterTheAssetWasRenamed() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "旧设定。")
        await h.send("@陈默出场")
        let v1 = try #require(chen.currentVersion)
        #expect(h.engine.saveAssetVersion(chen, title: "陈默（改）", text: "新设定。"))
        let user = try #require(h.path.first)

        // The editor shows the title the message was written with; saving keeps that version.
        #expect(h.engine.displayText(user) == "@陈默出场")
        h.engine.editAndFork(user, newText: "@陈默慢慢出场")
        await h.engine.settle()
        let edited = try #require(h.path.first)
        #expect(edited.id != user.id)
        #expect(AssetMarkers.references(in: edited.text) == [v1.id])
        #expect(h.llm.requests(.main).last?.messages.first?.text.contains("【素材：陈默 · 第 1 版】\n旧设定。") == true)
    }

    @Test func editingKeepsAReferenceToAnAssetInTheTrash() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "旧设定。")
        await h.send("@陈默出场")
        let v1 = try #require(chen.currentVersion)
        h.engine.moveToTrash(chen)
        let user = try #require(h.path.first)
        h.engine.editAndFork(user, newText: h.engine.displayText(user) + "，慢慢地")
        await h.engine.settle()
        let edited = try #require(h.path.first)
        #expect(AssetMarkers.references(in: edited.text) == [v1.id])
    }

    @Test func theOldTitleStillMeansTheReferencedVersionWhenAnotherAssetTookIt() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "甲。")
        await h.send("@陈默出场")
        let v1 = try #require(chen.currentVersion)
        #expect(h.engine.saveAssetVersion(chen, title: "陈默（旧）", text: "甲。"))
        let other = h.engine.createAsset(title: "陈默", text: "乙。")
        let user = try #require(h.path.first)
        h.engine.editAndFork(user, newText: "@陈默出场，@陈默（旧）也在")
        await h.engine.settle()
        let edited = try #require(h.path.first)
        // 「@陈默」 is what the editor showed for the old reference; it doesn't switch to the other asset.
        #expect(AssetMarkers.references(in: edited.text) == [v1.id, v1.id])
        #expect(!AssetMarkers.references(in: edited.text).contains(other.currentVersion!.id))
    }

    @Test func aRestoredAssetThatHadToBeRenamedGetsAVersionWithTheNewTitle() async throws {
        let h = Harness()
        let first = h.engine.createAsset(title: "陈默", text: "甲")
        h.engine.moveToTrash(first)
        _ = h.engine.createAsset(title: "陈默", text: "乙")
        h.engine.restore(first)
        #expect(first.name == "陈默 2")
        #expect(first.sortedVersions.map(\.title) == ["陈默", "陈默 2"])
        #expect(first.currentVersion?.text == "甲")
        let resolved = h.engine.resolveReferences("@陈默 2出场")
        #expect(h.engine.displayText(resolved) == "@陈默 2出场")

        // Nothing to rename: no new version.
        h.engine.moveToTrash(first)
        h.engine.restore(first)
        #expect(first.sortedVersions.count == 2)
    }

    @Test func editingAMessageKeepsTheVersionItReferenced() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "旧设定。")
        await h.send("@陈默出场")
        h.engine.saveAssetVersion(chen, title: "陈默", text: "新设定。")
        let user = try #require(h.path.first)

        // The editor shows `@陈默`; saving keeps version 1 for it.
        #expect(h.engine.displayText(user) == "@陈默出场")
        h.engine.editAndFork(user, newText: "@陈默慢慢出场")
        await h.engine.settle()
        let edited = try #require(h.path.first)
        #expect(edited.id != user.id)
        #expect(AssetMarkers.references(in: edited.text) == [chen.sortedVersions[0].id])
    }

    @Test func compressionMovesEarlierAssetsAheadOfTheStorySoFar() async throws {
        let h = Harness()
        h.engine.createAsset(title: "雾港", text: "终年起雾的港口。")
        await h.send("故事发生在@雾港")
        h.engine.compress(upTo: try #require(h.node("回复1")))
        await h.engine.settle()

        let compression = try #require(h.llm.requests(.compression).last)
        #expect(compression.messages.last!.text.contains("素材（「【素材：」和「【素材结束】」之间的内容）会另外原样保留"))

        await h.send("继续")
        let first = try #require(h.llm.requests(.main).last?.messages.first?.text)
        #expect(first.hasPrefix("<assets>"))
        #expect(first.contains("（引入于作者的消息「故事发生在@雾港」）\n【素材：雾港 · 第 1 版】\n终年起雾的港口。"))
        #expect(first.contains("<story_so_far>"))
        let context = h.engine.requestContext(h.path, includeLast: true)
        #expect(context.assets.map(\.beforeCheckpoint) == [true])
    }

    @Test func auxiliaryRequestsSeeNamesNotMarkers() async throws {
        let h = Harness(aux: true)
        h.engine.createAsset(title: "陈默", text: "码头搬运工。")
        await h.send("让@陈默出场")
        let auxTexts = (h.llm.requests(.nodeSummary) + h.llm.requests(.title) + h.llm.requests(.suggestions))
            .flatMap(\.messages).map(\.text)
        #expect(!auxTexts.isEmpty)
        #expect(auxTexts.allSatisfy { !$0.contains(AssetMarkers.open) })
        #expect(auxTexts.contains { $0.contains("让@陈默出场") })
    }

    @Test func titlesStayUniqueAndUnchangedEditsAddNoVersion() throws {
        let h = Harness()
        let first = h.engine.createAsset(title: "陈默", text: "a")
        let second = h.engine.createAsset(title: "陈默", text: "b")
        #expect(second.name == "陈默 2")
        #expect(!h.engine.saveAssetVersion(second, title: "陈默", text: "b"))
        #expect(!h.engine.saveAssetVersion(first, title: "陈默", text: "a"))
        #expect(first.versions?.count == 1)

        h.engine.moveToTrash(first)
        h.engine.saveAssetVersion(second, title: "陈默", text: "b")
        h.engine.restore(first)
        #expect(first.name == "陈默 2")
        #expect(h.engine.libraryAssets().map(\.name) == ["陈默", "陈默 2"])
    }

    @Test func trashedAssetsAreNotOfferedButOldReferencesStillWork() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "码头搬运工。")
        await h.send("@陈默出场")
        h.engine.moveToTrash(chen)
        #expect(h.engine.assetCompletions(for: "陈").isEmpty)
        await h.send("@陈默还在吗")
        // The new message has no reference (nothing to resolve to); the old one still expands.
        #expect(AssetMarkers.references(in: h.path[2].text).isEmpty)
        #expect(lastMain(h).contains("【素材：陈默 · 第 1 版】"))
    }

    @Test func aNewAssetGetsVersionOneOnFirstSaveAndIsDroppedIfCancelled() throws {
        let h = Harness()
        let draft = h.engine.createDraftAsset()
        #expect(h.engine.referenceableAssets().isEmpty)
        h.engine.discardIfNeverSaved(draft)
        #expect(h.engine.libraryAssets().isEmpty)

        let asset = h.engine.createDraftAsset()
        #expect(h.engine.saveAssetVersion(asset, title: "钟楼", text: "钟停在三点十分。"))
        #expect(asset.currentVersion?.number == 1)
        h.engine.discardIfNeverSaved(asset)
        #expect(h.engine.libraryAssets().map(\.name) == ["钟楼"])
    }

    @Test func assetsFromBeforeVersionsGetAFirstVersion() throws {
        let h = Harness()
        let legacy = Asset(name: "旧素材")
        legacy.body = "V8 之前的正文"
        h.container.mainContext.insert(legacy)
        h.engine.migrateLegacyAssets()
        #expect(legacy.currentVersion?.text == "V8 之前的正文")
        #expect(legacy.currentVersion?.title == "旧素材")
        #expect(legacy.body.isEmpty)
    }

    @Test func aNewAssetLeftUnsavedWhenTheAppQuitIsDroppedAtLaunch() throws {
        let h = Harness()
        let draft = h.engine.createDraftAsset()
        try h.container.mainContext.save()
        let saved = h.engine.createAsset(title: "钟楼", text: "钟停在三点十分。")
        h.engine.migrateLegacyAssets()
        #expect(h.engine.asset(id: draft.id) == nil)
        #expect(h.engine.libraryAssets().map(\.id) == [saved.id])
        #expect(saved.sortedVersions.count == 1)
    }

    @Test func referencesAreListedPerAsset() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "x")
        h.engine.createAsset(title: "雾港", text: "y")
        await h.send("@陈默和@雾港")
        await h.send("@陈默")
        #expect(h.engine.references(to: chen).count == 2)
        #expect(h.engine.referencedVersions(in: h.project).map(\.title) == ["陈默", "雾港"])
    }
}
