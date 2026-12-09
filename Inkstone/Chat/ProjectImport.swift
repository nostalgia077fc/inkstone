import Foundation
import InkstoneKit
import SwiftData

/// What an import did, for the summary shown afterwards.
struct ProjectImportResult {
    var project: Project
    var conversations: Int
    /// Assets this Mac already had, version for version: nothing stored.
    var reused: [String] = []
    /// Assets this Mac had fewer versions of: the missing versions were appended.
    var extended: [String] = []
    /// Assets new to this Mac, stored as they were.
    var added: [String] = []
    /// Stored as new assets under another title: the title was taken, or the two copies had diverged.
    var renamed: [(from: String, to: String)] = []
    /// Providers added (without a key: the author has to enter it).
    var providersAdded: [String] = []
    /// Writing prompt settings taken over because this Mac still had the default.
    var promptSettings: [String] = []

    var assetCount: Int { reused.count + extended.count + added.count + renamed.count }
}

enum ProjectImportError: LocalizedError {
    case noArchive
    case notAnExport
    case newerFormat(Int)
    case unreadable(String)
    case referenceChanged(String)

    var errorDescription: String? {
        switch self {
        case .noArchive:
            String(localized: "这个文件夹里没有 project.json。请选择 Inkstone 导出的项目文件夹。")
        case .notAnExport:
            String(localized: "这不是 Inkstone 导出的项目。")
        case let .newerFormat(version):
            String(localized: "这个项目是用更新版本的 Inkstone 导出的（格式版本 \(version)）。请先升级 Inkstone 再导入。")
        case let .unreadable(reason):
            String(localized: "project.json 读不出来：\(reason)")
        case let .referenceChanged(title):
            String(localized: "导入后素材「\(title)」的内容和导出时不一致，已放弃导入。")
        }
    }
}

/// Importing a project folder made by `exportProject` (see docs/export-design.md): the project comes in
/// as a copy with new UUIDs; assets are reused by UUID; providers and prompt settings only fill gaps.
/// All or nothing.
extension ChatEngine {
    /// Reads `project.json` from an exported folder (or the file itself).
    static func readArchive(at url: URL) throws -> ProjectArchive {
        var isFolder: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        let file = isFolder.boolValue ? url.appending(path: "project.json") : url
        guard let data = try? Data(contentsOf: file) else { throw ProjectImportError.noArchive }
        let header: ProjectArchive.Header
        do {
            header = try JSONDecoder().decode(ProjectArchive.Header.self, from: data)
        } catch {
            throw ProjectImportError.notAnExport
        }
        guard header.format == ProjectArchive.formatName, let version = header.version else {
            throw ProjectImportError.notAnExport
        }
        guard version <= ProjectArchive.currentVersion else { throw ProjectImportError.newerFormat(version) }
        do {
            return try ProjectArchive.decoder().decode(ProjectArchive.self, from: data)
        } catch {
            throw ProjectImportError.unreadable(String(describing: error))
        }
    }

    func importProject(from url: URL) throws -> ProjectImportResult {
        try importProject(Self.readArchive(at: url))
    }

    func importProject(_ archive: ProjectArchive) throws -> ProjectImportResult {
        // Anything unsaved belongs to the author, not to this import: save it so a rollback can't take it.
        try context.save()
        do {
            var result = try insert(archive)
            try context.save()
            applyPromptSettings(archive.writingPrompt, into: &result.promptSettings)
            invalidateTrees()
            assetSnapshots.removeAll()
            return result
        } catch {
            context.rollback()
            invalidateTrees()
            throw error
        }
    }

    // MARK: - Steps

