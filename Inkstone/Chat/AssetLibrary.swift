import Foundation
import InkstoneKit
import SwiftData

/// The asset library: one shared library of documents, each with saved versions, referenced from the
/// author's messages with `@名称` (see docs/asset-design.md). An extension of `ChatEngine`.
extension ChatEngine {
    // MARK: Reading

    /// Assets not in the trash, by title.
    func libraryAssets() -> [Asset] {
        let all = (try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        return all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Assets an `@` can reference: in the library and saved at least once.
    func referenceableAssets() -> [Asset] {
        libraryAssets().filter { $0.currentVersion != nil }
    }

    func asset(id: UUID) -> Asset? {
        try? context.fetch(FetchDescriptor<Asset>(predicate: #Predicate { $0.id == id })).first
    }

    func assetVersion(id: UUID) -> AssetVersion? {
        try? context.fetch(FetchDescriptor<AssetVersion>(predicate: #Predicate { $0.id == id })).first
    }

    /// The pinned text of one version. Versions never change once saved, so lookups are cached.
    func assetSnapshot(_ versionID: UUID) -> AssetSnapshot? {
        if let cached = assetSnapshots[versionID] { return cached }
        guard let version = assetVersion(id: versionID) else { return nil }
        let snapshot = AssetSnapshot(title: version.title, version: version.number, text: version.text)
        assetSnapshots[versionID] = snapshot
        return snapshot
    }

    /// Message text as shown in the interface: references read `@名称`.
    func displayText(_ text: String) -> String {
        AssetMarkers.replacing(text) { "@" + (assetSnapshot($0)?.title ?? String(localized: "（已删除的素材）")) }
    }

    func displayText(_ node: MessageNode) -> String { displayText(node.text) }

    /// Like `displayText`, with each reference wrapped in `InlineMarkup.referenceOpen` /
    /// `referenceClose`, so the transcript can draw it as a chip.
    func displayTextMarkingReferences(_ text: String) -> String {
        AssetMarkers.replacing(text) { id in
            let title = assetSnapshot(id)?.title ?? String(localized: "（已删除的素材）")
            return String(InlineMarkup.referenceOpen) + "@" + title + String(InlineMarkup.referenceClose)
        }
    }

    /// Turns `@名称` into references to the current versions. `keeping`: versions a message referenced
    /// before it was edited. The editor showed each of them under the version's own title, so that title
    /// still means that version, even if the asset was renamed or moved to the trash since; an `@名称`
    /// with the asset's current name keeps that version too.
    func resolveReferences(_ text: String, keeping previous: [UUID] = []) -> String {
        var candidates: [AssetMarkers.Candidate] = []
        var names: Set<String> = []
        var kept: [UUID: AssetVersion] = [:]
        for id in previous {
            guard let version = assetVersion(id: id) else { continue }
            if let assetID = version.asset?.id, kept[assetID] == nil { kept[assetID] = version }
            if names.insert(version.title).inserted {
                candidates.append(AssetMarkers.Candidate(name: version.title, versionID: version.id))
            }
        }
        for asset in libraryAssets() {
            guard let version = kept[asset.id] ?? asset.currentVersion, names.insert(asset.name).inserted else { continue }
            candidates.append(AssetMarkers.Candidate(name: asset.name, versionID: version.id))
        }
        return AssetMarkers.resolve(text, candidates: candidates)
    }

    /// Assets an `@` being typed could mean: titles containing the typed text, those starting with it first.
    func assetCompletions(for typed: String) -> [Asset] {
        let assets = referenceableAssets()
        guard !typed.isEmpty else { return assets }
        let matching = assets.filter { $0.name.localizedCaseInsensitiveContains(typed) }
        return matching.filter { $0.name.hasPrefix(typed) } + matching.filter { !$0.name.hasPrefix(typed) }
    }

    /// Every message that references one of the asset's versions, newest first.
    func references(to asset: Asset) -> [(node: MessageNode, version: AssetVersion)] {
        let versions = Dictionary(uniqueKeysWithValues: (asset.versions ?? []).map { ($0.id, $0) })
        guard !versions.isEmpty else { return [] }
        let marker = AssetMarkers.open
        let nodes = (try? context.fetch(FetchDescriptor<MessageNode>(predicate: #Predicate { $0.text.contains(marker) }))) ?? []
        return nodes
            .filter { $0.conversation?.deletedAt == nil && $0.conversation?.project?.deletedAt == nil }
            .flatMap { node in
                Set(AssetMarkers.references(in: node.text)).compactMap { versions[$0].map { (node: node, version: $0) } }
            }
            .sorted { $0.node.createdAt > $1.node.createdAt }
    }

    /// The asset versions a project's conversations reference, by first reference.
    func referencedVersions(in project: Project) -> [AssetVersion] {
        var seen: Set<UUID> = []
        let nodes = (project.conversations ?? []).filter { $0.deletedAt == nil }.flatMap { $0.nodes ?? [] }
            .sorted { $0.createdAt < $1.createdAt }
        var result: [AssetVersion] = []
        for node in nodes {
            for id in AssetMarkers.references(in: node.text) where !seen.contains(id) {
                seen.insert(id)
                if let version = assetVersion(id: id) { result.append(version) }
            }
        }
        return result
    }

    // MARK: Writing

    /// A title no other asset in the library uses (adds " 2", " 3"… when needed).
    func availableAssetTitle(_ base: String, except asset: Asset? = nil) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let start = trimmed.isEmpty ? String(localized: "新素材") : trimmed
        var title = start
        var number = 2
        while assetTitleTaken(title, except: asset) {
            title = "\(start) \(number)"
            number += 1
        }
        return title
    }

    func assetTitleTaken(_ title: String, except asset: Asset? = nil) -> Bool {
        libraryAssets().contains { $0.name == title && $0.id != asset?.id }
    }

    /// A new asset with its first version.
    @discardableResult
    func createAsset(title: String, text: String) -> Asset {
        let asset = Asset(name: availableAssetTitle(title))
        context.insert(asset)
        context.insert(AssetVersion(number: 1, title: asset.name, text: text, asset: asset))
        revision += 1
        try? context.save()
        return asset
    }

    /// A new asset with no version yet: it gets version 1 when its editor first saves, and is
    /// discarded if the editor is cancelled before that.
    func createDraftAsset() -> Asset {
        let asset = Asset(name: availableAssetTitle(String(localized: "新素材")))
        context.insert(asset)
        revision += 1
        return asset
    }

    /// Drops an asset that was never saved (see `createDraftAsset`): its editor was cancelled, or the
    /// author went somewhere else.
    func discardIfNeverSaved(_ asset: Asset) {
        guard !asset.isDeleted, (asset.versions ?? []).isEmpty, asset.body.isEmpty else { return }
        context.delete(asset)
        revision += 1
        try? context.save()
    }

    /// Saves an edit as a new version. Returns false when nothing changed or the title is taken.
    @discardableResult
    func saveAssetVersion(_ asset: Asset, title: String, text: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // Conversation snapshots are read-only: a new @ of the conversation updates them.
        guard asset.sourceConversationID == nil else { return false }
        guard !title.isEmpty, !assetTitleTaken(title, except: asset) else { return false }
        let current = asset.currentVersion
        guard current?.title != title || current?.text != text else { return false }
        context.insert(AssetVersion(number: (current?.number ?? 0) + 1, title: title, text: text, asset: asset))
        asset.name = title
        asset.updatedAt = .now
        revision += 1
        try? context.save()
        return true
    }

    /// Imports text files (`.md`, `.txt`…) as new assets, titled after the file name.
    func importAssets(from urls: [URL]) -> [Asset] {
        urls.compactMap { url in
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return createAsset(title: url.deletingPathExtension().lastPathComponent, text: text)
        }
    }

    /// Soft delete. References keep working: the versions stay until the trash is emptied.
    func moveToTrash(_ asset: Asset) {
        asset.deletedAt = .now
        revision += 1
        try? context.save()
    }

    /// Back from the trash. If another asset took its title meanwhile, it gets a new one.
    func restore(_ asset: Asset) {
        asset.deletedAt = nil
        retitle(asset, to: availableAssetTitle(asset.name, except: asset))
        revision += 1
        try? context.save()
    }

    /// Gives an asset a title the app had to change (restoring from the trash or importing next to an
    /// asset with the same title). A reference shows its version's title, so the change is saved as a
    /// new version with the same text: references made from now on read the new title, older ones keep
    /// the one they were made with.
    /// `newest`: the asset's newest version, when it was only just inserted (else `currentVersion`).
    func retitle(_ asset: Asset, to title: String, newest: AssetVersion? = nil) {
        asset.name = title
        guard let current = newest ?? asset.currentVersion, current.title != title else { return }
        let version = AssetVersion(number: current.number + 1, title: title, text: current.text, asset: asset)
        version.sourceNodeID = current.sourceNodeID
        context.insert(version)
        asset.updatedAt = .now
    }

    /// Assets from before V8 kept their text in `body`: give each a first version. One with no text
    /// either is a new asset that was never saved (the app quit while its editor was open), so it goes.
    func migrateLegacyAssets() {
        let assets = (try? context.fetch(FetchDescriptor<Asset>())) ?? []
        var changed = false
        for asset in assets where (asset.versions ?? []).isEmpty {
            changed = true
            guard !asset.body.isEmpty else {
                context.delete(asset)
                continue
            }
            context.insert(AssetVersion(number: 1, title: asset.name, text: asset.body, asset: asset))
            asset.body = ""
        }
        if changed { try? context.save() }
    }
}
