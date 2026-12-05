import Foundation

/// Prompts for the auxiliary model (summaries, titles, suggestions) and parsing of its output.
public enum Prompts {
    private static func clip(_ text: String, _ limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }

    private static func render(_ messages: [ChatMessage], limit: Int) -> String {
        messages.map { message in
            "【\(message.role == .user ? "作者" : "AI")】\(clip(message.text, limit))"
        }.joined(separator: "\n\n")
    }

    // MARK: Node summary

    /// One line about a single message: what happens in it / what it says.
    public static func nodeSummary(request: String?, message: ChatMessage) -> ChatRequest.Body {
        let system = """
        你在帮一位作者整理写作对话。用一句话（不超过 25 个字）概括下面这条消息写了什么：\
        如果是小说正文，说清发生了什么；如果是讨论，说清给出了什么结论或方案。\
        只输出这句话本身，不要引号、不要句号以外的标点修饰、不要解释。
        """
        var user = ""
        if let request, !request.isEmpty {
            user += "<作者的要求>\n\(clip(request, 400))\n</作者的要求>\n\n"
        }
        user += "<这条消息>\n\(clip(message.text, 3_000))\n</这条消息>"
        return ChatRequest.Body(system: system, messages: [ChatMessage(role: .user, text: user)])
    }

    // MARK: Path summary

    /// Incremental: the previous path summary plus the newest steps → an updated summary.
    /// Without a previous summary, `steps` should cover the whole path (node summaries or excerpts).
    public static func pathSummary(previous: String?, steps: [String]) -> ChatRequest.Body {
        let system = """
        你在帮一位作者维护一段写作对话的「进度概要」：从开头到现在的完整脉络，而不只是最新一幕。\
        写法：先保留已有概要里的关键情节或结论（可以压缩措辞，但不要丢掉），再接上新的进展，\
        最后用半句话说明目前停在哪里。\
        只写故事或讨论的内容本身，不要提到作者、AI 或“请求”“写了”这类对话过程。\
        不超过 100 个字，一段话，只输出概要本身。
        """
        var user = ""
        if let previous, !previous.isEmpty {
            user += "<已有概要>\n\(previous)\n</已有概要>\n\n"
        }
        user += "<新的进展>\n\(steps.map { "- \(clip($0, 300))" }.joined(separator: "\n"))\n</新的进展>"
        return ChatRequest.Body(system: system, messages: [ChatMessage(role: .user, text: user)])
    }

    // MARK: Manuscript summary

    /// One block of a manuscript as the summary sees it.
    public struct ManuscriptPart: Sendable {
        public var text: String
        /// A structure marker the author set: the block is a heading boundary.
        public var isHeading: Bool
        public init(text: String, isHeading: Bool) {
            self.text = text
            self.isHeading = isHeading
        }
    }

    /// Characters of manuscript text sent for a summary. Longer manuscripts are shortened evenly:
    /// every block keeps its beginning, headings are always kept whole.
    public static let manuscriptBudget = 60_000

    /// The whole manuscript → a summary shown above it.
    public static func manuscriptSummary(_ parts: [ManuscriptPart], budget: Int = manuscriptBudget) -> ChatRequest.Body {
        let system = """
        你在帮一位作者给自己的稿件写摘要，放在稿件最上方，让作者一眼想起全文写到了哪里。\
        概括已经写下的主要情节、人物和走向；稿件里标为【标题】的是作者自己划分的段落，按它们的顺序简要交代各部分。\
        只写内容本身，不评价写法，不提到作者、AI 或写作过程。\
        不超过 200 个字。没有标题时写成一段话；有标题时每个标题一行，以标题开头。只输出摘要本身。
        """
        return ChatRequest.Body(system: system, messages: [ChatMessage(role: .user, text: renderManuscript(parts, budget: budget))])
    }

