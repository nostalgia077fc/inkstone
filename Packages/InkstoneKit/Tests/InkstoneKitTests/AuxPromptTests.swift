import Testing
@testable import InkstoneKit

@Suite struct AuxPromptTests {
    @Test func cleanLine() {
        #expect(Prompts.cleanLine("  “雾港疑云”  ") == "雾港疑云")
        #expect(Prompts.cleanLine("标题：《雾港》\n多余的解释") == "雾港")
        #expect(Prompts.cleanLine("「房东登场」") == "房东登场")
        #expect(Prompts.cleanLine("没有引号") == "没有引号")
    }

    @Test func cleanParagraph() {
        #expect(Prompts.cleanParagraph("概要：林砚秋回到雾港。\n他见到了房东。\n") == "林砚秋回到雾港。\n他见到了房东。")
    }

    @Test func parseSuggestions() {
        let text = """
        1. 让祁老三先开口
        2、换成第一人称
        - “写第二天早上”

        • 加一段雨声描写
        """
        #expect(Prompts.parseSuggestions(text) == ["让祁老三先开口", "换成第一人称", "写第二天早上"])
        #expect(Prompts.parseSuggestions("同一句\n同一句\n另一句") == ["同一句", "另一句"])
        #expect(Prompts.parseSuggestions("") == [])
    }

    @Test func pathSummaryIncludesPrevious() {
        let body = Prompts.pathSummary(previous: "林砚秋回到雾港。", steps: ["房东登场，口音很重"])
        let text = body.messages[0].text
        #expect(text.contains("<已有概要>\n林砚秋回到雾港。"))
        #expect(text.contains("- 房东登场，口音很重"))
        #expect(!Prompts.pathSummary(previous: nil, steps: ["a"]).messages[0].text.contains("已有概要"))
    }
}

@Suite struct CompressionPromptTests {
    @Test func namesTheKeptMessage() {
        let prompt = Prompts.compression(keepFrom: "第二天清晨，\n沈迟又去了旧书店，这次带着那张海图")
        #expect(prompt.contains("以「第二天清晨， 沈迟又去了旧书店，这次带着那张海图」开头"))
        #expect(Prompts.compression(keepFrom: nil).contains("以上全部内容"))
    }

    @Test func tokenEstimateIsInTheRightRange() {
        #expect(TokenEstimate.tokens("") == 0)
        #expect((80...100).contains(TokenEstimate.tokens(String(repeating: "雨", count: 100))))
        #expect((20...30).contains(TokenEstimate.tokens(String(repeating: "word ", count: 20))))
    }
}

@Suite struct ManuscriptSummaryPromptTests {
    @Test func shortManuscriptIsSentWhole() {
        let text = Prompts.renderManuscript([
            .init(text: "第一幕", isHeading: true),
            .init(text: "林砚秋回到雾港。", isHeading: false),
        ])
        #expect(text == "<稿件>\n【标题】第一幕\n\n林砚秋回到雾港。\n</稿件>")
    }

    @Test func longManuscriptIsShortenedEvenlyButKeepsHeadings() {
        let long = String(repeating: "雨", count: 1_000)
        let parts = [Prompts.ManuscriptPart(text: "第二幕", isHeading: true)]
            + Array(repeating: Prompts.ManuscriptPart(text: long, isHeading: false), count: 10)
        let text = Prompts.renderManuscript(parts, budget: 2_000)
        #expect(text.contains("【标题】第二幕"))
        // 10 blocks share 2 000 characters: 200 each, plus the ellipsis.
        #expect(text.components(separatedBy: "…").count - 1 == 10)
        #expect(text.count < 2_000 + 200)
    }
}
