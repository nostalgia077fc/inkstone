import Foundation
import InkstoneKit
import SwiftData
import Testing
@testable import Inkstone

@MainActor
@Suite struct ConversationReferenceTests {
    /// A second conversation in the harness project, with one exchange.
    private func chapter(_ h: Harness, _ title: String = "第一章", saying text: String = "@陈默出场") async -> Conversation {
        let other = Conversation(project: h.project, providerID: h.provider.id, model: "")
        h.container.mainContext.insert(other)
        h.engine.send(text, in: other)
        await h.engine.settle()
        other.title = title
        return other
    }

    private func lastMain(_ h: Harness) -> String {
        h.llm.requests(.main).last?.messages.map(\.text).joined(separator: "\n---\n") ?? ""
    }

    @Test func aSnapshotIsMadeWhenSendingAndReusedWhileNothingChanged() async throws {
        let h = Harness()
        let chen = h.engine.createAsset(title: "陈默", text: "码头搬运工。")
        let source = await chapter(h)
        #expect(h.engine.mentionCompletions(for: "第一", in: h.conversation).map(\.name) == ["第一章"])
        if case .conversation(_, current: nil)? = h.engine.pendingReferences(in: "接着@第一章写", from: h.conversation).first {
        } else { Issue.record("expected a conversation still to compress") }

        try await h.engine.sendWithConversationReferences("接着@第一章写", in: h.conversation)
        await h.engine.settle()

        #expect(h.llm.requests(.compression).count == 1)
        let asset = try #require(h.engine.snapshotAsset(of: source))
        #expect(asset.name == "前情：第一章")
        let version = try #require(asset.currentVersion)
        #expect(version.sourceNodeID == h.engine.visiblePath(of: source).last?.id)
        #expect(version.text == AssetMarkers.marker(chen.currentVersion!.id) + "\n\n前情提要：\n前情提要1")
        // The source conversation itself is not compressed.
        #expect((source.nodes ?? []).allSatisfy { $0.contextSummary == nil })

        let user = try #require(h.path.first)
        #expect(AssetMarkers.references(in: user.text) == [version.id])
        #expect(h.engine.displayText(user) == "接着@前情：第一章写")
        #expect(lastMain(h).contains("接着@前情：第一章写\n\n【素材：前情：第一章 · 第 1 版】\n【素材：陈默 · 第 1 版】\n码头搬运工。\n【素材结束】\n\n前情提要：\n前情提要1\n【素材结束】"))

        // Nothing new in the source: the same version, no second compression.
        if case let .conversation(_, current?)? = h.engine.pendingReferences(in: "@第一章", from: h.conversation).first {
            #expect(current.id == version.id)
        } else { Issue.record("expected the current snapshot") }
        try await h.engine.sendWithConversationReferences("@第一章再看一眼", in: h.conversation)
        await h.engine.settle()
        #expect(h.llm.requests(.compression).count == 1)
        #expect(lastMain(h).contains("（素材「前情：第一章」第 1 版，见前文）"))

        // The source moves on: the next @ makes version 2.
        h.engine.send("陈默走了", in: source)
        await h.engine.settle()
        try await h.engine.sendWithConversationReferences("@第一章后来呢", in: h.conversation)
        await h.engine.settle()
        #expect(h.llm.requests(.compression).count == 2)
        #expect(asset.sortedVersions.map(\.number) == [1, 2])
        #expect(AssetMarkers.references(in: h.path.last(where: { $0.role == .user })!.text) == [asset.currentVersion!.id])
    }

    @Test func snapshotsAreReadOnlyAndCanBeReferencedByName() async throws {
        let h = Harness()
        h.engine.createAsset(title: "陈默", text: "x")
        let source = await chapter(h)
        try await h.engine.sendWithConversationReferences("@第一章", in: h.conversation)
        await h.engine.settle()
        let asset = try #require(h.engine.snapshotAsset(of: source))
        #expect(!h.engine.saveAssetVersion(asset, title: "前情：第一章", text: "改过"))
        #expect(asset.versions?.count == 1)
        // `@前情：第一章` is a plain asset reference: reused as is, nothing compressed.
        await h.send("@前情：第一章接着")
        #expect(h.llm.requests(.compression).count == 1)
        #expect(AssetMarkers.references(in: h.path.last(where: { $0.role == .user })!.text) == [asset.currentVersion!.id])
    }

