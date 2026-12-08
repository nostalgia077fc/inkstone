import Foundation
import InkstoneKit
import SwiftData

/// Exporting a project's manuscript as one document, and a whole project as a folder
/// (see docs/export-design.md). An extension of `ChatEngine`.
extension ChatEngine {
    // MARK: Manuscript

    /// The manuscript as a document: each block's shown version, removed blocks left out.
    func manuscriptDocument(of project: Project, format: ManuscriptText.Format,
                            includeSummary: Bool, includeSources: Bool) -> String {
        let blocks = blocks(of: project).map { block in
            ManuscriptText.Block(text: displayText(text(of: block)), isHeading: block.isStructure,
                                 source: includeSources ? sourceLine(of: block) : nil)
        }
        let summary = includeSummary ? project.manuscriptSummary : nil
        return ManuscriptText.render(title: project.name, summary: summary, blocks: blocks, format: format)
    }

    /// 「来源：「第一章」 · deepseek-chat · 2026年12月5日 14:30」, or 「作者撰写」.
    private func sourceLine(of block: ManuscriptBlock) -> String {
        guard block.sourceNodeID != nil else { return String(localized: "作者撰写") }
        var parts = ["「\(block.sourceConversationTitle)」"]
        if !block.sourceModel.isEmpty { parts.append(MessageNode.displaySource(block.sourceModel)) }
        if let date = block.sourceDate { parts.append(date.formatted(date: .abbreviated, time: .shortened)) }
        return String(localized: "来源：\(parts.joined(separator: " · "))")
    }

    // MARK: Project

    /// Conversations that go into an export: not in the trash, oldest first.
    func exportedConversations(of project: Project) -> [Conversation] {
        (project.conversations ?? []).filter { $0.deletedAt == nil }.sorted { $0.createdAt < $1.createdAt }
    }

    /// Everything `project.json` holds.
    func projectArchive(of project: Project) -> ProjectArchive {
        let conversations = exportedConversations(of: project)
        let blocks = blocks(of: project)
        var texts = conversations.flatMap { ($0.nodes ?? []).map(\.text) }
        texts += blocks.flatMap { ($0.versions ?? []).map(\.text) }
        let providerIDs = Set(conversations.compactMap(\.providerID))
        let providers = ((try? context.fetch(FetchDescriptor<ProviderConfig>())) ?? [])
            .filter { providerIDs.contains($0.id) }
            .sorted { $0.sortIndex < $1.sortIndex }
        let info = Bundle.main.infoDictionary
        return ProjectArchive(
            schemaVersion: SchemaLatest.versionIdentifier.description,
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "",
            exportedAt: .now,
            project: .init(project),
            conversations: conversations.map(ProjectArchive.ConversationRecord.init),
            manuscriptBlocks: blocks.map(ProjectArchive.BlockRecord.init),
            manuscriptEvents: (project.manuscriptEvents ?? []).sorted { $0.date < $1.date }.map(ProjectArchive.EventRecord.init),
            assets: referencedAssets(in: texts).map(ProjectArchive.AssetRecord.init),
            providers: providers.map(ProjectArchive.ProviderRecord.init),
            writingPrompt: .init(
                baseEnabled: defaults.object(forKey: PromptSettings.enabledKey) as? Bool ?? true,
                baseText: defaults.string(forKey: PromptSettings.textKey) ?? "",
                familyNotes: PromptSettings.familyNotes(defaults)
            )
        )
    }

    /// Every asset the texts reference, and every asset those assets' versions reference in turn
    /// (a conversation snapshot references the assets its conversation did). Trashed ones too:
    /// leaving them out would break the references. In order of first reference.
    func referencedAssets(in texts: [String]) -> [Asset] {
        var assets: [Asset] = []
        var seen: Set<UUID> = []
        var pending = texts.flatMap(AssetMarkers.references(in:))
        while !pending.isEmpty {
            let id = pending.removeFirst()
            guard let asset = assetVersion(id: id)?.asset, !seen.contains(asset.id) else { continue }
            seen.insert(asset.id)
            assets.append(asset)
            pending += asset.sortedVersions.flatMap { AssetMarkers.references(in: $0.text) }
        }
        return assets
    }

