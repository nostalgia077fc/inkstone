import InkstoneKit
import SwiftData
import SwiftUI

struct ConversationView: View {
    @Bindable var conversation: Conversation
    @Binding var showBranchMap: Bool
    var reviewMode = false
    var toggleReviewMode: () -> Void = {}
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let path = engine.visiblePath(of: conversation)
        Group {
            if !reviewMode, let id = engine.editingNodeID, let node = engine.nodes(of: conversation)[id] {
                MessageEditorView(node: node)
                    .id(id)
            } else {
                VStack(spacing: 0) {
                    TranscriptView(conversation: conversation, path: path)
                    if !reviewMode {
                        ComposerView(conversation: conversation, path: path)
                    }
                }
            }
        }
        .environment(\.reviewMode, reviewMode)
        .navigationTitle(conversation.displayTitle)
        .navigationSubtitle(conversation.project?.name ?? "")
        .inspector(isPresented: $showBranchMap) {
            BranchMapPanel(conversation: conversation)
                .inspectorColumnWidth(min: 240, ideal: 320, max: 640)
        }
        .onExitCommand { if reviewMode { toggleReviewMode() } }
        .toolbar {
            ToolbarItem {
                Button(action: toggleReviewMode) {
                    Label(reviewMode ? "退出审阅模式" : "审阅模式",
                          systemImage: reviewMode ? "doc.plaintext.fill" : "doc.plaintext")
                }
                .help(reviewMode ? "退出审阅模式（⇧⌘R / Esc）" : "审阅模式：中间只留下正文，连贯通读（⇧⌘R）")
            }
            // Last, so it sits at the far right as on the manuscript and asset pages.
            ToolbarItem {
                Button {
                    showBranchMap.toggle()
                } label: {
                    Label("概览", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .help("显示/隐藏概览：结构、分支和汇总（⌥⌘M）")
            }
        }
    }
}

// MARK: - Transcript

private struct TranscriptView: View {
    let conversation: Conversation
    let path: [MessageNode]
    @Environment(ChatEngine.self) private var engine
    @State private var pinnedToBottom = true

    /// Space above every message. It is part of the row, so jumping to a message (anchor .top) leaves
    /// exactly the same gap as above the first message of the conversation.
    static let messageGap: CGFloat = 24
    private static let bottomID = "transcript-bottom"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if path.isEmpty {
                        Text("写下第一句话。之后的每次重写、编辑和回滚都会作为分支保留下来。")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 80)
                    }
                    let checkpoint = path.lastIndex(where: \.isCheckpoint)
                    ForEach(Array(path.enumerated()), id: \.element.id) { index, node in
                        MessageRow(node: node)
                            .padding(.top, Self.messageGap)
                            // Sent to the model only as the story so far: slightly faded.
                            .opacity(checkpoint.map { index <= $0 } == true ? 0.6 : 1)
                            .id(node.id)
                        if index == checkpoint {
                            CheckpointDivider(node: node, count: index + 1)
                                .padding(.top, Self.messageGap)
                        }
                    }
                    Color.clear.frame(height: Self.messageGap).id(Self.bottomID)
                }
                .frame(maxWidth: 780)
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
            }
            // Conversations open at the latest message, except the tutorial's, which are read from the top.
            .defaultScrollAnchor(ReadingSettings.opensAtTop(conversation.id, engine.defaults) ? .top : .bottom,
                                 for: .initialOffset)
            .onScrollGeometryChange(for: Bool.self, of: { geometry in
                geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - 40
            }) { _, atBottom in
                pinnedToBottom = atBottom
            }
            // Follow a streaming reply only while the reader is already at the bottom.
            .onChange(of: path.last?.text.count) {
                if pinnedToBottom { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
            }
            .onChange(of: engine.scrollTarget) { _, target in
                guard let target, path.contains(where: { $0.id == target }) else { return }
                jump(to: target, proxy: proxy, animated: true)
                engine.scrollTarget = nil
            }
            .onAppear {
                // A target set while the transcript was hidden (e.g. by the editor) would otherwise be
                // missed, and the initial bottom anchor would win. Wait for the first layout pass.
                guard let target = engine.scrollTarget, path.contains(where: { $0.id == target }) else { return }
                engine.scrollTarget = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(80))
                    jump(to: target, proxy: proxy, animated: false)
                }
            }
        }
    }

    /// Every jump in the app goes through here. LazyVStack only estimates the height of rows it hasn't
    /// laid out yet, so a long jump can land off target; a second, unanimated pass corrects it.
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

/// Under a compression checkpoint: everything above reaches the model as the story so far.
private struct CheckpointDivider: View {
    let node: MessageNode
    let count: Int
    @Environment(ChatEngine.self) private var engine
    @State private var viewing = false

    var body: some View {
        HStack(spacing: 10) {
            line
            HStack(spacing: 6) {
                Image(systemName: "rectangle.compress.vertical")
                Text("以上 \(count) 条以前情提要发送给模型")
                Button("查看提要") { viewing = true }
                    .buttonStyle(.link)
            }
            .uiFont(.caption)
            .foregroundStyle(.purple)
            .fixedSize()
            line
        }
        .sheet(isPresented: $viewing) { StorySoFarEditor(node: node) }
    }

    private var line: some View {
        Rectangle().fill(.purple.opacity(0.35)).frame(height: 1)
    }
}
