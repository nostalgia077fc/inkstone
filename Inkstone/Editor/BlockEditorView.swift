import InkstoneKit
import SwiftUI

/// Covers the manuscript while a block is edited or a new one is written (like MessageEditorView covers
/// the transcript). Saving an edit adds a version; the original and its source stay as they were.
struct BlockEditorView: View {
    let project: Project
    let editing: ManuscriptEditing
    @Environment(ChatEngine.self) private var engine
    @AppStorage(TextSettings.serifRepliesKey) private var serifReplies = true
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply

    @State private var controller = RichTextController()
    @State private var confirmDiscard = false
    /// Guards against a shortcut and a click both firing.
    @State private var finished = false

    /// The block being edited, or the one the new block goes after.
    private var block: ManuscriptBlock? {
        let id: UUID? = switch editing {
        case let .block(id): id
        case let .new(.after(id)): id
        case .new: nil
        }
        return id.flatMap { id in engine.blocks(of: project).first { $0.id == id } }
    }

    private var isNew: Bool {
        if case .new = editing { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if isNew, let block {
                contextStrip(engine.text(of: block))
                Divider()
            }
            RichTextEditor(controller: controller)
            Divider()
            footer
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.35))
        .onAppear {
            controller.configure(bookFonts: serifReplies, size: replyFontSize)
            controller.onCancel = cancel
            controller.load(isNew ? "" : block.map { engine.text(of: $0) } ?? "")
            DispatchQueue.main.async { controller.focus() }
        }
        .confirmationDialog("放弃这次修改？", isPresented: $confirmDiscard) {
            Button("放弃修改", role: .destructive) { close() }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text(isNew ? "写的内容不会加入主稿。" : "主稿里这一块不会受影响。")
        }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: 10) {
            Button("取消", action: cancel)
                .keyboardShortcut(.cancelAction)
            Divider().frame(height: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(isNew ? "写一段" : "编辑主稿")
                    .uiFont(.headline)
                Text(subtitle)
                    .uiFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            FormatButtons(controller: controller)
            Spacer()
            Button(isNew ? "加入主稿" : "保存为新版本", action: save)
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
                .help(isNew ? "加入主稿（⌘↩）" : "保存为这一块的新版本，原文保留，可以切换回去（⌘↩）")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var subtitle: LocalizedStringKey {
        if !isNew {
            return block?.sourceNodeID != nil ? "保存后成为新版本，定稿时的原文和来源不变" : "保存后成为新版本，之前的版本保留"
        }
        if case .new(.start) = editing { return "加在主稿开头" }
        return block == nil ? "加在主稿末尾" : "插在下面这一块之后"
    }

    private func contextStrip(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("接在")
                .uiFont(.caption)
                .foregroundStyle(.tertiary)
            Text(text.replacingOccurrences(of: "\n", with: " "))
                .uiFont(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.head)
            Text("之后")
                .uiFont(.caption)
                .foregroundStyle(.tertiary)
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
        let text = controller.markup()
        if case let .new(position) = editing {
            engine.write(text, in: project, at: position)
        } else if let block {
            engine.edit(block, newText: text)
        }
        engine.manuscriptEditing = nil
    }

    private func cancel() {
        guard !finished else { return }
        if controller.isModified {
            confirmDiscard = true
        } else {
            close()
        }
    }

    private func close() {
        finished = true
        if case let .block(id) = editing { engine.manuscriptScrollTarget = id }
        if case let .new(.after(id)) = editing { engine.manuscriptScrollTarget = id }
        engine.manuscriptEditing = nil
    }
}