    /// Writes the project into a new folder inside `parent` (named after the project, with " 2"…
    /// if taken). Returns the folder. `includeThinking` only changes the branch Markdown:
    /// project.json always has the thinking.
    func exportProject(_ project: Project, into parent: URL, includeThinking: Bool = false) throws -> URL {
        let files = FileManager.default
        let folder = ExportFiles.unique(ExportFiles.name(project.name, fallback: String(localized: "项目")), in: parent)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            let archive = projectArchive(of: project)
            try ProjectArchive.encoder().encode(archive).write(to: folder.appending(path: "project.json"))

            let manuscript = manuscriptDocument(of: project, format: .markdown, includeSummary: true, includeSources: true)
            try ExportFiles.write(manuscript, to: folder.appending(path: String(localized: "主稿") + ".md"))

            let conversationsFolder = folder.appending(path: String(localized: "对话"))
            try files.createDirectory(at: conversationsFolder, withIntermediateDirectories: false)
            for conversation in exportedConversations(of: project) {
                let name = ExportFiles.name(conversation.displayTitle, fallback: String(localized: "新对话"))
                let directory = ExportFiles.unique(name, in: conversationsFolder)
                try files.createDirectory(at: directory, withIntermediateDirectories: false)
                for (index, text) in branchDocuments(of: conversation, includeThinking: includeThinking).enumerated() {
                    try ExportFiles.write(text, to: directory.appending(path: String(localized: "分支 \(index + 1)") + ".md"))
                }
            }

            let assetsFolder = folder.appending(path: String(localized: "素材"))
            try files.createDirectory(at: assetsFolder, withIntermediateDirectories: false)
            for record in archive.assets {
                guard let version = record.versions.last else { continue }
                let file = ExportFiles.unique(ExportFiles.name(record.name, fallback: String(localized: "素材")),
                                              in: assetsFolder, extension: "md")
                try ExportFiles.write("# \(version.title)\n\n\(displayText(version.text))\n", to: file)
            }
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
        return folder
    }

    /// One Markdown document per branch (root to each end), numbered by when the end was written.
    /// With `includeThinking`, a reply's thinking comes before it as a quote.
    func branchDocuments(of conversation: Conversation, includeThinking: Bool = false) -> [String] {
        let tree = tree(of: conversation)
        let lookup = nodes(of: conversation)
        let head = headID(of: conversation, in: tree)
        let leaves = tree.leaves.compactMap { lookup[$0] }.sorted { $0.createdAt < $1.createdAt }
        return leaves.enumerated().map { index, leaf in
            var lines = ["# \(conversation.displayTitle) · " + String(localized: "分支 \(index + 1)")]
            if leaf.id == head { lines.append(String(localized: "（当前分支）")) }
            for node in path(to: leaf.id, in: conversation) {
                let date = node.createdAt.formatted(date: .abbreviated, time: .shortened)
                let who: String
                if node.role == .user {
                    who = String(localized: "作者")
                } else if node.isManualEdit {
                    who = MessageNode.displaySource(MessageNode.manualEdit)
                } else {
                    who = node.model ?? node.providerName ?? "AI"
                }
                lines.append("---")
                lines.append("### \(who) · \(date)")
                let thinking = node.thinking.trimmingCharacters(in: .whitespacesAndNewlines)
                if includeThinking, !thinking.isEmpty {
                    let quoted = displayText(thinking).components(separatedBy: "\n")
                        .map { $0.isEmpty ? ">" : "> \($0)" }.joined(separator: "\n")
                    lines.append("> **" + String(localized: "思考过程") + "**\n>\n" + quoted)
                }
                var text = displayText(node).trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty, let error = node.errorMessage { text = String(localized: "（出错：\(error)）") }
                lines.append(text)
            }
            return lines.joined(separator: "\n\n") + "\n"
        }
    }
}

/// File and folder names for exports.
enum ExportFiles {
    /// A title as a file name: no slashes or colons, no leading dot, not too long.
    static func name(_ title: String, fallback: String) -> String {
        var name = title.replacingOccurrences(of: "/", with: "／").replacingOccurrences(of: ":", with: "：")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.count > 80 { name = String(name.prefix(80)) }
        return name.isEmpty ? fallback : name
    }

    /// `name` inside `folder`, or "name 2", "name 3"… if that is taken.
    static func unique(_ name: String, in folder: URL, extension ext: String? = nil) -> URL {
        func url(_ base: String) -> URL { folder.appending(path: ext.map { "\(base).\($0)" } ?? base) }
        var candidate = url(name)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = url("\(name) \(number)")
            number += 1
        }
        return candidate
    }

    static func write(_ text: String, to url: URL) throws {
        try Data(text.utf8).write(to: url, options: .withoutOverwriting)
    }
}
