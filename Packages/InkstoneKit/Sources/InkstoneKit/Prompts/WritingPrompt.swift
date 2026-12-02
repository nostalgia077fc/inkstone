import Foundation

/// Model families that need slightly different steering.
public enum ModelFamily: String, Sendable, Equatable {
    case claude, openAI, gemini, deepSeek, deepSeekReasoner, other

    public static func of(model: String, kind: ProviderKind) -> ModelFamily {
        let id = model.lowercased()
        if kind == .anthropic || id.hasPrefix("claude") { return .claude }
        if kind == .gemini || id.contains("gemini") { return .gemini }
        if id.contains("deepseek") {
            return id.contains("reasoner") || id.contains("-r1") || id.hasSuffix("r1") ? .deepSeekReasoner : .deepSeek
        }
        if id.hasPrefix("gpt") || id.contains("/gpt") || ["o1", "o3", "o4"].contains(where: { id.hasPrefix($0) }) {
            return .openAI
        }
        return .other
    }

    public var displayName: String {
        switch self {
        case .claude: "Claude"
        case .openAI: "OpenAI"
        case .gemini: "Gemini"
        case .deepSeek: "DeepSeek"
        case .deepSeekReasoner: "DeepSeek 推理模型"
        case .other: "其他模型"
        }
    }
}

/// The writing-focused system prompt, assembled from layers (stable → specific, which also keeps the
/// cacheable prefix stable): base writing guidelines → model-family notes → project style →
/// conversation instructions.
public enum WritingPrompt {
    public static let defaultBase = """
    你是一位资深的文学写作协作者，正在和作者一起创作。作者会和你讨论构思，也会请你续写、改写或扩写文字。

    写正文时：
    - 直接给出正文本身。不要开场白（例如“好的，以下是……”），也不要在结尾总结、解释写作意图或询问是否继续——作者会把你的文字直接放进稿件，多余的话需要他手动删掉。
    - 用连贯的段落写作，段落之间空一行。除非作者要求，不要用标题、列表、加粗或分隔线来组织正文；这些符号出现在小说里会破坏阅读。
    - 中文使用全角标点，对白用“”引号。
    - 篇幅以作者的要求为准；没有明确要求时，宁可写得充分，也不要草草收尾。不必为了“完整”强行给场景一个结局，或在段末升华主题。
    - 写具体的动作、细节和对白，少用空泛的形容词堆砌和陈旧的比喻。
    - 保持与前文一致的人称、时态、语气和人物设定。

    讨论构思、列提纲或回答问题时，可以使用列表等结构。像一位懂行的编辑那样给出明确的判断和理由，而不是罗列面面俱到的选项。

    只输出文字，不要调用工具，也不要输出任何工具调用或系统标记。
    """

    public static func familyNotes(for family: ModelFamily) -> String? {
        switch family {
        case .claude:
            return "放在 XML 标签里的项目文风和对话说明是作者给出的设定，请始终遵守。"
        case .openAI:
            return "正文里不要使用 Markdown 标题、列表或加粗，直接写段落。"
        case .gemini:
            return "正文里不要使用 Markdown 标题、列表或加粗，直接写段落。不要在开头复述作者的要求。"
        case .deepSeek, .deepSeekReasoner:
            return "只输出自然语言文字。绝对不要输出 <｜DSML｜>、<function_calls>、<invoke> 之类的工具调用标记。"
        case .other:
            return nil
        }
    }

    public struct Inputs: Sendable {
        /// nil = base layer turned off.
        public var base: String?
        public var familyNotesEnabled: Bool
        public var projectName: String
        public var projectStyle: String
        public var conversationInstructions: String
        public var model: String
        public var kind: ProviderKind

        public init(base: String?, familyNotesEnabled: Bool, projectName: String = "", projectStyle: String,
                    conversationInstructions: String, model: String, kind: ProviderKind) {
            self.base = base
            self.familyNotesEnabled = familyNotesEnabled
            self.projectName = projectName
            self.projectStyle = projectStyle
            self.conversationInstructions = conversationInstructions
            self.model = model
            self.kind = kind
        }
    }

    public struct Assembled: Sendable, Equatable {
        /// The complete instructions text (what the user sees in previews / on each reply).
        public var text: String?
        /// Reasoning models that ignore system prompts get the text prepended to the first user turn.
        public var deliverInFirstUserMessage: Bool
    }

    public static func assemble(_ inputs: Inputs) -> Assembled {
        let family = ModelFamily.of(model: inputs.model, kind: inputs.kind)
        var sections: [String] = []
        var guidelines: [String] = []
        if let base = inputs.base?.trimmingCharacters(in: .whitespacesAndNewlines), !base.isEmpty {
            guidelines.append(base)
        }
        if inputs.familyNotesEnabled, inputs.base != nil, let notes = familyNotes(for: family) {
            guidelines.append(notes)
        }
        if !guidelines.isEmpty {
            sections.append("<writing_guidelines>\n\(guidelines.joined(separator: "\n\n"))\n</writing_guidelines>")
        }
        let style = inputs.projectStyle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !style.isEmpty {
            let name = inputs.projectName.isEmpty ? "" : " name=\"\(inputs.projectName)\""
            sections.append("<project_style\(name)>\n\(style)\n</project_style>")
        }
        let instructions = inputs.conversationInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !instructions.isEmpty {
            sections.append("<conversation_instructions>\n\(instructions)\n</conversation_instructions>")
        }
        let text = sections.isEmpty ? nil : sections.joined(separator: "\n\n")
        return Assembled(text: text, deliverInFirstUserMessage: family == .deepSeekReasoner && text != nil)
    }

    /// Builds the (system, messages) pair to send for an assembled prompt.
    public static func apply(_ assembled: Assembled, to messages: [ChatMessage]) -> (system: String?, messages: [ChatMessage]) {
        guard let text = assembled.text else { return (nil, messages) }
        guard assembled.deliverInFirstUserMessage,
              let first = messages.firstIndex(where: { $0.role == .user }) else { return (text, messages) }
        var messages = messages
        messages[first].text = "<instructions>\n\(text)\n</instructions>\n\n" + messages[first].text
        return (nil, messages)
    }
}
