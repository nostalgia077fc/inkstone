import InkstoneKit
import SwiftData
import SwiftUI

/// Shows a floating preview after the pointer rests for `delay`, so passing over doesn't flash it.
struct HoverPreviewModifier<Preview: View>: ViewModifier {
    let key: UUID
    let delay: Duration
    let preview: () -> Preview
    @State private var pending: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                pending?.cancel()
                if hovering {
                    pending = Task { @MainActor in
                        try? await Task.sleep(for: delay)
                        guard !Task.isCancelled else { return }
                        FloatingPreview.shared.show(key: key, preview())
                    }
                } else {
                    FloatingPreview.shared.hide(key: key)
                }
            }
            .onDisappear {
                pending?.cancel()
                FloatingPreview.shared.hide(key: key)
            }
    }
}

extension View {
    func hoverPreview<Preview: View>(key: UUID, delay: Duration = .seconds(1),
                                     @ViewBuilder _ preview: @escaping () -> Preview) -> some View {
        modifier(HoverPreviewModifier(key: key, delay: delay, preview: preview))
    }
}

/// The small system-prompt icon that always sits right after a model name. Hovering shows the
/// prompt in a floating panel.
struct PromptIndicator: View {
    static let symbol = "text.quote"

    /// nil = not recorded (replies from before prompts were recorded); "" = no system prompt.
    let prompt: String?
    var title = "系统提示词"
    @Environment(\.uiScale) private var uiScale
    @State private var key = UUID()

    var body: some View {
        Image(systemName: Self.symbol)
            .imageScale(.small)
            .foregroundStyle(prompt?.isEmpty == false ? .secondary : .tertiary)
            // Comfortable hover target, same size as the message toolbar icons.
            .frame(width: 20 * uiScale, height: 20 * uiScale)
            .contentShape(.rect)
            .hoverPreview(key: key) { PromptPreviewContent(title: title, prompt: prompt, scale: uiScale) }
            .accessibilityLabel(Self.shortDescription(prompt))
    }

    static func shortDescription(_ prompt: String?) -> String {
        guard let prompt else { return "提示词未记录" }
        return prompt.isEmpty ? "无系统提示词" : "提示词 \(prompt.count) 字"
    }
}

/// Model name + prompt indicator: the one way a reply's model is shown anywhere in the app.
/// Hovering the name shows the reply's parameters and stats; hovering the icon shows its prompt.
struct ModelPromptLabel: View {
    let node: MessageNode
    @Environment(\.uiScale) private var uiScale
    @State private var key = UUID()

    var body: some View {
        HStack(spacing: 0) {
            Text(node.model ?? node.providerName ?? "AI")
                .lineLimit(1)
                .contentShape(.rect)
                .hoverPreview(key: key) { ReplyInfoContent(node: node, scale: uiScale) }
            PromptIndicator(prompt: node.systemPromptUsed)
        }
    }
}

