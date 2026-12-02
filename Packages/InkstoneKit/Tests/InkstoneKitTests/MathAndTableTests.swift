import Testing
@testable import InkstoneKit

@Suite struct MathSegmentTests {
    @Test func inlineDollarMath() {
        #expect(MathSegments.split("面积是 $\\pi r^2$，对吧") ==
                [.text("面积是 "), .math("\\pi r^2", display: false), .text("，对吧")])
    }

    @Test func parenthesesAndDoubleDollars() {
        #expect(MathSegments.split("设 \\(x>0\\) 且 $$y=1$$ 成立") ==
                [.text("设 "), .math("x>0", display: false), .text(" 且 "), .math("y=1", display: true), .text(" 成立")])
    }

    @Test func pricesAreNotMath() {
        #expect(MathSegments.split("花了 $5 和 $10") == [.text("花了 $5 和 $10")])
        #expect(MathSegments.split("从 $5$10 涨到") == [.text("从 $5$10 涨到")])
        #expect(MathSegments.split("$ x $") == [.text("$ x $")])
    }

    @Test func unclosedAndEscapedStayText() {
        #expect(MathSegments.split("正在写 $\\frac{1}{2") == [.text("正在写 $\\frac{1}{2")])
        #expect(MathSegments.split("价格 \\$3 和 \\$4") == [.text("价格 \\$3 和 \\$4")])
        #expect(MathSegments.split("代码 `$a$` 里") == [.text("代码 `$a$` 里")])
    }
}

@Suite struct TableAndDisplayMathTests {
    @Test func table() {
        let text = """
        | 角色 | 年龄 | 身份 |
        | :--- | :-: | --: |
        | 沈迟 | 34 | 侦探 |
        | 林姨 | 61 |
        之后的段落
        """
        #expect(MarkdownBlocks.parse(text) == [
            .table(header: ["角色", "年龄", "身份"], alignments: [.leading, .center, .trailing],
                   rows: [["沈迟", "34", "侦探"], ["林姨", "61", ""]]),
            .paragraph("之后的段落"),
        ])
    }

    @Test func tableWithoutOuterPipesAndEscapes() {
        let text = "a | b\n--- | ---\n`x|y` | $|z|$ \\| w"
        #expect(MarkdownBlocks.parse(text) == [
            .table(header: ["a", "b"], alignments: [.leading, .leading], rows: [["`x|y`", "$|z|$ | w"]]),
        ])
    }

    @Test func headerAloneWhileStreamingIsAParagraph() {
        #expect(MarkdownBlocks.parse("| a | b |") == [.paragraph("| a | b |")])
        #expect(MarkdownBlocks.parse("文字\n---") == [.paragraph("文字"), .rule])
    }

    @Test func displayMath() {
        #expect(MarkdownBlocks.parse("$$E = mc^2$$") == [.math("E = mc^2", closed: true)])
        #expect(MarkdownBlocks.parse("前\n$$\n\\int_0^1 x\\,dx\n= \\frac12\n$$\n后") == [
            .paragraph("前"), .math("\\int_0^1 x\\,dx\n= \\frac12", closed: true), .paragraph("后"),
        ])
        #expect(MarkdownBlocks.parse("\\[\na+b\n\\]") == [.math("a+b", closed: true)])
    }

    @Test func streamingDisplayMathIsOpen() {
        #expect(MarkdownBlocks.parse("$$\n\\sum_{i=1}^n") == [.math("\\sum_{i=1}^n", closed: false)])
    }

    @Test func dollarsMidLineStayInTheParagraph() {
        #expect(MarkdownBlocks.parse("$$a$$ 和 $$b$$") == [.paragraph("$$a$$ 和 $$b$$")])
    }
}
