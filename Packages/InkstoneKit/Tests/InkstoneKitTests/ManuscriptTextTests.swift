import Foundation
import Testing
@testable import InkstoneKit

@Suite struct ManuscriptTextTests {
    let blocks = [
        ManuscriptText.Block(text: "第一章 雨夜\n雨下了一整夜。", isHeading: true),
        ManuscriptText.Block(text: "他推开**旧书店**的门，<u>铃</u>响了。\n*没有人*应。", isHeading: false,
                             source: "来源：「第一章」 · deepseek-chat"),
        ManuscriptText.Block(text: "第二章", isHeading: true),
    ]

    @Test func markdownKeepsMarkupAndMakesHeadings() {
        let text = ManuscriptText.render(title: "雾港", summary: "陈默回到雾港。\n第二行", blocks: blocks, format: .markdown)
        #expect(text == """
        # 雾港

        > 陈默回到雾港。
        > 第二行

        ---

        ## 第一章 雨夜

        雨下了一整夜。

        他推开**旧书店**的门，<u>铃</u>响了。
        *没有人*应。

        > 来源：「第一章」 · deepseek-chat

        ## 第二章

        """)
    }

    @Test func plainTextDropsMarkup() {
        let text = ManuscriptText.render(title: "雾港", summary: nil, blocks: blocks, format: .plainText)
        #expect(text == """
        雾港


        第一章 雨夜

        雨下了一整夜。

        他推开旧书店的门，铃响了。
        没有人应。

        来源：「第一章」 · deepseek-chat


        第二章

        """)
        #expect(ManuscriptText.plain(#"a \*b\* **c**"#) == "a *b* c")
    }
}