/// Floating panel: full model name, generation parameters and stats for one reply.
struct ReplyInfoContent: View {
    let node: MessageNode
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8 * scale) {
            HStack(spacing: 6) {
                Image(systemName: "sparkle")
                Text(node.model ?? "未知模型").fontWeight(.semibold).textSelection(.enabled)
            }
            .font(.system(size: 13 * scale))
            Grid(alignment: .leading, horizontalSpacing: 12 * scale, verticalSpacing: 4 * scale) {
                ForEach(rows, id: \.0) { label, value in
                    GridRow {
                        Text(label).foregroundStyle(.secondary)
                        Text(value)
                    }
                }
            }
            .font(.system(size: 12 * scale))
            if let note = priceNote {
                Text(note)
                    .font(.system(size: 11 * scale))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 276 * scale, alignment: .leading)
        .fixedSize()
        .floatingCard(scale: scale)
    }

    private var rows: [(String, String)] {
        var rows: [(String, String)] = []
        if let provider = node.providerName { rows.append(("Provider", provider)) }
        if let effort = node.effortUsed { rows.append(("思考强度", effort)) }
        rows.append(("生成于", node.createdAt.formatted(date: .abbreviated, time: .shortened)))
        if node.durationSeconds > 0 {
            var timing = String(format: "%.1f 秒", node.durationSeconds)
            if node.firstTokenSeconds > 0 { timing += String(format: "（首字 %.1f 秒）", node.firstTokenSeconds) }
            rows.append(("用时", timing))
        }
        // Stored counts follow Anthropic's convention: inputTokens excludes cached tokens.
        let totalInput = node.inputTokens + node.cacheReadTokens
        if totalInput > 0 {
            var input = "\(totalInput.formatted()) tokens"
            if node.cacheReadTokens > 0 {
                let ratio = Double(node.cacheReadTokens) / Double(totalInput)
                input += "（缓存命中 \(node.cacheReadTokens.formatted()) · \(Int((ratio * 100).rounded()))%）"
            }
            rows.append(("输入", input))
        }
        if node.outputTokens > 0 {
            var output = "\(node.outputTokens.formatted()) tokens"
            let writing = node.durationSeconds - node.firstTokenSeconds
            if node.durationSeconds > 0, writing > 0.2 {
                output += String(format: " · %.0f tokens/秒", Double(node.outputTokens) / writing)
            }
            rows.append(("输出", output))
        }
        if let match = priceMatch {
            if node.contextTokens > 0 {
                rows.append(("费用", "约 " + PriceFormat.dollars(match.price.cost(node.usage))))
            }
            rows.append(("单价", PriceFormat.unitLine(match.price)))
        }
        if node.contextRawCount >= 0 {
            rows.append(("上下文", node.contextCheckpointID != nil
                         ? "前情提要 + 原文 \(node.contextRawCount) 条"
                         : "完整对话 \(node.contextRawCount) 条"))
        }
        rows.append(("正文", "\(node.text.count.formatted()) 字"))
        if !node.thinking.isEmpty { rows.append(("思考", "\(node.thinking.count.formatted()) 字")) }
        if let reason = stopDescription { rows.append(("结束", reason)) }
        if node.isManualEdit { rows = [("来源", "手动编辑的版本"), ("正文", "\(node.text.count.formatted()) 字")] }
        return rows
    }

    private var priceMatch: PriceBook.Match? {
        guard !node.isManualEdit, let model = node.model else { return nil }
        return PriceBook.shared.price(for: model)
    }

    /// Where the price comes from; or why there is none.
    private var priceNote: String? {
        guard !node.isManualEdit, node.model != nil else { return nil }
        guard let match = priceMatch else {
            return PriceBook.shared.table == nil ? "价格表还没下载，暂时无法估算费用" : "价格表里没有这个模型，可以在设置 ▸ 价格里手动填写"
        }
        var note: String
        switch match.source {
        case .manual: note = "估算 · 手动设置的价格"
        case let .litellm(key):
            note = "估算 · LiteLLM 价格表（\(key)）"
            if let date = PriceBook.shared.table?.fetchedAt {
                note += "，更新于 \(date.formatted(date: .abbreviated, time: .omitted))"
            }
        }
        if node.cacheWriteTokens == 0, node.createdAt < Self.cacheWriteRecordedSince, match.price.cacheWrite != nil {
            note += "\n较早的回复没有记录缓存写入，费用可能偏低"
        }
        if let tier = match.price.tier {
            note += "\n输入超过 \(tier.threshold / 1_000)K tokens 时按更高单价计费"
        }
        return note
    }

    /// Cache writes are recorded from schema V5 on (Nov 2026).
    private static let cacheWriteRecordedSince = Date(timeIntervalSince1970: 1_794_975_000)

    private var stopDescription: String? {
        if node.errorMessage != nil { return "出错" }
        switch node.stopReason {
        case nil: return nil
        case "end_turn", "stop", "STOP": return "正常结束"
        case _ where node.isTruncated: return "达到长度上限"
        case "refusal": return "模型拒绝"
        case "cancelled": return "手动停止"
        case let other?: return other
        }
    }
}

