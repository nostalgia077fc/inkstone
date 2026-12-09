import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(ChatEngine.self) private var engine
    @Environment(\.openWindow) private var openWindow
    @Query(sort: \Project.sortIndex) private var allProjects: [Project]
    /// Projects not in the trash.
    private var projects: [Project] { allProjects.filter { $0.deletedAt == nil } }
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @Query(sort: \ProviderConfig.sortIndex) private var providers: [ProviderConfig]

    @State private var selection: UUID?
    @State private var reviewMode = false
    @State private var importingAssets = false
    @State private var exporting: Project?
    @State private var imported: ImportedProject?
    @State private var importError: String?
    @AppStorage("showBranchMap") private var showBranchMap = true
    @AppStorage(TextSettings.uiSizeKey) private var uiFontSize = TextSizes.defaultUI
    @AppStorage(NewConversationSettings.providerKey) private var defaultProviderID = ""
    @AppStorage(NewConversationSettings.modelKey) private var defaultModel = ""

    /// The selected project, or the project of the selected conversation.
    private var selectedProject: Project? {
        projects.first { $0.id == selection } ?? selectedConversation?.project
    }

    private var selectedConversation: Conversation? {
        guard let selection else { return nil }
        let conversation = try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.id == selection })).first
        // A conversation in the trash (or inside a trashed project) is not shown.
        guard conversation?.deletedAt == nil, conversation?.project?.deletedAt == nil else { return nil }
        return conversation
    }

    /// A library asset picked in the sidebar (not one in the trash).
    private var selectedAsset: Asset? {
        guard let selection, let asset = engine.asset(id: selection), asset.deletedAt == nil else { return nil }
        return asset
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(selection: $selection, newConversation: newConversation(in:), newProject: newProject,
                        newAsset: newAsset, importAssets: { importingAssets = true },
                        importProject: exporting == nil && imported == nil ? { importProject() } : nil)
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 360)
        } detail: {
            if let conversation = selectedConversation {
                ConversationView(conversation: conversation, showBranchMap: $showBranchMap,
                                 reviewMode: reviewMode, toggleReviewMode: toggleReviewMode)
                    .id(conversation.id)
            } else if let asset = selectedAsset {
                AssetView(asset: asset, showOverview: $showBranchMap) { conversation, node in
                    selection = conversation.id
                    engine.focus(node)
                }
                .id(asset.id)
            } else if let project = projects.first(where: { $0.id == selection }) {
                // Clicking a project opens its manuscript.
                ManuscriptView(project: project, showOverview: $showBranchMap, export: { exporting = project }) { conversation, node in
                    selection = conversation.id
                    if let node { engine.focus(node) }
                }
                .id(project.id)
            } else {
                EmptyStateView(hasProviders: !providers.isEmpty) { newConversation(in: selectedProject) }
            }
        }
        .uiTextSize(uiFontSize)
        .environment(\.reviewMode, reviewMode)
        .focusedSceneValue(\.windowActions, actions)
        .onChange(of: selection) { old, _ in
            engine.endEditing()
            engine.manuscriptEditing = nil
            // Leaving a new asset that was never saved drops it, as cancelling its editor does.
            if let old, let asset = engine.asset(id: old) { engine.discardIfNeverSaved(asset) }
        }
        .onAppear(perform: seedIfNeeded)
        .sheet(item: $exporting) { ExportSheet(project: $0) }
        .sheet(item: $imported) { ImportResultSheet(result: $0.result) }
        .alert("没能导入项目", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(verbatim: importError ?? "")
        }
        .fileImporter(isPresented: $importingAssets, allowedContentTypes: Self.importTypes,
                      allowsMultipleSelection: true) { result in
            guard case let .success(urls) = result else { return }
            if let first = engine.importAssets(from: urls).first { selection = first.id }
        }
    }

    private var actions: WindowActions {
        let conversation = selectedConversation
        let lastReply = conversation.flatMap { engine.visiblePath(of: $0).last { $0.role == .assistant } }
        var actions = WindowActions(
            newConversation: { newConversation(in: selectedProject) },
            newProject: newProject,
            newAsset: newAsset,
            importAssets: { importingAssets = true },
            toggleBranchMap: { showBranchMap.toggle() },
            openBranchMapWindow: conversation.map { c in { openWindow(id: "branch-map", value: c.id) } },
            regenerate: lastReply.map { reply in { engine.regenerate(reply) } },
            stop: conversation.flatMap { c in engine.isGenerating(in: c) ? { engine.stop(c) } : nil },
            toggleReviewMode: conversation.map { _ in { toggleReviewMode() } }
        )
        // While the export sheet or an import summary is up, the File menu can't start another one.
        let busy = exporting != nil || imported != nil
        if !busy {
            actions.export = selectedProject.map { project in { exporting = project } }
            actions.importProject = { importProject() }
        }
        actions.addTutorial = {
            SampleContent.confirmAndRun(
                title: "添加使用指南？",
                message: "会在项目列表最上面加入使用指南和一个示例故事（和界面语言一致）。现有的项目和对话不受影响。",
                confirm: "添加"
            ) {
                if let project = try SampleContent.addTutorial(context, engine: engine) {
                    selection = project.id
                }
            }
        }
        #if DEBUG
        actions.loadTestData = {
            SampleContent.confirmAndRun(
                title: "载入测试数据？",
                message: "会先备份数据库，再删除所有项目、对话、主稿和素材，换成内置的使用指南和测试内容。服务商和 API 密钥不受影响。"
            ) {
                selection = nil
                try SampleContent.replaceContent(context, engine: engine)
            }
        }
        actions.copySummaries = conversation.map { c in {
            // Debug aid: every node on the visible path with its node / path summary.
            let lines = engine.visiblePath(of: c).enumerated().map { index, node in
                "#\(index + 1) \(node.role == .user ? "作者" : "AI")\n  节点摘要：\(node.summary ?? "—")\n  路径摘要：\(node.pathSummary ?? "—")"
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("标题：\(c.title)\n" + lines.joined(separator: "\n"), forType: .string)
        } }
        actions.clearContent = {
            SampleContent.confirmAndRun(
                title: "清空所有内容？",
                message: "会删除所有项目、对话、主稿和素材。服务商和 API 密钥不受影响。此操作无法撤销。"
            ) {
                selection = nil
                try SampleContent.clearContent(context, engine: engine)
            }
        }
        #endif
        return actions
    }

    /// Review mode only restyles the centre column (see ConversationView / MessageRow); the sidebar
    /// and branch map stay as they are.
    private func toggleReviewMode() {
        if !reviewMode { engine.endEditing() }
        withAnimation(.snappy) { reviewMode.toggle() }
    }

    private func defaultProviderAndModel() -> (UUID?, String) {
        let provider = providers.first { $0.id.uuidString == defaultProviderID } ?? providers.first
        let model = (provider?.id.uuidString == defaultProviderID && !defaultModel.isEmpty)
            ? defaultModel : (provider?.defaultModel ?? "")
        return (provider?.id, model)
    }

    private func newConversation(in project: Project?) {
        let target = project ?? projects.first ?? {
            let created = Project(name: String(localized: "我的项目"))
            context.insert(created)
            return created
        }()
        let (providerID, model) = defaultProviderAndModel()
        let conversation = Conversation(project: target, providerID: providerID, model: model)
        context.insert(conversation)
        selection = conversation.id
    }

    static let importTypes: [UTType] = [.plainText, UTType(filenameExtension: "md") ?? .plainText]

    /// A new, empty asset, opened in its editor.
    private func newAsset() {
        let asset = engine.createDraftAsset()
        engine.assetEditRequest = asset.id
        selection = asset.id
    }

    private func importProject() {
        switch chooseAndImportProject(engine) {
        case let .success(result)?:
            selection = result.project.id
            imported = ImportedProject(result: result)
        case let .failure(error)?:
            importError = error.localizedDescription
        case nil:
            break
        }
    }

    private func newProject() {
        let project = Project(name: String(localized: "新项目"))
        project.sortIndex = (projects.map(\.sortIndex).max() ?? 0) + 1
        context.insert(project)
        selection = project.id
    }

    private func seedIfNeeded() {
        engine.migrateLegacyAssets()
        let empty = ((try? context.fetchCount(FetchDescriptor<Project>())) ?? 1) == 0
        // The very first launch on this Mac starts with the guide and the sample story open.
        let firstLaunch = empty && !UserDefaults.standard.bool(forKey: FirstLaunch.tutorialAddedKey)
        UserDefaults.standard.set(true, forKey: FirstLaunch.tutorialAddedKey)
        if empty {
            context.insert(Project(name: String(localized: "我的项目")))
        }
        if firstLaunch, let guide = try? SampleContent.addTutorial(context, engine: engine) {
            selection = guide.sortedConversations.first?.id ?? guide.id
        }
    }
}

private struct ImportedProject: Identifiable {
    let id = UUID()
    let result: ProjectImportResult
}

struct EmptyStateView: View {
    var hasProviders: Bool
    var newConversation: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("开始写作", systemImage: "text.book.closed")
        } description: {
            Text(hasProviders
                 ? "新建一个对话。每次重写、编辑和回滚都会保留为分支，随时可以切回去。"
                 : "先添加一个服务商（Anthropic、OpenAI 兼容或 Gemini），再开始对话。")
        } actions: {
            if hasProviders {
                Button("新对话", action: newConversation)
                    .keyboardShortcut("n")
                    .buttonStyle(.borderedProminent)
            } else {
                SettingsLink { Text("添加服务商…") }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
