import InkstoneKit
import SwiftData
import SwiftUI

/// One library asset, opened from the sidebar. Read-only until 编辑; 保存 adds a new version, and
/// older versions stay viewable. The Overview lists the versions and the messages that referenced it.
struct AssetView: View {
    let asset: Asset
    @Binding var showOverview: Bool
    /// Opens a conversation at the message that referenced the asset.
    var openReference: (Conversation, MessageNode) -> Void
    @Environment(ChatEngine.self) private var engine
    @State private var viewingID: UUID?
    @State private var editing = false

    /// The version on screen: the one picked in the history, else the newest.
    private var shown: AssetVersion? {
        let versions = asset.versions ?? []
        return versions.first { $0.id == viewingID } ?? asset.currentVersion
    }

    var body: some View {
        Group {
            if editing {
                AssetEditor(asset: asset) { saved in
                    editing = false
                    viewingID = nil
                    if !saved { engine.discardIfNeverSaved(asset) }
                }
            } else {
                AssetReader(asset: asset, version: shown, viewingID: $viewingID, openSource: openSource)
            }
        }
        .navigationTitle(asset.name)
        .navigationSubtitle(subtitle)
        .inspector(isPresented: $showOverview) {
            AssetPanel(asset: asset, viewingID: $viewingID, openReference: openReference)
                .inspectorColumnWidth(min: 240, ideal: 320, max: 640)
        }
        .toolbar {
            if asset.sourceConversationID == nil {
                ToolbarItem {
                    Button { editing = true } label: {
                        Label("编辑", systemImage: "pencil")
                    }
                    .help("编辑这份素材，保存后成为新的一版；已经引用的旧版不受影响")
                    .disabled(editing)
                }
            }
            ToolbarItem {
                Button { showOverview.toggle() } label: {
                    Label("概览", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .help("显示/隐藏概览：版本和引用（⌥⌘M）")
            }
        }
        .onAppear {
            if engine.assetEditRequest == asset.id, asset.sourceConversationID == nil {
                engine.assetEditRequest = nil
                editing = true
            }
        }
    }

    /// Opens the conversation a snapshot was made from, at the message it was compressed up to.
    private var openSource: (() -> Void)? {
        guard let source = engine.sourceConversation(of: asset), source.deletedAt == nil else { return nil }
        return {
            let node = shown?.sourceNodeID.flatMap { id in (source.nodes ?? []).first { $0.id == id } }
                ?? engine.visiblePath(of: source).last
            if let node { openReference(source, node) }
        }
    }

    private var subtitle: String {
        let count = asset.versions?.count ?? 0
        let characters = engine.displayText(asset.currentVersion?.text ?? "").count
        return String(localized: "素材 · \(count) 版 · \(characters.formatted()) 字")
    }
}

// MARK: - Reading

private struct AssetReader: View {
    let asset: Asset
    let version: AssetVersion?
    @Binding var viewingID: UUID?
    var openSource: (() -> Void)?
    @Environment(ChatEngine.self) private var engine
    @AppStorage(TextSettings.serifRepliesKey) private var serifReplies = true
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let version {
                    header(version)
                    if asset.sourceConversationID != nil {
                        snapshotNote
                    }
                    if version.text.isEmpty {
                        Text("这一版是空的。点工具栏的「编辑」写点内容。")
                            .foregroundStyle(.secondary)
                    } else {
                        ReplyMarkdownView(text: engine.displayText(version.text),
                                          typography: ReplyTypography(size: CGFloat(replyFontSize), bookFonts: serifReplies),
                                          lineSpacing: replyFontSize * 0.45)
                    }
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
    }

    /// Snapshots are made by the app: they say where they came from instead of offering 编辑.
    private var snapshotNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "bubble.left.and.text.bubble.right")
            Text("这是一个对话压缩后的快照，只读。对话写了新内容后，在别的对话里再 @ 它，会存成新的一版。")
            Spacer()
            if let openSource {
                Button("打开对话", action: openSource)
                    .controlSize(.small)
            }
        }
        .uiFont(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private func header(_ version: AssetVersion) -> some View {
        let isCurrent = version.id == asset.currentVersion?.id
        return HStack(spacing: 8) {
            Text(version.title)
                .font(.system(size: CGFloat(replyFontSize) * 1.3, weight: .semibold))
            Text(isCurrent ? String(localized: "第 \(version.number) 版 · 当前") : String(localized: "第 \(version.number) 版"))
                .uiFont(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            if !isCurrent {
                Button("回到当前版本") { viewingID = nil }
                    .controlSize(.small)
            }
        }
    }
}

// MARK: - Editing

private struct AssetEditor: View {
    let asset: Asset
    /// Called with whether a version was saved.
    var done: (Bool) -> Void
    @Environment(ChatEngine.self) private var engine
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply
    @State private var title = ""
    @State private var text = ""
    @FocusState private var focus: Field?

    private enum Field { case title, text }

    var body: some View {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = engine.assetTitleTaken(trimmed, except: asset)
        let unchanged = asset.currentVersion != nil
            && trimmed == asset.currentVersion?.title && text == asset.currentVersion?.text
        VStack(alignment: .leading, spacing: 12) {
            TextField("标题", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: CGFloat(replyFontSize) * 1.3, weight: .semibold))
                .focused($focus, equals: .title)
            if taken {
                Text("素材库里已经有一份叫「\(trimmed)」的素材。@ 靠标题找素材，换一个吧。")
                    .uiFont(.callout)
                    .foregroundStyle(.red)
            }
            TextEditor(text: $text)
                .font(.system(size: CGFloat(replyFontSize)))
                .lineSpacing(replyFontSize * 0.3)
                .scrollContentBackground(.hidden)
                .focused($focus, equals: .text)
                .padding(8)
                .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 8))
            HStack {
                Text("保存后成为第 \((asset.currentVersion?.number ?? 0) + 1) 版。之前 @ 过的地方仍然用当时那一版，之后的 @ 用新版。")
                    .uiFont(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("取消", role: .cancel) { done(false) }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    if engine.saveAssetVersion(asset, title: trimmed, text: text) { done(true) }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(trimmed.isEmpty || taken || unchanged)
            }
        }
        .frame(maxWidth: 780)
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .onAppear {
            title = asset.currentVersion?.title ?? asset.name
            text = asset.currentVersion?.text ?? ""
            focus = text.isEmpty ? .title : .text
        }
    }
}

