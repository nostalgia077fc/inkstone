import Foundation
import InkstoneKit
import Testing
@testable import Inkstone

@MainActor
@Suite(.serialized) struct BranchingTests {
    @Test func sendAddsUserAndReplyOnThePath() async {
        let h = Harness()
        await h.send("写开头")
        #expect(h.path.map(\.text) == ["写开头", "回复1"])
        let reply = h.head!
        #expect(reply.role == .assistant)
        #expect(reply.model == "claude-opus-5-5")
        #expect(reply.providerName == "Fake")
        #expect(reply.inputTokens == 100 && reply.outputTokens == 20 && reply.cacheReadTokens == 30)
        #expect(reply.stopReason == "end_turn")
        #expect(reply.errorMessage == nil)
        #expect(reply.durationSeconds > 0)
        #expect(h.conversation.title == "写开头")             // local title from the first message
    }

    @Test func historySentIsOnlyTheCurrentPath() async {
        let h = Harness()
        await h.send("一")
        h.engine.regenerate(h.head!)                         // sibling 回复2, not on the next path
        await h.engine.settle()
        await h.send("二")
        let last = h.llm.requests(.main).last!
        #expect(last.messages.map(\.text) == ["一", "回复2", "二"])
    }

    @Test func regenerateMakesASiblingAndSwitchingRemembersLeaves() async {
        let h = Harness()
        await h.send("一")
        let first = h.head!
        await h.send("二")                                   // first branch goes deeper: 一 → 回复1 → 二 → 回复2
        h.engine.regenerate(first)                           // 回复3, sibling of 回复1
        await h.engine.settle()
        #expect(h.path.map(\.text) == ["一", "回复3"])
        #expect(h.engine.siblings(of: first).count == 2)

        // Back to the first sibling: lands on that branch's remembered leaf, not on 回复1.
        h.engine.switchSibling(of: h.head!, by: -1)
        #expect(h.path.map(\.text) == ["一", "回复1", "二", "回复2"])
        h.engine.switchSibling(of: first, by: 1)
        #expect(h.path.map(\.text) == ["一", "回复3"])
    }

    @Test func editingAUserMessageForksAndReplies() async {
        let h = Harness()
        await h.send("原文")
        let original = h.node("原文")!
        h.engine.editAndFork(original, newText: "改过的")
        await h.engine.settle()
        #expect(h.path.map(\.text) == ["改过的", "回复2"])
        #expect(h.node("原文") != nil)                       // never overwritten
        #expect(h.engine.tree(of: h.conversation).roots.count == 2)
    }

    @Test func editingAReplyForksWithoutGenerating() async {
        let h = Harness()
        await h.send("一")
        h.engine.editAndFork(h.head!, newText: "手写的回复")
        await h.engine.settle()
        #expect(h.path.map(\.text) == ["一", "手写的回复"])
        #expect(h.head?.providerName == "手动编辑")
        #expect(h.llm.requests(.main).count == 1)
        #expect(h.engine.siblings(of: h.head!).count == 2)
    }

    @Test func rollbackThenSendStartsANewBranch() async {
        let h = Harness()
        await h.send("一")
        await h.send("二")
        let reply1 = h.node("回复1")!
        h.engine.rollback(to: reply1)
        #expect(h.head?.id == reply1.id)
        #expect(h.allNodes.count == 4)                       // nothing deleted
        await h.send("另一个二")
        #expect(h.path.map(\.text) == ["一", "回复1", "另一个二", "回复3"])
        #expect(h.engine.tree(of: h.conversation).children(of: reply1.id).count == 2)
    }

    @Test func generateReplyAnswersAnUnansweredHead() async {
        let h = Harness()
        await h.send("一")
        h.engine.rollback(to: h.node("一")!)
        h.engine.generateReply(in: h.conversation)
        await h.engine.settle()
        #expect(h.path.map(\.text) == ["一", "回复2"])
        // Not on a reply head: does nothing.
        h.engine.generateReply(in: h.conversation)
        await h.engine.settle()
        #expect(h.llm.requests(.main).count == 2)
    }

    @Test func deletingAMiddleMessageRelinksItsChildren() async {
        let h = Harness()
        await h.send("一")
        await h.send("二")
        let reply1 = h.node("回复1")!
        h.engine.deleteMessage(reply1)
        #expect(h.path.map(\.text) == ["一", "二", "回复2"])
        #expect(h.node("二")?.parentID == h.node("一")?.id)
    }

    @Test func deletingTheHeadStepsBack() async {
        let h = Harness()
        await h.send("一")
        h.engine.deleteMessage(h.head!)
        #expect(h.path.map(\.text) == ["一"])
        h.engine.deleteMessage(h.head!)
        #expect(h.path.isEmpty)
        #expect(h.allNodes.isEmpty)
    }