    @Test func aCheckpointAtTheHeadIsReused() async throws {
        let h = Harness()
        h.engine.createAsset(title: "陈默", text: "x")
        let source = await chapter(h)
        let head = try #require(h.engine.visiblePath(of: source).last)
        h.engine.compress(upTo: head)
        await h.engine.settle()
        #expect(h.llm.requests(.compression).count == 1)

        try await h.engine.sendWithConversationReferences("@第一章", in: h.conversation)
        await h.engine.settle()
        #expect(h.llm.requests(.compression).count == 1)
        #expect(h.engine.snapshotAsset(of: source)?.currentVersion?.text.hasSuffix("前情提要：\n前情提要1") == true)
    }

    @Test func onlyThisProjectsConversationsAndAssetsWinTies() async throws {
        let h = Harness()
        h.engine.createAsset(title: "陈默", text: "x")
        let source = await chapter(h)
        let elsewhere = Conversation(project: Project(name: "别的项目"), providerID: h.provider.id, model: "")
        h.container.mainContext.insert(elsewhere)
        elsewhere.title = "第二章"
        #expect(h.engine.referenceableConversations(from: h.conversation).map(\.id) == [source.id])

        // An asset with the same title as the conversation: the asset is meant.
        let same = h.engine.createAsset(title: "第一章", text: "大纲里的第一章")
        try await h.engine.sendWithConversationReferences("@第一章", in: h.conversation)
        await h.engine.settle()
        #expect(h.llm.requests(.compression).isEmpty)
        #expect(AssetMarkers.references(in: h.path.first!.text) == [same.currentVersion!.id])
    }

    @Test func aFailedCompressionSendsNothing() async throws {
        let llm = FakeLLM { kind, request, count in
            kind == .compression ? FakeLLM.Reply(error: .http(status: 401, message: "no key")) : FakeLLM.standard(kind, request, count)
        }
        let h = Harness(llm: llm)
        h.engine.createAsset(title: "陈默", text: "x")
        let source = await chapter(h)
        await #expect(throws: ProviderError.self) {
            try await h.engine.sendWithConversationReferences("@第一章", in: h.conversation)
        }
        #expect(h.path.isEmpty)
        #expect(h.engine.snapshotAsset(of: source) == nil)
        #expect(!h.engine.compressing.contains(source.id))
    }

    @Test func aDraftStaysWithItsConversationUntilItIsSent() async {
        let h = Harness()
        let other = Conversation(project: h.project, providerID: h.provider.id, model: "")
        h.container.mainContext.insert(other)
        h.engine.drafts[h.conversation.id] = "第一句"
        h.engine.drafts[other.id] = "别处的草稿"

        h.engine.sendDraft(in: h.conversation)
        await h.engine.settle()
        #expect(h.path.first?.text == "第一句")
        #expect(h.engine.drafts[h.conversation.id] == nil)
        #expect(h.engine.drafts[other.id] == "别处的草稿")

        // Nothing to send: nothing happens.
        h.engine.drafts[h.conversation.id] = "  \n"
        h.engine.sendDraft(in: h.conversation)
        await h.engine.settle()
        #expect(h.llm.requests(.main).count == 1)
    }

    @Test func aDraftMentioningAConversationStaysWhenItsSnapshotFails() async {
        let llm = FakeLLM { kind, request, count in
            kind == .compression ? FakeLLM.Reply(error: .http(status: 401, message: "no key")) : FakeLLM.standard(kind, request, count)
        }
        let h = Harness(llm: llm)
        _ = await chapter(h)
        h.engine.drafts[h.conversation.id] = "接着@第一章写"
        h.engine.sendDraft(in: h.conversation)
        #expect(h.engine.preparingSends[h.conversation.id] == ["第一章"])
        await h.engine.settle()
        #expect(h.engine.preparingSends[h.conversation.id] == nil)
        #expect(h.engine.drafts[h.conversation.id] == "接着@第一章写")
        #expect(h.engine.sendErrors[h.conversation.id]?.contains("no key") == true)
        #expect(h.path.isEmpty)

        // Once it works, the draft is sent and the error goes.
        let ok = Harness()
        _ = await chapter(ok)
        ok.engine.drafts[ok.conversation.id] = "接着@第一章写"
        ok.engine.sendErrors[ok.conversation.id] = "旧的错误"
        ok.engine.sendDraft(in: ok.conversation)
        await ok.engine.settle()
        #expect(ok.engine.drafts[ok.conversation.id] == nil)
        #expect(ok.engine.sendErrors[ok.conversation.id] == nil)
        #expect(ok.engine.displayText(ok.path.first!) == "接着@前情：第一章写")
    }
}
