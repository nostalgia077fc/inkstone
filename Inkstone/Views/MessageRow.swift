import InkstoneKit
import SwiftData
import SwiftUI

struct MessageRow: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale
    @AppStorage(TextSettings.serifRepliesKey) private var serifReplies = true
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply

    @Environment(\.reviewMode) private var reviewMode
    @State private var isHovering = false
    @State private var pendingDelete: MessageNode?
    @State private var promptExpanded = false
    @State private var promptFullHeight: CGFloat = 0

    var body: some View {
        if reviewMode {
            readingBody
        } else {
            fullBody
        }
    }

    /// Reading mode: the author's message shrinks to a faint line; replies are text only.
    @ViewBuilder
    private var readingBody: some View {
        if node.role == .user {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 14, height: 1)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] }
                Text(InlineMarkup.attributed(engine.displayText(node), baseFont: .systemFont(ofSize: 12 * uiScale)))
                    .foregroundStyle(.tertiary)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !node.text.isEmpty {
            ReplyMarkdownView(text: node.text, typography: typography, lineSpacing: replyFontSize * 0.45)
        } else if engine.isGenerating(node) {
            ProgressView().controlSize(.small)
        } else if let error = node.errorMessage {
            Text(error)
                .uiFont(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private var fullBody: some View {
        let isFocused = engine.focusedNodeID == node.id
        VStack(alignment: node.role == .user ? .trailing : .leading, spacing: 6) {
            if node.role == .user {
                userBubble
            } else {
                assistantBody
            }
            footer
                .opacity(showsFooter ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: node.role == .user ? .trailing : .leading)
        .padding(.leading, 10)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color.accentColor)
                .frame(width: 3)
                .opacity(isFocused ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                engine.hoveredNodeID = node.id
            } else if engine.hoveredNodeID == node.id {
                engine.hoveredNodeID = nil
            }
        }
        .simultaneousGesture(TapGesture().onEnded { engine.focusedNodeID = node.id })
        .confirmDeleteMessage($pendingDelete, engine: engine)
    }

    private var typography: ReplyTypography {
        ReplyTypography(size: CGFloat(replyFontSize), bookFonts: serifReplies)
    }

    private var showsFooter: Bool {
        isHovering || engine.siblings(of: node).count > 1 || node.errorMessage != nil
    }

    // MARK: Bodies

    /// Long prompts (pasted chapters, outlines…) collapse to `collapsedLines` until expanded. Whether a
    /// prompt is "long" is measured from its laid-out height, so it follows the window width.
    private static let collapsedLines = 6

    private var collapsedHeight: CGFloat {
        let size = 13 * uiScale
        return CGFloat(Self.collapsedLines) * (size * 1.25 + 3) + 2
    }

    private var userBubble: some View {
        let (text, chips) = InlineMarkup.referenceChips(
            InlineMarkup.attributed(engine.displayTextMarkingReferences(node.text),
                                    baseFont: .systemFont(ofSize: 13 * uiScale)))
        let isLong = promptFullHeight > collapsedHeight
        return VStack(alignment: .trailing, spacing: 6) {
            text
                .textSelection(.enabled)
                .lineSpacing(3)
                .lineLimit(isLong && !promptExpanded ? Self.collapsedLines : nil)
                .background {
                    // The chips behind the references, laid out exactly like the text above.
                    if let chips {
                        chips
                            .lineSpacing(3)
                            .lineLimit(isLong && !promptExpanded ? Self.collapsedLines : nil)
                            .textRenderer(ReferenceChipBackground())
                            .accessibilityHidden(true)
                    }
                }
                .background(alignment: .top) {
                    // Invisible full-length copy, measured to decide whether to collapse.
                    text
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { promptFullHeight = $0 }
                }
            if isLong {
                Button {
                    withAnimation(.snappy) { promptExpanded.toggle() }
                } label: {
                    Label(promptExpanded ? "收起" : "展开全文 · \(engine.displayText(node).count) 字",
                          systemImage: promptExpanded ? "chevron.up" : "chevron.down")
                        .uiFont(.caption)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
        .frame(maxWidth: 560 * max(uiScale, 1), alignment: .trailing)
    }

    @ViewBuilder
    private var assistantBody: some View {
        let generating = engine.isGenerating(node)
        if !node.thinking.isEmpty {
            ThinkingView(text: node.thinking, isLive: generating && node.text.isEmpty)
        }
        if node.text.isEmpty && generating {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(node.thinking.isEmpty ? "等待回复…" : "思考中…")
                    .foregroundStyle(.secondary)
            }
        } else if !node.text.isEmpty {
            ReplyMarkdownView(text: node.text, typography: typography, lineSpacing: replyFontSize * 0.45)
        }
        if let error = node.errorMessage {
            HStack(spacing: 10) {
                Label(error, systemImage: "exclamationmark.triangle")
                    .uiFont(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                // Cut off by the length limit: offer the usual way on, a "keep going" message.
                if node.isTruncated, engine.isHead(node), let conversation = node.conversation {
                    Button("发送「接着写」") {
                        engine.send(String(localized: "从刚才中断的地方接着写下去，不要重复已经写过的内容。"), in: conversation)

                    }
                    .controlSize(.small)
                    .help("发一条新消息让模型从中断处继续；也可以自己写更具体的要求")
                }
            }
        } else if node.stopReason == "cancelled" {
            Label("已停止", systemImage: "stop.circle")
                .uiFont(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 2) {
            if node.role == .assistant { meta }
            SiblingSwitcher(node: node)
            actions
        }
        .uiFont(.caption)
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
        .animation(.easeOut(duration: 0.12), value: showsFooter)
    }

    @ViewBuilder
    private var meta: some View {
        if node.model != nil || node.providerName != nil {
            ModelPromptLabel(node: node)
                .padding(.trailing, 6)
        }
    }

    @ViewBuilder
    private var actions: some View {
        IconButton("复制", systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(engine.displayText(node), forType: .string)
        }
        if node.role == .assistant {
            RegenerateButton(node: node)
            CollectButton(node: node)
        }
        IconButton("编辑（保存为新分支）", systemImage: "pencil") {
            engine.beginEditing(node)
        }
        IconButton("回到这里（之后的内容保留为分支）", systemImage: "arrow.uturn.backward") {
            engine.rollback(to: node)
        }
        IconButton(node.starActionTitle, systemImage: node.isStarred ? "star.fill" : "star",
                   tint: node.isStarred ? .yellow : nil) {
            engine.toggleStar(node)
        }
        IconButton("删除这条消息（之后的内容会接到上一条后面）", systemImage: "trash") {
            pendingDelete = node
        }
    }
}

struct IconButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var tint: Color?
    let action: () -> Void
    @Environment(\.uiScale) private var uiScale

    init(_ title: LocalizedStringKey, systemImage: String, tint: Color? = nil, action: @escaping () -> Void) {

        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
                .frame(width: 22 * uiScale, height: 20 * uiScale)
                .contentShape(Rectangle())
        }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// ‹ 2 / 3 › — switches between alternative versions of a message.
struct SiblingSwitcher: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let siblings = engine.siblings(of: node)
        if siblings.count > 1, let index = siblings.firstIndex(of: node.id) {
            VersionSwitcher(index: index, count: siblings.count) { engine.switchSibling(of: node, by: $0) }
        }
    }
}

/// The ‹ n / m › control itself (message branches, manuscript block versions).
struct VersionSwitcher: View {
    let index: Int
    let count: Int
    let step: (Int) -> Void
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        HStack(spacing: 0) {
            Button { step(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 18 * uiScale, height: 20 * uiScale).contentShape(Rectangle())
            }
            .help("上一个版本")
            Text("\(index + 1) / \(count)")
                .monospacedDigit()
                .frame(minWidth: 34 * uiScale)
            Button { step(1) } label: {
                Image(systemName: "chevron.right").frame(width: 18 * uiScale, height: 20 * uiScale).contentShape(Rectangle())
            }
            .help("下一个版本")
        }
        .padding(.horizontal, 4)
    }
}

/// 添加到主稿末尾: copies the whole reply to the end of the project's manuscript (once; removing it there
/// withdraws the reference and it can be collected again).
private struct CollectButton: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        if engine.collectedBlock(for: node) != nil {
            IconButton("已定稿", systemImage: "text.badge.checkmark", tint: .accentColor) {}
        } else {
            IconButton("添加到主稿末尾", systemImage: "text.badge.plus") {
                engine.collect(node)
            }
            .disabled(!engine.canCollect(node))
        }
    }
}

/// Regenerate, with a submenu to regenerate using any other configured model.
private struct RegenerateButton: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        Menu {
            ModelMenuItems { provider, model in engine.regenerate(node, provider: provider, model: model) }
        } label: {
            Image(systemName: "arrow.clockwise")
        } primaryAction: {
            engine.regenerate(node)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 22 * uiScale)
        .help("重新生成（新分支）；长按可换模型重写")
        .disabled(engine.isGenerating(node))
    }
}

private struct ThinkingView: View {
    let text: String
    let isLive: Bool
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: Binding(get: { expanded || isLive }, set: { expanded = $0 })) {
            Text(text)
                .uiFont(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        } label: {
            Label(isLive ? "思考中" : "思考过程", systemImage: "brain")
                .uiFont(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
