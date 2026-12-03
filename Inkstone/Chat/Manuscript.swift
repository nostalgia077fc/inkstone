import Foundation
import InkstoneKit
import SwiftData

/// Where a block of the author's own goes. (Collected replies always go to the end.)
enum BlockPosition: Hashable {
    case start, end
    case after(UUID)
}

/// What the manuscript editor has open.
enum ManuscriptEditing: Hashable {
    /// Editing an existing block (saving adds a version).
    case block(UUID)
    /// Writing a new block of the author's own.
    case new(BlockPosition)
}

/// The manuscript: one per project, made of blocks (see docs/manuscript-design.md).
/// Collected replies only ever go to the end; the author's own blocks can go anywhere.
/// Nothing is overwritten: edits add versions, removals are logged, and the log is append-only.
extension ChatEngine {
    // MARK: Reading

    /// Blocks in the manuscript, in order.
    func blocks(of project: Project) -> [ManuscriptBlock] {
        (project.manuscriptBlocks ?? []).filter { $0.deletedAt == nil }.sorted { $0.sortIndex < $1.sortIndex }
    }

    /// The blocks the author marked as structure, in order: the table of contents.
    func outline(of project: Project) -> [ManuscriptBlock] {
        blocks(of: project).filter(\.isStructure)
    }

    /// Operation log, newest first.
    func events(of project: Project) -> [ManuscriptEvent] {
        (project.manuscriptEvents ?? []).sorted { $0.date > $1.date }
    }

