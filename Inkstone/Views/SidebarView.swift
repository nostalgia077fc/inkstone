import SwiftData
import SwiftUI

struct SidebarView: View {
    @Environment(\.modelContext) private var context
    @Environment(ChatEngine.self) private var engine
    @Query(sort: \Project.sortIndex) private var allProjects: [Project]
    @Query(filter: #Predicate<Asset> { $0.deletedAt == nil }) private var libraryAssets: [Asset]

    @Binding var selection: UUID?
    var newConversation: (Project?) -> Void
    var newProject: () -> Void
    var newAsset: () -> Void
    var importAssets: () -> Void
    /// Nil while an export or import sheet is up.
    var importProject: (() -> Void)?

    /// Projects not in the trash.
    private var projects: [Project] { allProjects.filter { $0.deletedAt == nil } }

    @State private var expanded: Set<UUID> = []
    @State private var renaming: RenameTarget?
    @State private var renameText = ""
    @State private var showTrash = false
    @Environment(\.uiScale) private var uiScale

    /// Lines the asset names up with the conversation titles, which sit one disclosure level in.
    private static let childIndent: CGFloat = 12

    private var assets: [Asset] {
        libraryAssets.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(projects) { project in
                    DisclosureGroup(isExpanded: binding(for: project)) {
                        ForEach(project.sortedConversations) { conversation in
                            ConversationRow(conversation: conversation, isGenerating: engine.isGenerating(in: conversation))
                                .tag(conversation.id)
                                .contextMenu { conversationMenu(conversation) }
                        }
                    } label: {
                        Label(project.name, systemImage: "book.closed")
                            .uiFont(.body)
                            // Selectable, so "new conversation" knows which project is meant
                            // even before the project has any conversations.
                            .tag(project.id)
                            .help("打开主稿")
                            .contextMenu { projectMenu(project) }
                    }
                }
            } header: {
                Text("项目库").uiFont(.subheadline, weight: .semibold)
            }

            Section {
                if assets.isEmpty {
                    Text("还没有素材。点左下角的 ＋ 新建一份，或导入 .md、.txt 文件。在对话里输入 @ 就能引用。")
                        .uiFont(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.leading, Self.childIndent)
                        .selectionDisabled()
                }
                ForEach(assets) { asset in
                    AssetRow(asset: asset)
                        .padding(.leading, Self.childIndent)
                        .tag(asset.id)
                        .contextMenu {
                            Button("移到回收站", role: .destructive) {
                                if selection == asset.id { selection = nil }
                                engine.moveToTrash(asset)
                            }
                        }
                }
            } header: {
                Text("素材库").uiFont(.subheadline, weight: .semibold)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack {
                // Occasional actions live here; the toolbar keeps only 新对话, which is used all the time.
                Menu {
                    Button("新项目", action: newProject)
                    Button("新建素材", action: newAsset)
                    Divider()
                    Button("导入素材…", action: importAssets)
                    Button("导入项目…") { importProject?() }
                        .disabled(importProject == nil)
                } label: {
                    // Same size and weight as the trash button on the other side.
                    // AppKit draws a menu button's image at the image's own size, so the size goes into the
                    // image itself: the same point size as the trash button's callout glyph.
                    Image(nsImage: Self.plusImage(pointSize: NSFont.preferredFont(forTextStyle: .callout).pointSize * uiScale))
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .menuIndicator(.hidden)
                .foregroundStyle(.secondary)
                .fixedSize()
                .help("新项目、新建素材、导入")
                .accessibilityLabel("新建或导入")
                Spacer()
                TrashButton(isPresented: $showTrash)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .toolbar {
            ToolbarItem {
                Button { newConversation(currentProject) } label: {
                    Label("新对话", systemImage: "square.and.pencil")
                }
                .help("新对话（⌘N）")
            }
        }
        .onAppear { expanded.formUnion(projects.map(\.id)) }
        .onChange(of: projects.map(\.id)) { old, new in
            expanded.formUnion(Set(new).subtracting(old))
        }
        .onChange(of: selection) { _, id in
            if let project = projects.first(where: { $0.conversations?.contains { $0.id == id } == true }) {
                expanded.insert(project.id)
            }
        }
        .alert("重命名", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("名称", text: $renameText)
            Button("取消", role: .cancel) {}
            Button("确定") { applyRename() }
        }
    }

    private static func plusImage(pointSize: CGFloat) -> NSImage {
        let image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .medium)) ?? NSImage()
        image.isTemplate = true
        return image
    }

    /// The selected project, or the project of the selected conversation, else the first one.
    private var currentProject: Project? {
        projects.first { $0.id == selection }
            ?? projects.first { $0.conversations?.contains { $0.id == selection } == true }
            ?? projects.first
    }

    private func binding(for project: Project) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(project.id) },
            set: { if $0 { expanded.insert(project.id) } else { expanded.remove(project.id) } }
        )
    }

    @ViewBuilder
    private func projectMenu(_ project: Project) -> some View {
        Button("新对话") { newConversation(project) }
        Button("重命名…") {
            renameText = project.name
            renaming = .project(project)
        }
        Divider()
        Button("移到回收站", role: .destructive) { moveToTrash(project) }
    }

    @ViewBuilder
    private func conversationMenu(_ conversation: Conversation) -> some View {
        Button("重命名…") {
            renameText = conversation.displayTitle
            renaming = .conversation(conversation)
        }
        Menu("移动到") {
            ForEach(projects.filter { $0.id != conversation.project?.id }) { project in
                Button(project.name) { conversation.project = project }
            }
        }
        Divider()
        Button("移到回收站", role: .destructive) { moveToTrash(conversation) }
    }

    private func applyRename() {
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        switch renaming {
        case let .project(project): project.name = name
        case let .conversation(conversation): conversation.title = name
        case nil: break
        }
        renaming = nil
    }

    /// Soft delete: the project (and its conversations with it) goes to the trash and can be restored.
    private func moveToTrash(_ project: Project) {
        if project.id == selection || project.conversations?.contains(where: { $0.id == selection }) == true {
            selection = nil
        }
        project.conversations?.forEach(engine.stop)
        project.deletedAt = .now
    }

    private func moveToTrash(_ conversation: Conversation) {
        if conversation.id == selection { selection = nil }
        engine.stop(conversation)
        conversation.deletedAt = .now
    }

    enum RenameTarget {
        case project(Project)
        case conversation(Conversation)
    }
}