struct PromptPreviewContent: View {
    let title: String
    let prompt: String?
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8 * scale) {
            HStack(spacing: 6) {
                Image(systemName: PromptIndicator.symbol)
                Text(title).fontWeight(.semibold)
                if let prompt, !prompt.isEmpty {
                    Text("· \(prompt.count) 字").foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 12 * scale))
            Text(bodyText)
                .font(.system(size: 12 * scale))
                .lineSpacing(2 * scale)
                .lineLimit(40)
                .foregroundStyle(prompt?.isEmpty == false ? .primary : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 496 * scale, alignment: .leading)
        .floatingCard(scale: scale)
    }

    private var bodyText: String {
        guard let prompt else { return "这条回复生成于记录提示词之前，没有保存当时的系统提示词。" }
        return prompt.isEmpty ? "没有使用系统提示词。" : prompt
    }
}

/// The composer's system-prompt button: hover previews the prompt that the next message will use,
/// click opens the editor for the conversation / project layers.
struct ComposerPromptButton: View {
    let conversation: Conversation
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale
    @State private var editing = false
    @State private var key = UUID()

    var body: some View {
        Button {
            FloatingPreview.shared.hide(key: key)
            editing.toggle()
        } label: {
            Image(systemName: PromptIndicator.symbol)
                .uiFont(.callout)
                .frame(width: 22 * uiScale, height: 20 * uiScale)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .hoverPreview(key: key) {
            PromptPreviewContent(title: "下一条回复将使用的系统提示词",
                                 prompt: engine.assembledPrompt(for: conversation).text ?? "", scale: uiScale)
        }
        .onChange(of: editing) { if editing { FloatingPreview.shared.hide(key: key) } }
        .accessibilityLabel("系统提示词")
        .popover(isPresented: $editing, arrowEdge: .top) {
            PromptEditorView(conversation: conversation)
        }
    }
}

/// Edits the per-conversation and per-project layers and previews the final prompt.
struct PromptEditorView: View {
    @Bindable var conversation: Conversation
    @Environment(ChatEngine.self) private var engine
    @AppStorage(PromptSettings.enabledKey) private var baseEnabled = true
    @State private var showPreview = false

    var body: some View {
        Form {
            Section {
                TextEditor(text: $conversation.systemPrompt)
                    .font(.body)
                    .frame(minHeight: 90)
                    .scrollContentBackground(.hidden)
            } header: {
                Text("本对话")
            } footer: {
                Text("只对这个对话的所有分支生效。").font(.caption).foregroundStyle(.secondary)
            }

            if let project = conversation.project {
                ProjectStyleSection(project: project)
            }

            Section("基础写作规范") {
                LabeledContent(baseEnabled ? "已开启" : "已关闭") {
                    SettingsLink { Text("在设置中修改") }
                }
            }

            Section {
                // Expands in full; the form itself scrolls (no nested scroll area).
                DisclosureGroup("预览完整的系统提示词", isExpanded: $showPreview) {
                    Text(engine.assembledPrompt(for: conversation).text ?? "（没有系统提示词）")
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .formStyle(.grouped)
        // A popover keeps the size it opened with, so grow it when the preview opens;
        // the form is the only scroll area.
        .frame(width: 480, height: showPreview ? 540 : nil)
    }
}

private struct ProjectStyleSection: View {
    @Bindable var project: Project

    var body: some View {
        Section {
            TextEditor(text: $project.stylePrompt)
                .font(.body)
                .frame(minHeight: 70)
                .scrollContentBackground(.hidden)
        } header: {
            Text("项目文风 · \(project.name)")
        } footer: {
            Text("对这个项目里的所有对话生效，例如叙事视角、时态、基调。").font(.caption).foregroundStyle(.secondary)
        }
    }
}
