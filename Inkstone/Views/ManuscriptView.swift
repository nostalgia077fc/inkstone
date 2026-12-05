import InkstoneKit
import SwiftData
import SwiftUI

/// The project's manuscript (opened by clicking the project in the sidebar). Looks like a conversation in
/// review mode, without any way to talk to a model: a summary on top, then the blocks as body text.
struct ManuscriptView: View {
    let project: Project
    @Binding var showOverview: Bool
    /// Opens the conversation a block was collected from, at that reply.
    var openSource: (Conversation, MessageNode?) -> Void
    @Environment(ChatEngine.self) private var engine
    @State private var addingMilestone = false
    @State private var exporting = false

    var body: some View {
        Group {
            if let editing = engine.manuscriptEditing {
                BlockEditorView(project: project, editing: editing)
                    .id(editing)
            } else {
                ManuscriptReader(project: project, openSource: openSource)
            }
        }
        .navigationTitle(project.name)
        .navigationSubtitle(subtitle)
        .inspector(isPresented: $showOverview) {
            ManuscriptPanel(project: project, addMilestone: { addingMilestone = true })
                .inspectorColumnWidth(min: 240, ideal: 320, max: 640)
        }
        .sheet(isPresented: $addingMilestone) { MilestoneSheet(project: project) }
        .sheet(isPresented: $exporting) { ExportSheet(project: project) }
        .toolbar {
            ToolbarItem {
                Button { engine.manuscriptEditing = .new(.end) } label: {
                    Label("写一段", systemImage: "square.and.pencil")
                }
                .help("在主稿末尾写一段自己的内容")
                .disabled(engine.manuscriptEditing != nil)
            }
            ToolbarItem {
                Button { addingMilestone = true } label: {
                    Label("存里程碑", systemImage: "flag")
                }
                .keyboardShortcut("s")
                .help("在历史里存一个里程碑，可以写备注（⌘S）")
            }
            ToolbarItem {
                Button { exporting = true } label: {
                    Label("导出", systemImage: "square.and.arrow.up")
                }
                .help("导出主稿（Markdown 或纯文本），或导出整个项目")
            }
            ToolbarItem {
                Button { showOverview.toggle() } label: {
                    Label("概览", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .help("显示/隐藏概览：目录、历史和汇总（⌥⌘M）")
            }
        }
    }

    private var subtitle: String {
        let blocks = engine.blocks(of: project)
        let characters = blocks.reduce(0) { $0 + engine.text(of: $1).count }
        return String(localized: "主稿 · \(blocks.count) 块 · \(characters.formatted()) 字")
    }
}

// MARK: - Reading

private struct ManuscriptReader: View {
    let project: Project
    var openSource: (Conversation, MessageNode?) -> Void
    @Environment(ChatEngine.self) private var engine

    /// Same rhythm as the conversation transcript.
    static let blockGap: CGFloat = 24

    var body: some View {
        let blocks = engine.blocks(of: project)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ManuscriptSummaryCard(project: project, isEmpty: blocks.isEmpty)
                        .padding(.top, Self.blockGap)
                    if blocks.isEmpty {
                        Text("主稿只放已经想定的内容。在对话里把一段写到满意，再点回复下面的「添加到主稿末尾」；也可以点工具栏的「写一段」自己写。")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 60)
                    }
                    if !blocks.isEmpty {
                        Button { engine.manuscriptEditing = .new(.start) } label: {
                            Label("在开头写一段", systemImage: "text.insert")
                                .uiFont(.caption)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 10)
                        .help("在主稿最前面写一段自己的内容，比如一个标题")
                    }
                    ForEach(blocks) { block in
                        BlockRow(block: block, openSource: openSource)
                            .padding(.top, block.isStructure ? Self.blockGap * 2 : Self.blockGap)
                            .id(block.id)
                    }
                    Color.clear.frame(height: Self.blockGap * 2)
                }
                .frame(maxWidth: 780)
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: engine.manuscriptScrollTarget) { _, target in
                guard let target, blocks.contains(where: { $0.id == target }) else { return }
                jump(to: target, proxy: proxy, animated: true)
                engine.manuscriptScrollTarget = nil
            }
            .onAppear {
                // Back from the editor: return to the block that was edited or written.
                guard let target = engine.manuscriptScrollTarget, blocks.contains(where: { $0.id == target }) else { return }
                engine.manuscriptScrollTarget = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(80))
                    jump(to: target, proxy: proxy, animated: false)
                }
            }
        }
    }

    /// LazyVStack only estimates rows it hasn't laid out; a second pass lands the jump (as in the transcript).
    private func jump(to target: UUID, proxy: ScrollViewProxy, animated: Bool) {
        if animated {
            withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(target, anchor: .top) }
        } else {
            proxy.scrollTo(target, anchor: .top)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(animated ? 360 : 60))
            proxy.scrollTo(target, anchor: .top)
        }
    }
}