private struct ConversationRow: View {
    let conversation: Conversation
    let isGenerating: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(conversation.displayTitle)
                .uiFont(.body)
                .lineLimit(1)
            Spacer(minLength: 4)
            if isGenerating {
                ProgressView().controlSize(.mini)
            } else {
                let branches = branchCount
                if branches > 1 {
                    Label("\(branches)", systemImage: "arrow.triangle.branch")
                        .labelStyle(.titleAndIcon)
                        .uiFont(.caption2)
                        .foregroundStyle(.secondary)
                        .help("\(branches) 条分支")
                }
            }
        }
    }

    private var branchCount: Int {
        let nodes = conversation.nodes ?? []
        let parents = Set(nodes.compactMap(\.parentID))
        return nodes.filter { !parents.contains($0.id) }.count
    }
}

private struct AssetRow: View {
    let asset: Asset

    var body: some View {
        HStack(spacing: 6) {
            Text(asset.name)
                .uiFont(.body)
                .lineLimit(1)
            Spacer(minLength: 4)
            // Styled like a conversation's branch count: small, secondary, at the trailing edge.
            if asset.sourceConversationID != nil {
                Image(systemName: "bubble.left.and.bubble.right")
                    .uiFont(.caption2)
                    .foregroundStyle(.secondary)
                    .help("前情快照：由一个对话压缩而来，只读")
            }
        }
    }
}
