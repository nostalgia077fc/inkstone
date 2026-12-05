import SwiftData
import SwiftUI

/// 概览 on the manuscript page: 目录 / 历史 · N / 汇总, laid out like the conversation's panes.
struct ManuscriptPanel: View {
    let project: Project
    var addMilestone: () -> Void

    var body: some View {
        VSplitView {
            OutlinePane(project: project)
                .frame(minHeight: 120, idealHeight: 240)
            HistoryPane(project: project, addMilestone: addMilestone)
                .frame(minHeight: 100, idealHeight: 260)
            ManuscriptInfoPanel(project: project)
                .frame(minHeight: 100, idealHeight: 280)
        }
    }
}

/// The author's structure markers, in order. Clicking one scrolls the manuscript to it.
private struct OutlinePane: View {
    let project: Project
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let outline = engine.outline(of: project)
        VStack(spacing: 0) {
            InspectorHeader("目录")
            List {
                if outline.isEmpty {
                    Text("点主稿里某一块下面的星星，它就会成为一个分界标题，出现在这里。")
                        .uiFont(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(outline) { block in
                    Text(title(of: block))
                        .uiFont(.body)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { reveal(block) }
                }
            }
            .listStyle(.inset)
        }
    }

    private func title(of block: ManuscriptBlock) -> String {
        let text = engine.text(of: block)
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return line.isEmpty ? String(localized: "（空）") : String(line.prefix(40))
    }

    private func reveal(_ block: ManuscriptBlock) {
        engine.manuscriptEditing = nil
        engine.manuscriptScrollTarget = block.id
    }
}

/// The operation log, newest first. Append-only; milestones carry the author's note.
private struct HistoryPane: View {
    let project: Project
    var addMilestone: () -> Void
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let events = engine.events(of: project)
        let visible = Set(engine.blocks(of: project).map(\.id))
        VStack(spacing: 0) {
            InspectorHeader("历史 · \(events.count)") {
                Button("存里程碑", action: addMilestone)
                    .buttonStyle(.borderless)
                    .uiFont(.caption)
                    .padding(.trailing, 6)
                    .help("在历史里存一个里程碑，可以写备注（⌘S）")
            }
            List {
                if events.isEmpty {
                    Text("定稿、撰写、编辑、移除和结构标识的改动都会记在这里。")
                        .uiFont(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(events) { event in
                    EventRow(event: event)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            guard let id = event.blockID, visible.contains(id) else { return }
                            engine.manuscriptEditing = nil
                            engine.manuscriptScrollTarget = id
                        }
                }
            }
            .listStyle(.inset)
        }
    }
}

private struct EventRow: View {
    let event: ManuscriptEvent

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(event.kind == .milestone ? Color.orange : .secondary)
                .frame(width: 16)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .uiFont(.body, weight: event.kind == .milestone ? .semibold : .regular)
                    .lineLimit(2)
                Text(event.date.formatted(date: .abbreviated, time: .shortened))
                    .uiFont(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var symbol: String {
        switch event.kind {
        case .collect: "text.badge.plus"
        case .write: "square.and.pencil"
        case .edit: "pencil"
        case .delete: "trash"
        case .mark: "star"
        case .unmark: "star.slash"
        case .milestone: "flag.fill"
        }
    }

    private var title: String {
        let preview = event.preview.isEmpty ? "" : String(localized: "：\(event.preview)")
        switch event.kind {
        case .collect: return String(localized: "定稿") + preview
        case .write: return String(localized: "撰写") + preview
        // Its own key: the bare 编辑 is the asset page's Edit button, which English words differently.
        case .edit: return String(localized: "主稿历史·编辑", defaultValue: "编辑") + preview
        case .delete: return String(localized: "删除") + preview
        case .mark: return String(localized: "设为标题") + preview
        case .unmark: return String(localized: "取消标题") + preview
        case .milestone: return event.note.isEmpty ? String(localized: "里程碑") : String(localized: "里程碑：\(event.note)")
        }

    }
}