    @Test func deletingFollowsTheRememberedBranch() async {
        let h = Harness()
        await h.send("一")
        let user = h.node("一")!
        h.engine.regenerate(h.head!)                         // 回复1 / 回复2 under 一
        await h.engine.settle()
        h.engine.switchSibling(of: h.head!, by: -1)          // remember 回复1
        h.engine.deleteMessage(user)
        // Both replies become roots; the head stays on the branch that was being read.
        #expect(h.head?.text == "回复1")
        #expect(h.engine.tree(of: h.conversation).roots.count == 2)
    }

    @Test func snapshotRefreshesOnStructuralChange() async {
        let h = Harness()
        let before = h.engine.snapshot(of: h.conversation)
        #expect(before.index.isEmpty)
        await h.send("一")
        let after = h.engine.snapshot(of: h.conversation)
        #expect(after.revision > before.revision)
        #expect(after.nodeCount == 2)
        #expect(h.engine.snapshot(of: h.conversation).revision == after.revision)   // cached
    }
}

@MainActor
@Suite(.serialized) struct GenerationTests {
    @Test func truncatedReplyKeepsTextAndExplains() async {
        let h = Harness(llm: FakeLLM { kind, _, _ in kind == .main ? FakeLLM.text("写到一半", stop: "max_tokens") : .init() })
        await h.send("一")
        #expect(h.head?.text == "写到一半")
        #expect(h.head?.errorMessage?.contains("长度上限") == true)
    }

    @Test func anEmptyReplyIsReported() async {
        // A stream that ends without any text, e.g. a server that ignored `stream: true`.
        let h = Harness(llm: FakeLLM { kind, request, count in
            kind == .main ? FakeLLM.Reply(events: []) : FakeLLM.standard(kind, request, count)
        })
        await h.send("一")
        #expect(h.head?.text == "")
        #expect(h.head?.errorMessage == ChatEngine.emptyReplyMessage)

        // Thinking without any text is still an empty reply.
        let thinking = Harness(llm: FakeLLM { kind, request, count in
            kind == .main ? FakeLLM.Reply(events: [.thinkingDelta("想了想"), .stopReason("end_turn")])
                : FakeLLM.standard(kind, request, count)
        })
        await thinking.send("一")
        #expect(thinking.head?.errorMessage == ChatEngine.emptyReplyMessage)
    }

    @Test(arguments: ["content_filter", "SAFETY", "PROHIBITED_CONTENT", "RECITATION", "blocked: OTHER"])
    func contentFiltersAreReported(_ reason: String) async {
        let h = Harness(llm: FakeLLM { kind, request, count in
            kind == .main ? FakeLLM.text("半句", stop: reason) : FakeLLM.standard(kind, request, count)
        })
        await h.send("一")
        #expect(h.head?.errorMessage?.contains("安全过滤") == true)
        #expect(h.head?.errorMessage?.contains(reason) == true)
        #expect(h.head?.text == "半句")
    }

    @Test func deletingAProviderClearsTheSettingsThatNamedIt() async {
        let h = Harness(aux: true)
        h.defaults.set(h.provider.id.uuidString, forKey: NewConversationSettings.providerKey)
        h.defaults.set("claude-opus-5-5", forKey: NewConversationSettings.modelKey)
        h.engine.deleteProvider(h.provider)
        #expect(h.engine.auxModel() == nil)
        #expect(h.defaults.string(forKey: AuxSettings.modelKey) == nil)
        #expect(h.defaults.string(forKey: NewConversationSettings.providerKey) == nil)

        // The conversation still names it: say so, rather than "no provider yet".
        await h.send("一")
        #expect(h.head?.errorMessage?.contains("已经删除") == true)
    }

    @Test func refusalIsReported() async {
        let h = Harness(llm: FakeLLM { _, _, _ in FakeLLM.text("", stop: "refusal") })
        await h.send("一")
        #expect(h.head?.errorMessage?.contains("拒绝") == true)
    }

    @Test func errorMidStreamKeepsPartialText() async {
        let h = Harness(llm: FakeLLM { _, _, _ in
            .init(events: [.textDelta("前半段")], error: .http(status: 529, message: "overloaded"))
        })
        await h.send("一")
        #expect(h.head?.text == "前半段")
        #expect(h.head?.errorMessage?.contains("529") == true)
    }

    @Test func failedEmptyReplyIsLeftOutOfHistory() async {
        let h = Harness(llm: FakeLLM { _, _, count in
            count == 0 ? .init(error: .api("boom")) : FakeLLM.text("好了")
        })
        await h.send("一")
        #expect(h.head?.errorMessage == "boom")
        await h.send("二")
        #expect(h.llm.requests(.main).last?.messages.map(\.text) == ["一", "二"])
    }

