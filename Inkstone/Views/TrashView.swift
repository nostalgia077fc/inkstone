import SwiftData
import SwiftUI

/// Bottom-right of the sidebar: opens the trash. Shows how many items are in it.
struct TrashButton: View {
    @Binding var isPresented: Bool
    @Query(filter: #Predicate<Project> { $0.deletedAt != nil }) private var trashedProjects: [Project]
    @Query(filter: #Predicate<Conversation> { $0.deletedAt != nil }) private var trashedConversations: [Conversation]
    @Query(filter: #Predicate<Asset> { $0.deletedAt != nil }) private var trashedAssets: [Asset]
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        let count = trashedProjects.count + trashedConversations.count + trashedAssets.count
        Button { isPresented.toggle() } label: {
            HStack(spacing: 3) {
                Image(systemName: count > 0 ? "trash.fill" : "trash")
                if count > 0 { Text("\(count)").monospacedDigit() }
            }
            .uiFont(.callout)
            .frame(minWidth: 26 * uiScale, minHeight: 22 * uiScale)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .help("回收站")
        .accessibilityLabel("回收站")
        .popover(isPresented: $isPresented, arrowEdge: .trailing) {
            TrashView()
        }
    }
}

/// Deleted projects, conversations and assets. Restore puts them back; 彻底删除 / 清空 remove them for good.
struct TrashView: View {
    @Environment(\.modelContext) private var context
    @Environment(ChatEngine.self) private var engine
    @Query(filter: #Predicate<Project> { $0.deletedAt != nil }, sort: \Project.deletedAt, order: .reverse)
    private var projects: [Project]
    @Query(filter: #Predicate<Conversation> { $0.deletedAt != nil }, sort: \Conversation.deletedAt, order: .reverse)
    private var conversations: [Conversation]
    @Query(filter: #Predicate<Asset> { $0.deletedAt != nil }, sort: \Asset.deletedAt, order: .reverse)
    private var assets: [Asset]
    @State private var confirmEmpty = false
    @State private var pendingPurge: Purge?

    private enum Purge {
        case project(Project), conversation(Conversation), asset(Asset)
    }

    /// Conversations whose project is itself in the trash come back with the project, so they are
    /// listed under it rather than on their own.
    private var looseConversations: [Conversation] {
        conversations.filter { $0.project?.deletedAt == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("回收站").font(.headline)
                Spacer()
                Button("清空回收站", role: .destructive) { confirmEmpty = true }
                    .disabled(projects.isEmpty && conversations.isEmpty && assets.isEmpty)
            }
            .padding(12)
            Divider()
            if projects.isEmpty && looseConversations.isEmpty && assets.isEmpty {
                ContentUnavailableView("回收站是空的", systemImage: "trash",
                                       description: Text("删除的项目、对话和素材会先放在这里，可以随时还原。"))
                    .frame(height: 220)
            } else {
                List {
                    if !projects.isEmpty {
                        Section("项目") {
                            ForEach(projects) { project in
                                row(title: project.name,
                                    detail: String(localized: "\(project.sortedConversations.count) 个对话"),
                                    deletedAt: project.deletedAt,
                                    restore: { project.deletedAt = nil },
                                    purge: { pendingPurge = .project(project) })
                            }
                        }
                    }
                    if !looseConversations.isEmpty {
                        Section("对话") {
                            ForEach(looseConversations) { conversation in
                                row(title: conversation.displayTitle,
                                    detail: conversation.project?.name ?? String(localized: "无项目"),
                                    deletedAt: conversation.deletedAt,
                                    restore: { conversation.deletedAt = nil },
                                    purge: { pendingPurge = .conversation(conversation) })
                            }
                        }
                    }
                    if !assets.isEmpty {
                        Section("素材") {
                            ForEach(assets) { asset in
                                row(title: asset.name,
                                    detail: String(localized: "\(asset.versions?.count ?? 0) 版"),
                                    deletedAt: asset.deletedAt,
                                    restore: { engine.restore(asset) },
                                    purge: { pendingPurge = .asset(asset) })
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .frame(height: 320)
            }
        }
        .frame(width: 380)
        .confirmationDialog("清空回收站？", isPresented: $confirmEmpty) {
            Button("全部彻底删除", role: .destructive) { emptyTrash() }
        } message: {
            Text("回收站里的所有项目、对话和素材都会被永久删除，无法恢复。对话里引用过这些素材的地方，再发送时模型就看不到素材的内容了。")
        }
        .confirmationDialog("彻底删除？", isPresented: Binding(get: { pendingPurge != nil }, set: { if !$0 { pendingPurge = nil } })) {
            Button("彻底删除", role: .destructive) {
                switch pendingPurge {
                case let .project(project): purge(project)
                case let .conversation(conversation): purge(conversation)
                case let .asset(asset): purge(asset)
                case nil: break
                }
                pendingPurge = nil
            }
        } message: {
            if case .asset = pendingPurge {
                Text("删除后无法恢复。对话里引用过这份素材的地方，再发送时模型就看不到它的内容了。")
            } else {
                Text("删除后无法恢复。")
            }
        }
    }

    private func row(title: String, detail: String, deletedAt: Date?, restore: @escaping () -> Void,
                     purge: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1)
                Text([detail, deletedAt.map { String(localized: "删除于 \(Self.relative($0))") }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("还原", action: restore)
                .controlSize(.small)
            Button(role: .destructive, action: purge) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .help("彻底删除")
        }
        .padding(.vertical, 2)
    }

    /// "刚刚" for the first minute rather than a ticking seconds count.
    private static func relative(_ date: Date) -> String {
        Date.now.timeIntervalSince(date) < 60 ? String(localized: "刚刚") : date.formatted(.relative(presentation: .named))

    }

    private func purge(_ project: Project) {
        project.conversations?.forEach(engine.stop)
        context.delete(project)
        try? context.save()
        engine.invalidateTrees()
    }

    private func purge(_ conversation: Conversation) {
        engine.stop(conversation)
        context.delete(conversation)
        try? context.save()
        engine.invalidateTrees()
    }

    private func purge(_ asset: Asset) {
        for version in asset.versions ?? [] { engine.assetSnapshots[version.id] = nil }
        context.delete(asset)
        try? context.save()
        engine.revision += 1
    }

    private func emptyTrash() {
        conversations.forEach(purge)
        projects.forEach(purge)
        assets.forEach(purge)
    }
}
