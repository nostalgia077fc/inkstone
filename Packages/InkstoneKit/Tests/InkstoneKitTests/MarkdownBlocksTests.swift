import Testing
@testable import InkstoneKit

@Suite struct MarkdownBlocksTests {
    @Test func parsesCommonBlocks() {
        let text = """
        # 唐婉

        > 账不会骗人，
        > 骗人的是记账的人。

        ## 基本信息

        - **年龄**：27 岁
        - 职业：账房
          - 嵌套
        1. 冷静
        2) 刻薄

        ---

        第一段第一行
        第一段第二行

        第二段
        """
        #expect(MarkdownBlocks.parse(text) == [
            .heading(level: 1, text: "唐婉"),
            .quote("账不会骗人，\n骗人的是记账的人。"),
            .heading(level: 2, text: "基本信息"),
            .listItem(marker: .bullet, indent: 0, text: "**年龄**：27 岁"),
            .listItem(marker: .bullet, indent: 0, text: "职业：账房"),
            .listItem(marker: .bullet, indent: 1, text: "嵌套"),
            .listItem(marker: .number(1), indent: 0, text: "冷静"),
            .listItem(marker: .number(2), indent: 0, text: "刻薄"),
            .rule,
            .paragraph("第一段第一行\n第一段第二行"),
            .paragraph("第二段"),
        ])
    }

    @Test func codeFences() {
        #expect(MarkdownBlocks.parse("```swift\nlet a = 1\n\nlet b\n```\n后文") == [
            .code(language: "swift", text: "let a = 1\n\nlet b", closed: true),
            .paragraph("后文"),
        ])
    }

    /// Every prefix of a reply must parse without surprises while it streams in.
    @Test func streamingPrefixes() {
        #expect(MarkdownBlocks.parse("```py\nprint(") == [.code(language: "py", text: "print(", closed: false)])
        #expect(MarkdownBlocks.parse("##") == [.paragraph("##")])
        #expect(MarkdownBlocks.parse("## ") == [.paragraph("## ")])
        #expect(MarkdownBlocks.parse("## 标") == [.heading(level: 2, text: "标")])
        #expect(MarkdownBlocks.parse("- ") == [.paragraph("- ")])
        #expect(MarkdownBlocks.parse("--") == [.paragraph("--")])
        let full = "# 标题\n\n正文 **粗体**\n\n- 一\n- 二\n\n```\ncode\n```"
        for end in full.indices {
            _ = MarkdownBlocks.parse(String(full[..<end]))
        }
    }

    @Test func proseIsUntouched() {
        let prose = "“林家的。”祁老三说。\n\n他没有回答。*钥匙上缠着一根红线。*\n5 * 3 = 15"
        #expect(MarkdownBlocks.parse(prose) == [
            .paragraph("“林家的。”祁老三说。"),
            .paragraph("他没有回答。*钥匙上缠着一根红线。*\n5 * 3 = 15"),
        ])
    }

    @Test func notRulesOrLists() {
        #expect(MarkdownBlocks.parse("**粗体段落**") == [.paragraph("**粗体段落**")])
        #expect(MarkdownBlocks.parse("*斜体开头*的句子") == [.paragraph("*斜体开头*的句子")])
        #expect(MarkdownBlocks.parse("2024.5 年") == [.paragraph("2024.5 年")])
        #expect(MarkdownBlocks.parse("#话题") == [.paragraph("#话题")])
    }
}