    /// Inserts everything except the prompt settings (applied only once the import is saved).
    private func insert(_ archive: ProjectArchive) throws -> ProjectImportResult {
        // New UUIDs for everything that belongs to the project. An ID nothing in the archive defines
        // (a block removed before the export, a source in another project) still gets a fresh one,
        // the same one everywhere it appears.
        var ids: [UUID: UUID] = [:]
        func fresh(_ id: UUID) -> UUID {
            if let mapped = ids[id] { return mapped }
            let new = UUID()
            ids[id] = new
            return new
        }
        func fresh(_ id: UUID?) -> UUID? { id.map { fresh($0) } }

        let versionMap = planAssets(archive.assets)
        func remapText(_ text: String) -> String {
            guard text.contains(AssetMarkers.open) else { return text }
            return AssetMarkers.replacing(text) { AssetMarkers.marker(versionMap.target[$0] ?? $0) }
        }

        // Project.
        let record = archive.project
        let project = Project(name: record.name)
        context.insert(project)
        project.createdAt = record.createdAt
        project.updatedAt = record.updatedAt
        let existing = (try? context.fetch(FetchDescriptor<Project>())) ?? []
        project.sortIndex = (existing.filter { $0 !== project }.map(\.sortIndex).max() ?? 0) + 1
        project.stylePrompt = record.stylePrompt
        project.manuscriptSummary = record.manuscriptSummary
        project.manuscriptSummaryDate = record.manuscriptSummaryDate
        project.manuscriptChangedAt = record.manuscriptChangedAt
        project.manuscriptAuxCost = record.manuscriptAuxCost

        // Conversations and their messages.
        for c in archive.conversations {
            let conversation = Conversation(project: project, providerID: c.providerID, model: c.model)
            context.insert(conversation)
            conversation.id = fresh(c.id)
            conversation.title = c.title
            conversation.createdAt = c.createdAt
            conversation.updatedAt = c.updatedAt
            conversation.systemPrompt = c.systemPrompt
            conversation.effortRaw = c.effortRaw
            conversation.headID = fresh(c.headID)
            conversation.auxCost = c.auxCost
            conversation.compressionCost = c.compressionCost
            for n in c.nodes {
                let node = MessageNode(role: ChatRole(rawValue: n.roleRaw) ?? .user, text: remapText(n.text),
                                       parentID: fresh(n.parentID), conversation: conversation)
                context.insert(node)
                node.id = fresh(n.id)
                node.roleRaw = n.roleRaw
                node.thinking = n.thinking
                node.createdAt = n.createdAt
                node.selectedChildID = fresh(n.selectedChildID)
                node.providerName = n.providerName
                node.model = n.model
                node.inputTokens = n.inputTokens
                node.outputTokens = n.outputTokens
                node.cacheReadTokens = n.cacheReadTokens
                node.cacheWriteTokens = n.cacheWriteTokens
                node.stopReason = n.stopReason
                node.errorMessage = n.errorMessage
                node.systemPromptUsed = n.systemPromptUsed
                node.effortUsed = n.effortUsed
                node.durationSeconds = n.durationSeconds
                node.firstTokenSeconds = n.firstTokenSeconds
                node.pathSummary = n.pathSummary
                node.contextSummary = n.contextSummary
                node.contextSummaryDate = n.contextSummaryDate
                node.contextCheckpointID = fresh(n.contextCheckpointID)
                node.contextRawCount = n.contextRawCount
                node.label = n.label
                node.summary = n.summary
                node.isStarred = n.isStarred
            }
        }

        // The manuscript.
        for b in archive.manuscriptBlocks {
            let block = ManuscriptBlock(project: project)
            context.insert(block)
            block.id = fresh(b.id)
            block.sortIndex = b.sortIndex
            block.createdAt = b.createdAt
            block.updatedAt = b.updatedAt
            block.isStructure = b.isStructure
            block.sourceNodeID = fresh(b.sourceNodeID)
            block.sourceConversationID = fresh(b.sourceConversationID)
            block.sourceConversationTitle = b.sourceConversationTitle
            block.sourceModel = b.sourceModel
            block.sourceDate = b.sourceDate
            block.selectedVersionID = fresh(b.selectedVersionID)
            for v in b.versions {
                let version = BlockVersion(text: remapText(v.text), block: block)
                context.insert(version)
                version.id = fresh(v.id)
                version.createdAt = v.createdAt
            }
        }
        for e in archive.manuscriptEvents {
            let event = ManuscriptEvent(kind: ManuscriptEventKind(rawValue: e.kindRaw) ?? .write, project: project)
            context.insert(event)
            event.id = fresh(e.id)
            event.date = e.date
            event.kindRaw = e.kindRaw
            event.blockID = fresh(e.blockID)
            event.preview = e.preview
            event.note = e.note
        }

        var result = ProjectImportResult(project: project, conversations: archive.conversations.count)

        // Assets.
        let conversationIDs = Set(archive.conversations.map(\.id))
        let nodeIDs = Set(archive.conversations.flatMap { $0.nodes.map(\.id) })
        for record in archive.assets {
            switch versionMap.plans[record.id] ?? .copy(keepIDs: true) {
            case .reuse(let local, let missing):
                if missing.isEmpty {
                    result.reused.append(local.name)
                    continue
                }
                var newest: AssetVersion?
                for v in missing {
                    newest = insertVersion(v, text: remapText(v.text), id: v.id, sourceNodeID: v.sourceNodeID, into: local)
                }
                retitle(local, to: availableAssetTitle(missing.last!.title, except: local), newest: newest)
                local.updatedAt = max(local.updatedAt, record.updatedAt)
                result.extended.append(local.name)
            case .copy(let keep):
                let asset = Asset(name: availableAssetTitle(record.name))
                context.insert(asset)
                if keep { asset.id = record.id }
                asset.createdAt = record.createdAt
                asset.updatedAt = record.updatedAt
                asset.deletedAt = record.deletedAt
                asset.sourceConversationID = record.sourceConversationID.map {
                    conversationIDs.contains($0) ? fresh($0) : $0
                }
                var newest: AssetVersion?
                for v in record.versions.sorted(by: { $0.number < $1.number }) {
                    let node = v.sourceNodeID.map { nodeIDs.contains($0) ? fresh($0) : $0 }
                    newest = insertVersion(v, text: remapText(v.text), id: versionMap.target[v.id] ?? v.id,
                                           sourceNodeID: node, into: asset)
                }
                // Renamed because the title is taken here: the new title is a new version.
                retitle(asset, to: asset.name, newest: newest)
                if asset.name == record.name {
                    result.added.append(asset.name)
                } else {
                    result.renamed.append((from: record.name, to: asset.name))
                }
            }
        }

        // Providers: fill gaps only, never a key.
        let providers = (try? context.fetch(FetchDescriptor<ProviderConfig>())) ?? []
        var nextIndex = (providers.map(\.sortIndex).max() ?? 0) + 1
        for p in archive.providers where !providers.contains(where: { $0.id == p.id }) {
            let provider = ProviderConfig(kind: ProviderKind(rawValue: p.kindRaw) ?? .anthropic, name: p.name)
            context.insert(provider)
            provider.id = p.id
            provider.kindRaw = p.kindRaw
            provider.baseURL = p.baseURL
            provider.defaultModel = p.defaultModel
            provider.modelsRaw = p.modelsRaw
            provider.createdAt = p.createdAt
            provider.sortIndex = nextIndex
            nextIndex += 1
            result.providersAdded.append(p.name)
        }

        try verify(archive, versionMap: versionMap, remapText: remapText)
        return result
    }