    @Test func stopKeepsPartialTextAndMarksCancelled() async {
        let h = Harness(llm: FakeLLM { _, _, _ in .init(events: [.textDelta("正在写")], hang: true) })
        h.engine.send("一", in: h.conversation)
        await h.waitUntil { !h.llm.requests.isEmpty }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(h.engine.isGenerating(in: h.conversation))
        h.engine.stop(h.conversation)
        await h.engine.settle()
        #expect(!h.engine.isGenerating(in: h.conversation))
        #expect(h.head?.text == "正在写")
        #expect(h.head?.stopReason == "cancelled")
        #expect(h.head?.errorMessage == nil)
    }

    @Test func missingProviderIsExplained() async {
        let h = Harness()
        h.conversation.providerID = nil
        await h.send("一")
        #expect(h.head?.errorMessage?.contains("服务商") == true)
        #expect(h.llm.requests.isEmpty)
    }

    @Test func overrideProviderAndModelOnRegenerate() async {
        let h = Harness()
        await h.send("一")
        let other = ProviderConfig(kind: .openAICompatible, name: "Other")
        h.engine.context.insert(other)
        h.engine.regenerate(h.head!, provider: other, model: "deepseek-v4-pro")
        await h.engine.settle()
        #expect(h.head?.providerName == "Other")
        #expect(h.head?.model == "deepseek-v4-pro")
        #expect(h.llm.requests(.main).last?.model == "deepseek-v4-pro")
    }
}

@MainActor
@Suite(.serialized) struct PromptRecordingTests {
    @Test func replyRecordsThePromptItWasMadeWith() async {
        let h = Harness()
        h.project.stylePrompt = "第一人称，过去时"
        h.conversation.systemPrompt = "主角叫沈迟"
        h.conversation.effort = .high
        await h.send("一")
        let used = h.head?.systemPromptUsed ?? ""
        #expect(used.contains("第一人称，过去时"))
        #expect(used.contains("主角叫沈迟"))
        #expect(used.contains("<writing_guidelines>"))
        #expect(h.head?.effortUsed == "high")
        #expect(h.llm.requests(.main).last?.system == used)
        #expect(h.llm.requests(.main).last?.effort == .high)
    }

    @Test func baseCanBeTurnedOff() async {
        let h = Harness()
        h.defaults.set(false, forKey: PromptSettings.enabledKey)
        h.defaults.set(false, forKey: PromptSettings.familyNotesKey)
        await h.send("一")
        #expect(h.head?.systemPromptUsed == "")
        #expect(h.llm.requests(.main).last?.system == nil)
    }

    @Test func changingThePromptLaterDoesNotRewriteOldReplies() async {
        let h = Harness()
        h.conversation.systemPrompt = "旧说明"
        await h.send("一")
        h.conversation.systemPrompt = "新说明"
        await h.send("二")
        #expect(h.node("回复1")?.systemPromptUsed?.contains("旧说明") == true)
        #expect(h.node("回复2")?.systemPromptUsed?.contains("新说明") == true)
    }
}

@MainActor
@Suite(.serialized) struct AuxiliaryTests {
    @Test func nothingRunsWithoutAnAuxModel() async {
        let h = Harness(aux: false)
        await h.send("一")
        #expect(h.llm.requests.map(\.0) == [.main])
        #expect(h.engine.suggestions[h.conversation.id] == nil)
        #expect(h.head?.summary == nil)
    }

    @Test func firstReplyRunsTheWholePipeline() async {
        let h = Harness(aux: true)
        await h.send("写一个雨夜的开头")
        let kinds = h.llm.requests.map(\.0)
        #expect(Set(kinds) == [.main, .nodeSummary, .pathSummary, .title, .suggestions])
        #expect(h.llm.requests.filter { $0.0 != .main }.allSatisfy { $0.1.model == "aux-model" && $0.1.effort == .low })
        #expect(h.conversation.title == "雨夜旧书店")         // quotes stripped
        #expect(h.head?.summary == "节点摘要1")
        #expect(h.head?.pathSummary == "路径摘要1")
        let suggestions = h.engine.suggestions[h.conversation.id]
        #expect(suggestions?.nodeID == h.head?.id)
        #expect(suggestions?.items == ["继续写", "加一段对白", "放慢节奏"])
    }

    @Test func titleOnlyAfterTheFirstReply() async {
        let h = Harness(aux: true)
        await h.send("一")
        await h.send("二")
        #expect(h.llm.requests(.title).count == 1)
    }

    @Test func aRenamedConversationKeepsItsTitle() async {
        let h = Harness(aux: true)
        h.conversation.title = "我起的名字"
        await h.send("一")
        #expect(h.conversation.title == "我起的名字")
    }

