import Foundation
import InkstoneKit
import Testing
@testable import Inkstone

@MainActor
@Suite(.serialized) struct CompressionTests {
    @Test func manualCompressionReusesTheConversationAndNamesTheKeptMessage() async {
        let h = Harness()
        await h.send("一")
        await h.send("二")
        h.engine.compress(upTo: h.node("回复1")!)
        await h.engine.settle()
        #expect(h.node("回复1")?.contextSummary == "前情提要1")
        let request = h.llm.requests(.compression).last!
        // Same prefix as the conversation (cache), then the instruction.
        #expect(request.messages.dropLast().map(\.text) == ["一", "回复1", "二", "回复2"])
        #expect(request.messages.last?.text.contains("以「二」开头") == true)
        #expect(request.model == "claude-opus-5-5")
        #expect(h.engine.activeCheckpoint(of: h.conversation)?.text == "回复1")
    }

    @Test func laterRequestsStartFromTheCheckpoint() async {
        let h = Harness()
        await h.send("一")
        await h.send("二")
        h.engine.compress(upTo: h.node("回复1")!)
        await h.engine.settle()
        await h.send("三")
        let sent = h.llm.requests(.main).last!.messages.map(\.text)
        #expect(sent.count == 4)
        #expect(sent[0].contains("<story_so_far>") && sent[0].contains("前情提要1"))
        #expect(Array(sent.dropFirst()) == ["二", "回复2", "三"])
        #expect(h.head?.contextCheckpointID == h.node("回复1")?.id)
        #expect(h.head?.contextRawCount == 3)
    }

    @Test func siblingBranchesShareTheCheckpoint() async {
        let h = Harness()
        await h.send("一")
        await h.send("二")
        h.engine.compress(upTo: h.node("回复1")!)
        await h.engine.settle()
        h.engine.regenerate(h.node("回复2")!)
        await h.engine.settle()
        #expect(h.llm.requests(.main).last!.messages.dropFirst().map(\.text) == ["二"])
        #expect(h.head?.contextCheckpointID == h.node("回复1")?.id)
    }

    @Test func compressingAgainFoldsInTheEarlierSummary() async {
        let h = Harness()
        await h.send("一")
        await h.send("二")
        h.engine.compress(upTo: h.node("回复1")!)
        await h.engine.settle()
        await h.send("三")
        h.engine.compress(upTo: h.node("回复2")!)
        await h.engine.settle()
        let request = h.llm.requests(.compression).last!.messages.map(\.text)
        #expect(request[0].contains("前情提要1"))                   // starts from the old checkpoint
        #expect(request.contains("二") && !request.contains("一"))
        #expect(h.engine.activeCheckpoint(of: h.conversation)?.text == "回复2")
        // An earlier node than the active checkpoint can't be compressed.
        h.engine.compress(upTo: h.node("回复1")!)
        await h.engine.settle()
        #expect(h.llm.requests(.compression).count == 2)
    }

    @Test func removingACheckpointSendsTheOriginalAgain() async {
        let h = Harness()
        await h.send("一")
        h.engine.compress(upTo: h.node("回复1")!)
        await h.engine.settle()
        h.engine.removeCompression(h.node("回复1")!)
        await h.send("二")
        #expect(h.llm.requests(.main).last!.messages.map(\.text) == ["一", "回复1", "二"])
        #expect(h.head?.contextCheckpointID == nil)
    }

    @Test func failureLeavesNoCheckpoint() async {
        let h = Harness(llm: FakeLLM { kind, request, count in
            kind == .compression ? .init(error: .api("overloaded")) : FakeLLM.standard(kind, request, count)
        })
        await h.send("一")
        h.engine.compress(upTo: h.head!)
        await h.engine.settle()
        #expect(h.node("回复1")?.contextSummary == nil)
        #expect(h.engine.compressionErrors[h.conversation.id] == "overloaded")
        #expect(!h.engine.compressing.contains(h.conversation.id))
    }

    @Test func autoCompressionKeepsTheRecentTail() async {
        // Third reply reports 900 tokens of context against a 1,000 budget → compress, keeping ~300.
        let h = Harness(llm: FakeLLM { kind, request, count in
            guard kind == .main else { return FakeLLM.standard(kind, request, count) }
            return .init(events: [.textDelta("回复\(count + 1)"),
                                  .usage(TokenUsage(input: count == 2 ? 900 : 100, output: 20)), .stopReason("end_turn")])
        })
        h.defaults.set(1_000, forKey: CompressionSettings.budgetKey)
        let long = String(repeating: "雨", count: 400)          // ≈ 360 tokens each
        await h.send("甲" + long)
        await h.send("乙" + long)
        #expect(h.llm.requests(.compression).isEmpty)
        await h.send("丙" + long)
        #expect(h.llm.requests(.compression).count == 1)
        // Checkpoint on 回复2: the newest exchange (丙…, 回复3) stays verbatim.
        #expect(h.node("回复2")?.contextSummary == "前情提要1")
        #expect(h.llm.requests(.compression).last!.messages.last!.text.contains("以「丙"))
    }

    @Test func autoCompressionCanBeTurnedOff() async {
        let h = Harness(llm: FakeLLM { kind, request, count in
            kind == .main ? .init(events: [.textDelta("回复"), .usage(TokenUsage(input: 5_000, output: 20))])
                          : FakeLLM.standard(kind, request, count)
        })
        h.defaults.set(1_000, forKey: CompressionSettings.budgetKey)
        h.defaults.set(false, forKey: CompressionSettings.autoKey)
        await h.send("一")
        #expect(h.llm.requests(.compression).isEmpty)
    }

    @Test func spendIsRecordedPerConversation() async {
        let h = Harness(aux: true)
        await h.send("一")
        // 4 aux requests × (100 in × $1/M + 20 out × $2/M + 30 cache read × $1/M).
        #expect(abs(h.conversation.auxCost - 4 * (100e-6 + 40e-6 + 30e-6)) < 1e-12)
        h.engine.compress(upTo: h.head!)
        await h.engine.settle()
        #expect(abs(h.conversation.compressionCost - (100e-6 + 40e-6 + 30e-6)) < 1e-12)
    }

    @Test func contextUsageMatchesTheReportedCount() async {
        let h = Harness()
        await h.send("一")
        let usage = h.engine.contextUsage(of: h.conversation)
        #expect(usage.measured == 150)                            // 100 + 30 cache + 20 out
        #expect(usage.total == 150)
        #expect(usage.limit == CompressionSettings.defaultBudget)
        #expect(usage.rawCount == 2)
    }
}
