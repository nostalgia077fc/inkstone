import InkstoneKit
import SwiftUI

/// Replaces the transcript + composer while a message is being edited. Sidebar, toolbar and the
/// branch-map inspector stay as they are. Saving never overwrites: it creates a sibling branch.
struct MessageEditorView: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine
    @AppStorage(TextSettings.serifRepliesKey) private var serifReplies = true
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply
    @AppStorage(TextSettings.uiSizeKey) private var uiFontSize = TextSizes.defaultUI

    @State private var controller = RichTextController()
    @State private var confirmDiscard = false
    /// Guards against a shortcut and a click both firing (which would fork twice).
    @State private var finished = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let context = contextText {
                contextStrip(context)
                Divider()
            }
            RichTextEditor(controller: controller)
            Divider()
            footer
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.35))
        .onAppear {
            // Replies are edited at the reply size; the author's prompts at the UI size.
            controller.configure(bookFonts: node.role == .assistant && serifReplies,
                                 size: node.role == .assistant ? replyFontSize : uiFontSize)
            controller.onCancel = cancel
            controller.load(engine.displayText(node))
            DispatchQueue.main.async { controller.focus() }
        }
        .confirmationDialog("放弃这次修改？", isPresented: $confirmDiscard) {
            Button("放弃修改", role: .destructive) {
                finished = true
                engine.endEditing()
            }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("原消息不会受影响。")
        }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 10) {
            Button("取消", action: cancel)
                .keyboardShortcut(.cancelAction)
            Divider().frame(height: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(node.role == .user ? "编辑你的提示词" : "编辑 AI 回复")
                    .uiFont(.headline)
                HStack(spacing: 6) {
                    if node.role == .assistant, node.model != nil {
                        ModelPromptLabel(node: node)
                        Text("·")
                    }
                    Text(subtitle)
                }
                .uiFont(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            FormatButtons(controller: controller)
            Spacer()
            Button(node.role == .user ? "保存并重新生成" : "保存为新分支", action: save)
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
                .help(node.role == .user
                      ? "保存为新的分支并重新生成回复，原消息保留（⌘↩）"
                      : "保存为新的分支，原回复保留（⌘↩）")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var subtitle: LocalizedStringKey {
        if node.role == .user { return "保存后从这里分叉，原消息和它之后的内容都保留" }
        return "保存后作为新分支，原回复保留"
    }

    /// What the edited message is responding to (or what it prompted), for orientation.
    private var contextText: (label: LocalizedStringKey, text: String)? {
        guard let parentID = node.parentID, let conversation = node.conversation,
              let parent = engine.nodes(of: conversation)[parentID], !parent.text.isEmpty else { return nil }
        return (parent.role == .user ? "回复的是" : "接在这条回复之后", engine.displayText(parent))
    }

    private func contextStrip(_ context: (label: LocalizedStringKey, text: String)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(context.label)
                .uiFont(.caption)
                .foregroundStyle(.tertiary)
            Text(context.text.replacingOccurrences(of: "\n", with: " "))
                .uiFont(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
        }
        .frame(maxWidth: 720, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(controller.characterCount) 字")
                .monospacedDigit()
            if controller.isModified {
                Label("已修改", systemImage: "circle.fill")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.orange)
                    .imageScale(.small)
            }
            Spacer()
            Text("⌘B 粗体　⌘I 斜体　⌘U 下划线　⌘↩ 保存　Esc 取消")
                .foregroundStyle(.tertiary)
        }
        .uiFont(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    // MARK: Actions

    private var canSave: Bool {
        controller.isModified && controller.characterCount > 0
    }

    private func save() {
        guard canSave, !finished else { return }
        finished = true
        engine.editAndFork(node, newText: controller.markup())
        engine.endEditing()
    }

    private func cancel() {
        guard !finished else { return }
        if controller.isModified {
            confirmDiscard = true
        } else {
            engine.endEditing()
        }
    }
}

struct FormatButtons: View {
    let controller: RichTextController
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        HStack(spacing: 2) {
            button(.bold, systemImage: "bold", help: "粗体（⌘B）")
            button(.italic, systemImage: "italic", help: "斜体（⌘I）")
            button(.underline, systemImage: "underline", help: "下划线（⌘U）")
        }
        .padding(2)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
    }

    private func button(_ style: InlineStyle, systemImage: String, help: LocalizedStringKey) -> some View {
        let active = controller.activeStyles.contains(style)
        return Button {
            controller.toggle(style)
            controller.focus()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 14 * uiScale, weight: .medium))
                .frame(width: 30 * uiScale, height: 24 * uiScale)
                .background(active ? Color.accentColor.opacity(0.22) : .clear, in: .rect(cornerRadius: 6))
                .foregroundStyle(active ? Color.accentColor : .primary)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