    @Test func renamingWhileTheTitleIsPendingWins() async {
        let h = Harness(aux: true, llm: FakeLLM { kind, request, count in
            var reply = FakeLLM.standard(kind, request, count)
            if kind == .title { reply.delay = .milliseconds(150) }
            return reply
        })
        h.engine.send("一", in: h.conversation)
        await h.waitUntil { h.llm.requests(.title).count == 1 }
        h.conversation.title = "我起的名字"
        await h.engine.settle()
        #expect(h.conversation.title == "我起的名字")
    }

    @Test func pathSummaryBuildsOnThePreviousOne() async {
        let h = Harness(aux: true)
        await h.send("一")
        await h.send("二")
        let second = h.llm.requests(.pathSummary).last!.messages.first!.text
        #expect(second.contains("<已有概要>\n路径摘要1"))
        // Only the steps after the base: the new request and the new reply's node summary.
        #expect(second.contains("作者：二"))
        #expect(second.contains("AI：节点摘要2"))
        #expect(!second.contains("作者：一"))
        #expect(h.head?.pathSummary == "路径摘要2")
    }

    @Test func autoFeaturesCanBeSwitchedOff() async {
        let h = Harness(aux: true)
        h.defaults.set(false, forKey: AuxSettings.autoSummariesKey)
        h.defaults.set(false, forKey: AuxSettings.autoTitlesKey)
        h.defaults.set(false, forKey: AuxSettings.suggestionsKey)
        await h.send("一")
        #expect(h.llm.requests.map(\.0) == [.main])
    }

    @Test func staleSuggestionsAreDropped() async {
        // The first batch is slow; by the time it arrives the user has sent another message.
        let h = Harness(aux: true, llm: FakeLLM { kind, request, count in
            guard kind == .suggestions else { return FakeLLM.standard(kind, request, count) }
            return count == 0
                ? .init(events: [.textDelta("旧建议")], delay: .milliseconds(200))
                : FakeLLM.text("新建议")
        })
        h.engine.send("一", in: h.conversation)
        await h.waitUntil { h.llm.requests(.suggestions).count == 1 }
        await h.send("二")
        let suggestions = h.engine.suggestions[h.conversation.id]
        #expect(suggestions?.items == ["新建议"])
        #expect(suggestions?.nodeID == h.head?.id)
    }

    @Test func sendingClearsSuggestions() async {
        let h = Harness(aux: true, llm: FakeLLM { kind, request, count in
            var reply = FakeLLM.standard(kind, request, count)
            if kind == .main, count == 1 { reply.hang = true }
            return reply
        })
        await h.send("一")
        #expect(h.engine.suggestions[h.conversation.id] != nil)
        h.engine.send("二", in: h.conversation)
        #expect(h.engine.suggestions[h.conversation.id] == nil)
        h.engine.stop(h.conversation)
        await h.engine.settle()
    }

    @Test func aFailedSummaryIsReportedNotSavedAndCanBeRetried() async throws {
        let h = Harness(aux: true, llm: FakeLLM { kind, request, count in
            kind == .nodeSummary && count == 0 ? .init(error: .api("限流")) : FakeLLM.standard(kind, request, count)
        })
        await h.send("一")
        let reply = try #require(h.head)
        #expect(reply.summary == nil && reply.validSummary == nil)
        #expect(h.engine.summaryErrors[reply.id]?.contains("限流") == true)

        h.engine.summarize(reply)
        #expect(h.engine.summaryErrors[reply.id] == nil)
        await h.engine.settle()
        #expect(reply.validSummary == "节点摘要2")
        #expect(h.engine.summaryErrors[reply.id] == nil)
    }

    @Test func anEmptySummaryIsAFailure() async throws {
        let h = Harness(aux: true, llm: FakeLLM { kind, request, count in
            kind == .nodeSummary ? FakeLLM.text("  ") : FakeLLM.standard(kind, request, count)
        })
        await h.send("一")
        let reply = try #require(h.head)
        #expect(reply.summary == nil)
        #expect(h.engine.summaryErrors[reply.id] == ChatEngine.emptyReplyMessage)
    }

    @Test func aFailureStoredAsASummaryBeforeCountsAsNone() async throws {
        let h = Harness(aux: true)
        await h.send("一")
        let first = try #require(h.head)
        first.summary = "（摘要失败：HTTP 429：限流）"
        #expect(first.validSummary == nil)
        first.summary = "(summary failed: HTTP 429: rate limited)"
        first.pathSummary = nil           // so the next path summary starts from the beginning
        #expect(first.validSummary == nil)
        await h.send("二")
        // The next path summary is built from the message itself, not from the stored failure.
        let steps = h.llm.requests(.pathSummary).last?.messages.map(\.text).joined() ?? ""
        #expect(!steps.contains("summary failed") && steps.contains("回复1"))
        #expect(first.summary == "(summary failed: HTTP 429: rate limited)")    // stored data is left alone
    }
}