    /// The manuscript text sent for a summary (exposed for tests).
    public static func renderManuscript(_ parts: [ManuscriptPart], budget: Int = manuscriptBudget) -> String {
        let bodies = parts.filter { !$0.isHeading }
        let total = bodies.reduce(0) { $0 + $1.text.count }
        // Even share per body block once the whole text no longer fits.
        let share = total > budget && !bodies.isEmpty ? max(80, budget / bodies.count) : Int.max
        let lines = parts.map { part in
            part.isHeading ? "【标题】\(clip(part.text, 80))" : clip(part.text, share)
        }
        return "<稿件>\n\(lines.joined(separator: "\n\n"))\n</稿件>"
    }

    // MARK: Title

    public static func title(firstRequest: String, firstReply: String) -> ChatRequest.Body {
        let system = """
        给这段写作对话起一个简短的标题（不超过 12 个字），概括作者在写什么或在讨论什么。\
        只输出标题本身，不要引号、书名号或标点。
        """
        let user = render([ChatMessage(role: .user, text: firstRequest), ChatMessage(role: .assistant, text: firstReply)],
                          limit: 800)
        return ChatRequest.Body(system: system, messages: [ChatMessage(role: .user, text: user)])
    }

    // MARK: Suggestions

    /// Three short things the author might say next.
    public static func suggestions(recent: [ChatMessage]) -> ChatRequest.Body {
        let system = """
        你在帮一位正在和 AI 合作写作的作者想「下一句可以对 AI 说什么」。\
        根据最近的对话，给出 3 条不同方向的简短指令（每条不超过 20 个字），例如推进情节、调整写法、追问细节。\
        用作者的口吻写，每行一条，不要编号、引号或解释。
        """
        let user = "<最近的对话>\n\(render(recent.suffix(4), limit: 1_200))\n</最近的对话>"
        return ChatRequest.Body(system: system, messages: [ChatMessage(role: .user, text: user)])
    }

    // MARK: Context compression

    /// Appended as the last user turn of a request that otherwise repeats the conversation as sent,
    /// so the long prefix is served from the prompt cache. `keepFrom` is the opening of the first
    /// message that will stay verbatim (nil: summarise everything above).
    public static func compression(keepFrom: String?, hasAssets: Bool = false) -> String {
        let range: String
        if let keepFrom {
            let quote = String(keepFrom.replacingOccurrences(of: "\n", with: " ").prefix(40))
            range = "从对话开头，到以「\(quote)」开头的那条消息之前为止（那条消息和它之后的内容会保留原文，不用总结）"
        } else {
            range = "以上全部内容"
        }
        return """
        <context_compression>
        这条不是写作请求。请为这段对话整理一份「前情提要」：之后发送请求时，它会代替原文提供给你，\
        让你能接着写下去而不遗漏关键信息。
        范围：\(range)。如果对话开头已经有一份前情提要，把其中的内容合并进来。

        按以下几部分写，每部分用一个小标题：
        1. 作者的长期要求：只从作者自己的消息里找，作者提出过、之后仍然有效的要求（视角、文风、篇幅、禁忌等），\
        尽量保留原话；没有就写「无」。系统提示词会继续单独发送，不要抄进来。
        2. 设定与事实：人物（姓名、身份、关系、性格或外貌要点）、地点、物件、时间线，以及已经确定的细节。
        3. 情节经过：按顺序写清发生了什么，重要的对白可以简短引用。
        4. 未解决的线索：悬念、伏笔、说好了但还没发生的事。
        5. 文风与视角：叙事视角、时态、语言风格的特点。
        只写已经确定的内容，不要推测或续写，不要描述对话过程本身（谁请求了什么）。直接输出提要，不要开场白。\(hasAssets ? assetNote : "")
        </context_compression>
        """
    }

    private static let assetNote = "\n素材（「【素材：」和「【素材结束】」之间的内容）会另外原样保留，提要里不用复述素材本身，只写故事里实际用到和发生的事。"

    // MARK: Assets

    /// An asset's text where it is first referenced (and, after compression, before the story so far).
    public static func assetBlock(title: String, version: Int, text: String) -> String {
        "【素材：\(title) · 第 \(version) 版】\n\(text)\n【素材结束】"
    }

