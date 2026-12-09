import SwiftData
import SwiftUI

/// Every node that has siblings starts an alternative branch; list them with label / summary / preview.
struct BranchListView: View {
    let conversation: Conversation
    @Environment(ChatEngine.self) private var engine
    @State private var renaming: MessageNode?
    @State private var labelText = ""

    var body: some View {
        let snapshot = engine.snapshot(of: conversation)
        let tree = snapshot.index
        let layout = snapshot.layout
        let head = engine.headID(of: conversation, in: tree)
        let activePath = Set(head.map(tree.path(to:)) ?? [])
        let branchStarts = tree.nodes.keys
            .filter { tree.siblings(of: $0).count > 1 }
            .compactMap { snapshot.lookup[$0] }
            .sorted {
                let a = layout.positions[$0.id], b = layout.positions[$1.id]
                return (a?.row ?? 0, a?.column ?? 0) < (b?.row ?? 0, b?.column ?? 0)
            }

        VStack(spacing: 0) {
            // A fixed bar rather than a List section header: the inset list drew the header's
            // full-width separator over the first row's inset one, so the line looked uneven.
            InspectorHeader("分支 · \(branchStarts.count)") {
                if !branchStarts.isEmpty {
                    Button("全部摘要") {
                        for node in branchStarts where node.validSummary == nil { engine.summarize(node) }
                    }
                    .buttonStyle(.borderless)
                    .uiFont(.caption)
                    .padding(.trailing, 6)
                    .help("为还没有摘要的分支生成一句话摘要")
                }
            }
            List {
                Section {
                    if branchStarts.isEmpty {
                        Text("还没有分支。重新生成、编辑消息或回到历史节点后继续写，都会产生分支。")
                            .uiFont(.callout)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(branchStarts) { node in
                        BranchRow(
                            node: node,
                            isActive: activePath.contains(node.id),
                            depth: tree.depth(of: node.id),
                            siblingIndex: (tree.siblings(of: node.id).firstIndex(of: node.id) ?? 0) + 1,
                            isSummarizing: engine.summarizing.contains(node.id),
                            isFocused: engine.focusedNodeID == node.id
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { engine.focus(node) }
                        .contextMenu {
                            Button("命名分支…") {
                                labelText = node.label ?? ""
                                renaming = node
                            }
                            SummarizeMenuItems(node: node)
                            CompressionMenuItems(node: node)
                            Button(node.starActionTitle) { engine.toggleStar(node) }
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
        .alert("命名分支", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("例如：房东更可疑", text: $labelText)
            Button("取消", role: .cancel) {}
            Button("确定") {
                let label = labelText.trimmingCharacters(in: .whitespacesAndNewlines)
                renaming?.label = label.isEmpty ? nil : label
                renaming = nil
            }
        }
    }
}

private struct BranchRow: View {
    let node: MessageNode
    let isActive: Bool
    let depth: Int
    let siblingIndex: Int
    let isSummarizing: Bool
    let isFocused: Bool
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(isActive ? Color.accentColor : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title)
                        .uiFont(.body, weight: isActive ? .semibold : .regular)
                        .lineLimit(2)
                        // Same preview as hovering the node on the map (includes the path summary).
                        .onHover { hovering in
                            if hovering { NodePreviewPanel.show(node, scale: uiScale, engine: engine) } else { NodePreviewPanel.hide() }
                        }
                    if node.isStarred {
                        Image(systemName: "star.fill").foregroundStyle(.yellow).uiFont(.caption2)
                    }
                }
                HStack(spacing: 0) {
                    Text("第 \(depth + 1) 层 · 版本 \(siblingIndex) · ")
                    if node.role == .user {
                        Text("作者改写")
                    } else {
                        ModelPromptLabel(node: node)
                    }
                }
                .uiFont(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isSummarizing {
                ProgressView().controlSize(.mini)
            } else if let error = engine.summaryErrors[node.id] {
                Button { engine.summarize(node) } label: {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                .buttonStyle(.borderless)
                .help("摘要失败：\(error)。点一下重试")
            } else if node.validSummary == nil && node.label == nil {
                Button { engine.summarize(node) } label: { Image(systemName: "sparkles") }
                    .buttonStyle(.borderless)
                    .help("生成摘要")
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(isFocused ? Color.accentColor.opacity(0.12) : nil)
    }

    private var title: String {
        if let label = node.label { return label }
        if let summary = node.validSummary { return summary }
        let preview = engine.displayText(node).replacingOccurrences(of: "\n", with: " ")
        return preview.isEmpty ? String(localized: "（空）") : String(preview.prefix(40))
    }
}

/// 生成摘要 with the auxiliary (or conversation) model, plus a submenu to pick any configured model.
struct SummarizeMenuItems: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        Button(node.validSummary == nil ? "生成摘要" : "重新生成摘要") { engine.summarize(node) }
        Menu("用其他模型生成摘要") {
            ModelMenuItems { provider, model in engine.summarize(node, with: .init(provider: provider, model: model)) }
        }
    }
}

/// 压缩到这里 / 查看提要 / 取消压缩, for the map and the message menus.
struct CompressionMenuItems: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        if node.isCheckpoint {
            Button("取消压缩（重新发送原文）") { engine.removeCompression(node) }
        } else if let conversation = node.conversation, canCompress(in: conversation) {
            Button("压缩到这里") { engine.compress(upTo: node) }
                .disabled(engine.compressing.contains(conversation.id))
        }
    }

    /// Only past the checkpoint that is already in use on this node's path.
    private func canCompress(in conversation: Conversation) -> Bool {
        !engine.path(to: node.id, in: conversation).dropLast().contains(where: \.isCheckpoint)
    }
}