// MARK: - Overview

/// 版本 · N and 引用 · N, laid out like the other Overview panes.
private struct AssetPanel: View {
    let asset: Asset
    @Binding var viewingID: UUID?
    var openReference: (Conversation, MessageNode) -> Void
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let versions = asset.sortedVersions.reversed()
        let references = engine.references(to: asset)
        VSplitView {
            VStack(spacing: 0) {
                InspectorHeader("版本 · \(versions.count)")
                List(Array(versions)) { version in
                    let isShown = version.id == (viewingID ?? asset.currentVersion?.id)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "第 \(version.number) 版 · \(version.title)"))
                            .uiFont(.body, weight: isShown ? .semibold : .regular)
                            .lineLimit(1)
                        Text(String(localized: "\(version.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(engine.displayText(version.text).count.formatted()) 字"))
                            .uiFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { viewingID = version.id == asset.currentVersion?.id ? nil : version.id }
                }
                .listStyle(.inset)
            }
            .frame(minHeight: 120, idealHeight: 240)
            VStack(spacing: 0) {
                InspectorHeader("引用 · \(references.count)")
                List {
                    if references.isEmpty {
                        Text("在对话的输入框里写 @\(asset.name)，发送后这里会列出引用它的消息。")
                            .uiFont(.callout)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(references, id: \.node.id) { reference in
                        ReferenceRow(node: reference.node, version: reference.version)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let conversation = reference.node.conversation { openReference(conversation, reference.node) }
                            }
                    }
                }
                .listStyle(.inset)
            }
            .frame(minHeight: 120, idealHeight: 300)
        }
    }
}

private struct ReferenceRow: View {
    let node: MessageNode
    let version: AssetVersion
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(engine.displayText(node).replacingOccurrences(of: "\n", with: " "))
                .uiFont(.body)
                .lineLimit(2)
            Text(String(localized: "\(node.conversation?.displayTitle ?? "") · 第 \(version.number) 版"))
                .uiFont(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
        .help("打开这条消息")
    }
}