    /// Versions of a block, oldest (the original) first.
    func versions(of block: ManuscriptBlock) -> [BlockVersion] {
        (block.versions ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// The version on show.
    func currentVersion(of block: ManuscriptBlock) -> BlockVersion? {
        let all = versions(of: block)
        return all.first { $0.id == block.selectedVersionID } ?? all.last
    }

    func text(of block: ManuscriptBlock) -> String {
        currentVersion(of: block)?.text ?? ""
    }

    /// The block this reply was collected into, if it is still in the manuscript.
    func collectedBlock(for node: MessageNode) -> ManuscriptBlock? {
        guard let project = node.conversation?.project else { return nil }
        return (project.manuscriptBlocks ?? []).first { $0.sourceNodeID == node.id && $0.deletedAt == nil }
    }

    /// The conversation a collected block came from, while it is still around (not in the trash).
    func sourceConversation(of block: ManuscriptBlock) -> Conversation? {
        guard let id = block.sourceConversationID else { return nil }
        let conversation = try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.id == id })).first
        guard conversation?.deletedAt == nil, conversation?.project?.deletedAt == nil else { return nil }
        return conversation
    }

    /// The reply a collected block came from, if it still exists.
    func sourceNode(of block: ManuscriptBlock) -> MessageNode? {
        guard let id = block.sourceNodeID, let conversation = sourceConversation(of: block) else { return nil }
        return nodes(of: conversation)[id]
    }

    func canCollect(_ node: MessageNode) -> Bool {
        node.role == .assistant && !node.text.isEmpty && !isGenerating(node)
            && node.conversation?.project != nil && collectedBlock(for: node) == nil
    }

    // MARK: Changing

    /// Copies a whole reply to the end of its project's manuscript. The conversation is not touched.
    @discardableResult
    func collect(_ node: MessageNode) -> ManuscriptBlock? {
        guard canCollect(node), let conversation = node.conversation, let project = conversation.project else { return nil }
        let block = ManuscriptBlock(project: project)
        block.sortIndex = (blocks(of: project).last?.sortIndex ?? 0) + 1
        block.sourceNodeID = node.id
        block.sourceConversationID = conversation.id
        block.sourceConversationTitle = conversation.title
        block.sourceModel = node.isManualEdit ? MessageNode.manualEdit : (node.model ?? "")
        block.sourceDate = node.createdAt
        context.insert(block)
        context.insert(BlockVersion(text: node.text, block: block))
        log(.collect, block: block, text: node.text, in: project)
        manuscriptChanged(project)
        return block
    }

    /// A block of the author's own, anywhere in the manuscript.
    @discardableResult
    func write(_ text: String, in project: Project, at position: BlockPosition = .end) -> ManuscriptBlock? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let order = blocks(of: project)
        let block = ManuscriptBlock(project: project)
        switch position {
        case .start:
            block.sortIndex = (order.first?.sortIndex ?? 1) - 1
        case let .after(id):
            if let index = order.firstIndex(where: { $0.id == id }) {
                let after = order[index].sortIndex
                let next = order.indices.contains(index + 1) ? order[index + 1].sortIndex : after + 2
                block.sortIndex = (after + next) / 2
            } else {
                block.sortIndex = (order.last?.sortIndex ?? 0) + 1
            }
        case .end:
            block.sortIndex = (order.last?.sortIndex ?? 0) + 1
        }
        context.insert(block)
        context.insert(BlockVersion(text: trimmed, block: block))
        log(.write, block: block, text: trimmed, in: project)
        manuscriptChanged(project)
        manuscriptScrollTarget = block.id
        return block
    }

    /// Saves an edit as a new version, which then shows. The original and the source stay as they were.
    func edit(_ block: ManuscriptBlock, newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let project = block.project, !trimmed.isEmpty, trimmed != text(of: block) else { return }
        let version = BlockVersion(text: trimmed, block: block)
        context.insert(version)
        block.selectedVersionID = version.id
        block.updatedAt = .now
        log(.edit, block: block, text: trimmed, in: project)
        manuscriptChanged(project)
        manuscriptScrollTarget = block.id
    }

    /// ‹ › between a block's versions.
    func switchVersion(of block: ManuscriptBlock, by offset: Int) {
        let all = versions(of: block)
        guard all.count > 1, let current = currentVersion(of: block),
              let index = all.firstIndex(where: { $0.id == current.id }) else { return }
        block.selectedVersionID = all[(index + offset + all.count) % all.count].id
        if let project = block.project { manuscriptChanged(project) }
    }

    /// The manuscript's star: marks the block as a heading boundary for the table of contents.
    func toggleStructure(_ block: ManuscriptBlock) {
        guard let project = block.project else { return }
        block.isStructure.toggle()
        log(block.isStructure ? .mark : .unmark, block: block, text: text(of: block), in: project)
        manuscriptChanged(project)
    }

    /// Takes the block out of the manuscript. For a collected block this withdraws the reference to the
    /// reply, which can then be collected again. Kept in the store (and in the log), not shown.
    func remove(_ block: ManuscriptBlock) {
        guard let project = block.project, block.deletedAt == nil else { return }
        block.deletedAt = .now
        if manuscriptEditing == .block(block.id) { manuscriptEditing = nil }
        log(.delete, block: block, text: text(of: block), in: project)
        manuscriptChanged(project)
    }

    /// ⌘S: a milestone in the log, with an optional note.
    func addMilestone(to project: Project, note: String) {
        let event = ManuscriptEvent(kind: .milestone, project: project)
        event.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(event)
        try? context.save()
    }

    private func log(_ kind: ManuscriptEventKind, block: ManuscriptBlock, text: String, in project: Project) {
        let event = ManuscriptEvent(kind: kind, project: project)
        event.blockID = block.id
        event.preview = String(text.replacingOccurrences(of: "\n", with: " ").prefix(40))
        context.insert(event)
    }

    private func manuscriptChanged(_ project: Project) {
        project.updatedAt = .now
        project.manuscriptChangedAt = .now
        try? context.save()
        scheduleManuscriptSummary(project)
    }

    // MARK: Summary

    /// Writes the summary shown above the manuscript, from the whole text.
    func summarizeManuscript(_ project: Project, with chosen: AuxModel? = nil) {
        guard let aux = chosen ?? auxModel(), !summarizingManuscripts.contains(project.id) else { return }
        let parts = blocks(of: project).map { Prompts.ManuscriptPart(text: text(of: $0), isHeading: $0.isStructure) }
        guard !parts.isEmpty else {
            project.manuscriptSummary = nil
            project.manuscriptSummaryDate = nil
            return
        }
        summarizingManuscripts.insert(project.id)
        track { [weak self] in
            guard let self else { return }
            defer { self.summarizingManuscripts.remove(project.id) }
            if let raw = try? await self.runAux(Prompts.manuscriptSummary(parts), with: aux, charge: { project.manuscriptAuxCost += $0 }) {
                let summary = Prompts.cleanParagraph(raw)
                if !summary.isEmpty {
                    project.manuscriptSummary = summary
                    project.manuscriptSummaryDate = .now
                }
            }
            try? self.context.save()
        }
    }

    /// Automatic summaries (when an auxiliary model is set and 自动摘要 is on) wait for a quiet moment,
    /// so a burst of collecting and editing costs one request.
    private func scheduleManuscriptSummary(_ project: Project) {
        guard auxModel() != nil, AuxSettings(defaults: defaults).autoSummaries else { return }
        manuscriptSummaryJobs[project.id]?.cancel()
        let delay = manuscriptSummaryDelay
        manuscriptSummaryJobs[project.id] = track { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard let self, !Task.isCancelled else { return }
            self.manuscriptSummaryJobs[project.id] = nil
            self.summarizeManuscript(project)
        }
    }

    /// True when the manuscript changed after its summary was written.
    func manuscriptSummaryIsStale(_ project: Project) -> Bool {
        guard let date = project.manuscriptSummaryDate else { return !blocks(of: project).isEmpty }
        return (project.manuscriptChangedAt ?? .distantPast) > date
    }
}