    @discardableResult
    private func insertVersion(_ v: ProjectArchive.AssetVersionRecord, text: String, id: UUID, sourceNodeID: UUID?,
                               into asset: Asset) -> AssetVersion {
        let version = AssetVersion(number: v.number, title: v.title, text: text, asset: asset)
        context.insert(version)
        version.id = id
        version.createdAt = v.createdAt
        version.sourceNodeID = sourceNodeID
        return version
    }

    // MARK: Assets

    private enum AssetPlan {
        /// This Mac has the asset and its versions are the first ones of the import: append the rest.
        case reuse(Asset, missing: [ProjectArchive.AssetVersionRecord])
        /// A new asset. `true`: with its own UUIDs; `false`: with new ones (the UUIDs are taken here).
        case copy(keepIDs: Bool)
    }

    private struct VersionMap {
        var plans: [UUID: AssetPlan] = [:]
        /// Old version UUID → the UUID it has here (only for versions that change).
        var target: [UUID: UUID] = [:]
    }

    private func planAssets(_ records: [ProjectArchive.AssetRecord]) -> VersionMap {
        var plans: [UUID: AssetPlan] = [:]
        for record in records {
            let versions = record.versions.sorted { $0.number < $1.number }
            if let local = asset(id: record.id) {
                let mine = local.sortedVersions
                let prefix = mine.count <= versions.count && zip(mine, versions).allSatisfy { same($0, $1) }
                let missing = Array(versions.dropFirst(mine.count))
                if prefix, missing.allSatisfy({ assetVersion(id: $0.id) == nil }) {
                    plans[record.id] = .reuse(local, missing: missing)
                } else {
                    plans[record.id] = .copy(keepIDs: false)    // diverged
                }
            } else {
                // A version UUID used by some other asset here can't be stored twice.
                let taken = versions.contains { assetVersion(id: $0.id) != nil }
                plans[record.id] = .copy(keepIDs: !taken)
            }
        }

        // A version keeps its UUID only if its text stays byte for byte the same, so a version that
        // references a renumbered one has to be renumbered too (its asset becomes a copy).
        let owner = Dictionary(records.flatMap { r in r.versions.map { ($0.id, r.id) } }, uniquingKeysWith: { a, _ in a })
        func renumbered(_ assetID: UUID) -> Bool {
            if case .copy(keepIDs: false) = plans[assetID] { return true }
            return false
        }
        var changed = true
        while changed {
            changed = false
            for record in records where !renumbered(record.id) {
                let refs = record.versions.flatMap { AssetMarkers.references(in: $0.text) }
                if refs.contains(where: { owner[$0].map(renumbered) ?? false }) {
                    plans[record.id] = .copy(keepIDs: false)
                    changed = true
                }
            }
        }

        var map = VersionMap(plans: plans)
        for record in records where renumbered(record.id) {
            for v in record.versions { map.target[v.id] = UUID() }
        }
        return map
    }