/// 主稿摘要: written by the auxiliary model after changes settle; can be refreshed with any model.
private struct ManuscriptSummaryCard: View {
    let project: Project
    let isEmpty: Bool
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let summarizing = engine.summarizingManuscripts.contains(project.id)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("主稿摘要")
                    .uiFont(.caption, weight: .semibold)
                    .foregroundStyle(.secondary)
                if summarizing {
                    ProgressView().controlSize(.mini)
                } else if project.manuscriptSummary != nil, engine.manuscriptSummaryIsStale(project) {
                    Text("主稿有改动，摘要待更新")
                        .uiFont(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if !isEmpty { refreshMenu.disabled(summarizing) }
            }
            Text(bodyText)
                .uiFont(.callout)
                .foregroundStyle(project.manuscriptSummary == nil ? .tertiary : .primary)
                .lineSpacing(3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 10))
    }

    private var bodyText: String {
        if let summary = project.manuscriptSummary, !summary.isEmpty { return summary }
        if isEmpty { return String(localized: "主稿还是空的。有了内容之后，这里会自动生成摘要。") }
        if engine.auxModel() == nil { return String(localized: "设置辅助模型后会自动生成摘要；也可以点右边的按钮，选一个模型生成。") }
        return String(localized: "摘要会在主稿改动后自动生成。")

    }

    private var refreshMenu: some View {
        Menu {
            Button("用辅助模型生成") { engine.summarizeManuscript(project) }
                .disabled(engine.auxModel() == nil)
            Section("选择模型") {
                ModelMenuItems { provider, model in
                    engine.summarizeManuscript(project, with: .init(provider: provider, model: model))
                }
            }
        } label: {
            Image(systemName: "arrow.clockwise")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(project.manuscriptSummary == nil ? "生成摘要" : "重新生成摘要")
    }
}

// MARK: - Block

private struct BlockRow: View {
    let block: ManuscriptBlock
    var openSource: (Conversation, MessageNode?) -> Void
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale
    @AppStorage(TextSettings.serifRepliesKey) private var serifReplies = true
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply
    @State private var isHovering = false
    @State private var confirmingRemove = false

    private var isCollected: Bool { block.sourceNodeID != nil }

    var body: some View {
        let versions = engine.versions(of: block)
        VStack(alignment: .leading, spacing: 6) {
            ReplyMarkdownView(text: engine.text(of: block),
                              typography: typography,
                              lineSpacing: replyFontSize * 0.45)
            footer(versions: versions)
                .opacity(isHovering || engine.focusedBlockID == block.id || versions.count > 1 ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 10)
        // Source bar: only on blocks collected from a conversation.
        .overlay(alignment: .leading) {
            if isCollected {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor.opacity(isHovering ? 0.6 : 0.3))
                    .frame(width: 3)
                    .padding(.bottom, 26 * uiScale)
                    .help(sourceDescription)
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .simultaneousGesture(TapGesture().onEnded { engine.focusedBlockID = block.id })
        .confirmationDialog(isCollected ? "从主稿中移除这一块？" : "删除这一块？", isPresented: $confirmingRemove) {
            Button(isCollected ? "移除" : "删除", role: .destructive) { engine.remove(block) }
        } message: {
            Text(isCollected
                 ? "等于撤销对这条回复的引用。对话里的原回复不受影响，之后可以重新添加。会记入历史。"
                 : "会记入历史。")
        }
    }

    /// Structure markers read as headings.
    private var typography: ReplyTypography {
        let base = ReplyTypography(size: CGFloat(replyFontSize), bookFonts: serifReplies)
        return block.isStructure ? base.scaled(1.3) : base
    }

    private func footer(versions: [BlockVersion]) -> some View {
        HStack(spacing: 2) {
            sourceLabel
                .padding(.trailing, 6)
            if versions.count > 1, let current = engine.currentVersion(of: block),
               let index = versions.firstIndex(where: { $0.id == current.id }) {
                VersionSwitcher(index: index, count: versions.count) { engine.switchVersion(of: block, by: $0) }
            }
            IconButton("编辑（保存为新版本，原文保留）", systemImage: "pencil") {
                engine.manuscriptEditing = .block(block.id)
            }
            IconButton("在下面写一段", systemImage: "text.insert") {
                engine.manuscriptEditing = .new(.after(block.id))
            }
            IconButton(block.isStructure ? "取消结构标识" : "设为结构标识（作为分界标题，进入目录）",
                       systemImage: block.isStructure ? "star.fill" : "star",
                       tint: block.isStructure ? .yellow : nil) {
                engine.toggleStructure(block)
            }
            IconButton(isCollected ? "从主稿中移除" : "删除这一块", systemImage: "trash") {
                confirmingRemove = true
            }
        }
        .uiFont(.caption)
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
    }

    @ViewBuilder
    private var sourceLabel: some View {
        if isCollected {
            let conversation = engine.sourceConversation(of: block)
            Button {
                if let conversation { openSource(conversation, engine.sourceNode(of: block)) }
            } label: {
                Label(sourceDescription, systemImage: "arrow.turn.up.left")
                    .lineLimit(1)
            }
            .buttonStyle(.borderless)
            .disabled(conversation == nil)
            .help(conversation == nil ? "来源对话已不在（可能在回收站里）" : "打开来源对话，定位到这条回复")
        } else {
            Text("作者撰写")
        }
    }

    private var sourceDescription: String {
        var parts = ["「\(block.sourceConversationTitle)」"]
        if !block.sourceModel.isEmpty { parts.append(MessageNode.displaySource(block.sourceModel)) }
        if let date = block.sourceDate { parts.append(date.formatted(date: .abbreviated, time: .shortened)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Milestone

private struct MilestoneSheet: View {
    let project: Project
    @Environment(ChatEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("存里程碑").uiFont(.headline)
            Text("在主稿历史里留一个标记，方便以后回看这一刻。")
                .uiFont(.callout)
                .foregroundStyle(.secondary)
            TextField("备注（可不填），例如：第一幕初稿完成", text: $note)
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("取消", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("存里程碑", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func save() {
        engine.addMilestone(to: project, note: note)
        dismiss()
    }
}
