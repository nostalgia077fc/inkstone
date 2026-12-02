import Testing
@testable import InkstoneKit

@Suite struct WritingPromptTests {
    @Test func families() {
        #expect(ModelFamily.of(model: "claude-opus-5-5", kind: .anthropic) == .claude)
        #expect(ModelFamily.of(model: "anthropic/claude-x", kind: .openAICompatible) == .other)
        #expect(ModelFamily.of(model: "gemini-2.5-pro", kind: .gemini) == .gemini)
        #expect(ModelFamily.of(model: "deepseek-flash", kind: .openAICompatible) == .deepSeek)
        #expect(ModelFamily.of(model: "deepseek-reasoner", kind: .openAICompatible) == .deepSeekReasoner)
        #expect(ModelFamily.of(model: "deepseek-r1", kind: .openAICompatible) == .deepSeekReasoner)
        #expect(ModelFamily.of(model: "gpt-5", kind: .openAICompatible) == .openAI)
        #expect(ModelFamily.of(model: "o3-mini", kind: .openAICompatible) == .openAI)
        #expect(ModelFamily.of(model: "llama3", kind: .openAICompatible) == .other)
    }

    @Test func assemblesLayersInOrder() {
        let assembled = WritingPrompt.assemble(.init(
            base: "BASE", familyNotesEnabled: true, projectName: "雾港", projectStyle: "第三人称",
            conversationInstructions: "写短一点", model: "deepseek-flash", kind: .openAICompatible
        ))
        let text = try! #require(assembled.text)
        let order = ["<writing_guidelines>", "BASE", "DSML", "<project_style name=\"雾港\">", "第三人称",
                     "<conversation_instructions>", "写短一点"].map { text.range(of: $0)!.lowerBound }
        #expect(order == order.sorted())
        #expect(!assembled.deliverInFirstUserMessage)
    }

    @Test func baseOffDropsFamilyNotesToo() {
        let assembled = WritingPrompt.assemble(.init(
            base: nil, familyNotesEnabled: true, projectStyle: "", conversationInstructions: "只有这句",
            model: "gpt-5", kind: .openAICompatible
        ))
        #expect(assembled.text == "<conversation_instructions>\n只有这句\n</conversation_instructions>")
    }

    @Test func emptyEverythingIsNoPrompt() {
        let assembled = WritingPrompt.assemble(.init(
            base: "  ", familyNotesEnabled: false, projectStyle: "", conversationInstructions: "\n",
            model: "x", kind: .openAICompatible
        ))
        #expect(assembled.text == nil)
        let applied = WritingPrompt.apply(assembled, to: [.init(role: .user, text: "hi")])
        #expect(applied.system == nil)
    }

    @Test func reasonerGetsInstructionsInFirstUserTurn() {
        let assembled = WritingPrompt.assemble(.init(
            base: "BASE", familyNotesEnabled: true, projectStyle: "", conversationInstructions: "",
            model: "deepseek-reasoner", kind: .openAICompatible
        ))
        #expect(assembled.deliverInFirstUserMessage)
        let applied = WritingPrompt.apply(assembled, to: [.init(role: .user, text: "开头"), .init(role: .assistant, text: "好"),
                                                           .init(role: .user, text: "继续")])
        #expect(applied.system == nil)
        #expect(applied.messages[0].text.hasPrefix("<instructions>\n<writing_guidelines>"))
        #expect(applied.messages[0].text.hasSuffix("开头"))
        #expect(applied.messages[2].text == "继续")
    }
}