    private func same(_ local: AssetVersion, _ imported: ProjectArchive.AssetVersionRecord) -> Bool {
        local.id == imported.id && local.number == imported.number
            && local.title.utf8.elementsEqual(imported.title.utf8) && local.text.utf8.elementsEqual(imported.text.utf8)
    }

    /// Every asset version the project can reference must read here exactly as it did at export
    /// (with references to renumbered versions renumbered).
    private func verify(_ archive: ProjectArchive, versionMap: VersionMap, remapText: (String) -> String) throws {
        for record in archive.assets {
            for v in record.versions {
                let id = versionMap.target[v.id] ?? v.id
                guard let here = try? context.fetch(FetchDescriptor<AssetVersion>(predicate: #Predicate { $0.id == id })).first,
                      here.number == v.number,
                      here.title.utf8.elementsEqual(v.title.utf8),
                      here.text.utf8.elementsEqual(remapText(v.text).utf8)
                else { throw ProjectImportError.referenceChanged(v.title) }
            }
        }
    }

    // MARK: Writing prompt

    /// Takes over a setting only where this Mac still has the default and the import doesn't.
    private func applyPromptSettings(_ imported: ProjectArchive.WritingPromptRecord, into applied: inout [String]) {
        let enabledHere = defaults.object(forKey: PromptSettings.enabledKey) as? Bool ?? true
        if enabledHere, !imported.baseEnabled {
            defaults.set(false, forKey: PromptSettings.enabledKey)
            applied.append(String(localized: "基础写作规范：关闭"))
        }
        let textHere = defaults.string(forKey: PromptSettings.textKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if textHere.isEmpty, !imported.baseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            defaults.set(imported.baseText, forKey: PromptSettings.textKey)
            applied.append(String(localized: "基础写作规范：自定义内容"))
        }
        if PromptSettings.familyNotes(defaults), !imported.familyNotes {
            defaults.set(false, forKey: PromptSettings.familyNotesKey)
            applied.append(String(localized: "按模型系列调整：关闭"))
        }
    }
}