    /// The text of a conversation snapshot (「前情：…」): the assets the conversation referenced, as
    /// references (expanded where the snapshot is), then its story so far.
    public static func conversationSnapshot(references: [UUID], summary: String) -> String {
        let assets = references.map(AssetMarkers.marker).joined(separator: "\n")
        return (assets.isEmpty ? "" : assets + "\n\n") + "前情提要：\n" + summary
    }

    /// A later reference to a version already expanded earlier on the path.
    public static func assetSeeAbove(title: String, version: Int) -> String {
        "（素材「\(title)」第 \(version) 版，见前文）"
    }

    /// Assets referenced before a compression checkpoint, kept verbatim and in order ahead of the story
    /// so far. `introducedAt` quotes the start of the author's message that referenced each one.
    public static func assetsBeforeStory(_ items: [(block: String, introducedAt: String)]) -> String {
        let body = items.map { item in
            let quote = String(item.introducedAt.replacingOccurrences(of: "\n", with: " ").prefix(30))
            return "（引入于作者的消息「\(quote)」）\n\(item.block)"
        }.joined(separator: "\n\n")
        return "<assets>\n以下素材在前文中引入，这里保留原文，按引入的顺序排列：\n\n\(body)\n</assets>"
    }

    /// How a checkpoint's summary is handed to the model at the start of later requests.
    public static func storySoFar(_ summary: String) -> String {
        "<story_so_far>\n以下是这段对话之前内容的前情提要（原文已省略）：\n\n\(summary)\n</story_so_far>"
    }

    // MARK: Output cleanup

    /// Trims whitespace, wrapping quotes / brackets and a "标题：" style prefix.
    public static func cleanLine(_ text: String) -> String {
        var line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        line = line.trimmingCharacters(in: .whitespaces)
        for prefix in ["标题：", "标题:", "摘要：", "摘要:", "概要：", "概要:"] where line.hasPrefix(prefix) {
            line = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        let pairs: [(Character, Character)] = [("“", "”"), ("\"", "\""), ("「", "」"), ("《", "》"), ("『", "』"), ("'", "'")]
        for (open, close) in pairs where line.count >= 2 && line.first == open && line.last == close {
            line = String(line.dropFirst().dropLast())
        }
        return line.trimmingCharacters(in: .whitespaces)
    }

    /// Multi-sentence summaries: keep everything, just trim and drop a leading label.
    public static func cleanParagraph(_ text: String) -> String {
        var paragraph = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["概要：", "概要:", "摘要：", "摘要:"] where paragraph.hasPrefix(prefix) {
            paragraph = String(paragraph.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return paragraph
    }

    public static func parseSuggestions(_ text: String, limit: Int = 3) -> [String] {
        var result: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            // Drop list markers: "1." "1、" "1)" "-" "•" "*".
            if let first = line.first, "-•*·".contains(first) {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            let digits = line.prefix { $0.isNumber }
            if !digits.isEmpty, let marker = line.dropFirst(digits.count).first, ".、)）:：".contains(marker) {
                line = String(line.dropFirst(digits.count + 1)).trimmingCharacters(in: .whitespaces)
            }
            line = cleanLine(line)
            guard !line.isEmpty, line.count <= 60, !result.contains(line) else { continue }
            result.append(line)
            if result.count == limit { break }
        }
        return result
    }

    /// Short title for a conversation, derived locally from the first user message (no API call).
    public static func localTitle(from text: String) -> String {
        let line = text
            .split(whereSeparator: \.isNewline)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        if line.isEmpty { return "新对话" }
        return line.count > 24 ? String(line.prefix(24)) + "…" : line
    }
}

extension ChatRequest {
    /// The model-independent part of a request.
    public struct Body: Sendable {
        public var system: String
        public var messages: [ChatMessage]
    }

    /// Utility requests (summaries, titles) run at low effort; the token cap leaves room for thinking.
    public init(model: String, body: Body, maxTokens: Int = 4_000) {
        self.init(model: model, system: body.system, messages: body.messages, maxTokens: maxTokens, effort: .low)
    }
}
