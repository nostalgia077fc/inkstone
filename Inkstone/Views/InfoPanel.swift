import InkstoneKit
import SwiftData
import SwiftUI

/// Inspector pane 汇总 for a conversation: spend, model use, context and stats of this conversation.
/// The project's figures are on the manuscript page (ManuscriptInfoPanel).
struct InfoPanel: View {
    let conversation: Conversation
    @Environment(ChatEngine.self) private var engine
    @State private var book = PriceBook.shared

    var body: some View {
        VStack(spacing: 0) {
            InspectorHeader("汇总")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ConversationInfo(conversation: conversation, spend: spend(of: [conversation]))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Same surface as the branch list above.
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    private func spend(of conversations: [Conversation]) -> Spend {
        _ = book.table?.fetchedAt          // refresh when prices arrive
        _ = book.overrides.count
        _ = engine.revision
        return Spend(conversations: conversations, price: engine.priceLookup)
    }
}

// MARK: - Conversation

private struct ConversationInfo: View {
    let conversation: Conversation
    let spend: Spend
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let snapshot = engine.snapshot(of: conversation)
        let path = engine.visiblePath(of: conversation)
        let nodes = conversation.nodes ?? []

        SpendSection(spend: spend)
        ContextSection(conversation: conversation)
        AssetsSection(conversation: conversation, path: path)
        if let summary = path.last(where: { $0.pathSummary?.isEmpty == false })?.pathSummary {
            InfoSection("进度概要") {
                Text(summary)
                    .uiFont(.callout)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        InfoSection("统计") {
            Facts(rows: [
                (String(localized: "消息"), String(localized: "\(nodes.count) 条 · 当前路径 \(path.count) 条")),
                (String(localized: "分支"), String(localized: "\(snapshot.index.leaves.count) 个分支")),
                (String(localized: "字数"), String(localized: "当前路径 \(path.reduce(0) { $0 + engine.displayText($1).count }.formatted()) 字 · 全部 \(nodes.reduce(0) { $0 + engine.displayText($1).count }.formatted()) 字")),
                (String(localized: "创建"), conversation.createdAt.formatted(date: .abbreviated, time: .shortened)),
                (String(localized: "修改"), conversation.updatedAt.formatted(date: .abbreviated, time: .shortened)),
            ])
        }
    }
}

// MARK: - Project

private struct ProjectInfo: View {
    let project: Project
    let spend: Spend
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let conversations = project.sortedConversations
        let nodes = conversations.flatMap { $0.nodes ?? [] }
        SpendSection(spend: spend)
        let ranked = conversations
            .map { ($0, spend.byConversation[$0.id] ?? 0) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
            .prefix(5)
        if !ranked.isEmpty {
            InfoSection("花费最多的对话") {
                Facts(rows: ranked.map { ($0.0.displayTitle, PriceFormat.dollars($0.1)) })
            }
        }
        InfoSection("统计") {
            Facts(rows: [
                (String(localized: "对话"), String(localized: "\(conversations.count) 个对话")),
                (String(localized: "消息"), String(localized: "\(nodes.count) 条消息")),
                (String(localized: "字数"), String(localized: "\(nodes.reduce(0) { $0 + $1.text.count }.formatted()) 字")),
                (String(localized: "创建"), project.createdAt.formatted(date: .abbreviated, time: .shortened)),
                (String(localized: "修改"), project.updatedAt.formatted(date: .abbreviated, time: .shortened)),
            ])
        }
    }
}

// MARK: - Spend

private struct SpendSection: View {
    let spend: Spend

    private static let palette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .brown, .gray]

    var body: some View {
        InfoSection("花费（估算）") {
            HStack(alignment: .firstTextBaseline) {
                Text(PriceFormat.dollars(spend.total))
                    .uiFont(.headline)
                    .monospacedDigit()
                Spacer()
                Text(breakdown).uiFont(.caption).foregroundStyle(.secondary)
            }
            if !spend.models.isEmpty {
                UsageBar(segments: spend.models.enumerated().map { index, model in
                    (Self.palette[index % Self.palette.count], spend.share(of: model))
                })
                ForEach(Array(spend.models.enumerated()), id: \.element.id) { index, model in
                    LegendRow(color: Self.palette[index % Self.palette.count],
                              title: model.model,
                              detail: String(localized: "\(model.replies) 条回复 · \(TokenFormat.short(model.tokens)) tokens"),
                              value: model.cost.map(PriceFormat.dollars) ?? String(localized: "无价格"),
                              share: spend.share(of: model))
                }
            }
            if spend.unpricedReplies > 0 {
                Text("\(spend.unpricedReplies) 条回复的模型不在价格表里，没有计入。可以在设置 ▸ 价格里手动填写。")
                    .uiFont(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var breakdown: String {
        var parts = [String(localized: "回复 \(PriceFormat.dollars(spend.replyCost))")]
        if spend.auxCost > 0 { parts.append(String(localized: "辅助 \(PriceFormat.dollars(spend.auxCost))")) }
        if spend.compressionCost > 0 { parts.append(String(localized: "压缩 \(PriceFormat.dollars(spend.compressionCost))")) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Context

private struct ContextSection: View {
    let conversation: Conversation
    @Environment(ChatEngine.self) private var engine
    @AppStorage(CompressionSettings.autoKey) private var auto = true
    @AppStorage(CompressionSettings.budgetKey) private var budget = CompressionSettings.defaultBudget
    @State private var viewing: MessageNode?

    var body: some View {
        let usage = engine.contextUsage(of: conversation)
        let limit = max(usage.limit, 1)
        InfoSection("上下文") {
            HStack(alignment: .firstTextBaseline) {
                Text("\(TokenFormat.short(usage.total)) / \(TokenFormat.short(usage.limit))")
                    .uiFont(.headline)
                    .monospacedDigit()
                Spacer()
                Text(verbatim: "\(Int((Double(usage.total) / Double(limit) * 100).rounded()))%" + (usage.measured == nil ? String(localized: " · 估算") : ""))
                    .uiFont(.caption)
                    .foregroundStyle(.secondary)
            }
            UsageBar(segments: [
                (.yellow, Double(usage.system) / Double(limit)),
                (.purple, Double(usage.summary) / Double(limit)),
                (.blue, Double(usage.raw) / Double(limit)),
            ], marker: CompressionSettings.triggerRatio)
            LegendRow(color: .yellow, title: String(localized: "系统提示词"), detail: nil, value: TokenFormat.short(usage.system), share: nil)
            if usage.checkpoint != nil {
                LegendRow(color: .purple, title: String(localized: "前情提要"), detail: nil, value: TokenFormat.short(usage.summary), share: nil)
            }
            LegendRow(color: .blue, title: String(localized: "原文"), detail: String(localized: "\(usage.rawCount) 条消息"), value: TokenFormat.short(usage.raw), share: nil)

            Divider().padding(.vertical, 2)
            Toggle("自动压缩", isOn: $auto)
                .uiFont(.callout)
                .toggleStyle(.switch)
                .controlSize(.mini)
            Picker("预算", selection: $budget) {
                ForEach(CompressionSettings.budgetChoices, id: \.self) { Text(TokenFormat.short($0)).tag($0) }
            }
            .uiFont(.callout)
            .controlSize(.small)
            Text(auto
                 ? String(localized: "超过上限的 \(Int(CompressionSettings.triggerRatio * 100))% 时，把较早的内容整理成前情提要，保留最近约 \(Int(CompressionSettings.keepRatio * 100))% 的原文。上限取预算和模型窗口中较小的一个。")
                 : String(localized: "不会自动压缩。可以手动压缩，或在结构图上右键某条消息「压缩到这里」。"))
                .uiFont(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if engine.compressing.contains(conversation.id) {
                    ProgressView().controlSize(.small)
                    Text("正在整理前情提要…").uiFont(.caption).foregroundStyle(.secondary)
                } else {
                    Button("立即压缩") {
                        if let head = engine.visiblePath(of: conversation).last { engine.compress(upTo: head) }
                    }
                    .controlSize(.small)
                    .disabled(engine.visiblePath(of: conversation).isEmpty)
                    .help("把到目前为止的全部内容整理成前情提要（使用当前对话的模型）")
                    if let checkpoint = usage.checkpoint {
                        Button("查看提要") { viewing = checkpoint }
                            .controlSize(.small)
                    }
                }
            }
            if let error = engine.compressionErrors[conversation.id] {
                Text("压缩失败：\(error)").uiFont(.caption).foregroundStyle(.red)
            }
        }
        .sheet(item: $viewing) { node in
            StorySoFarEditor(node: node)
        }
    }
}

/// View / correct a checkpoint's summary, or remove it.
struct StorySoFarEditor: View {
    let node: MessageNode
    @Environment(ChatEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("前情提要").font(.headline)
            Text(String(localized: "之后的请求会用它代替这条消息及之前的原文。记错的地方可以直接改。")
                 + (node.contextSummaryDate.map { String(localized: " 生成于 \($0.formatted(date: .abbreviated, time: .shortened))。") } ?? ""))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
            HStack {
                Button("取消压缩", role: .destructive) {
                    engine.removeCompression(node)
                    dismiss()
                }
                .help("删除这份提要，之后重新发送原文")
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty, trimmed != node.contextSummary {
                        node.contextSummary = trimmed
                        try? engine.context.save()
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 520)
        .onAppear { text = node.contextSummary ?? "" }
    }
}

// MARK: - Assets

/// The asset versions the current branch carries (docs/asset-design.md): what the next request sends.
private struct AssetsSection: View {
    let conversation: Conversation
    let path: [MessageNode]
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        let assets = engine.requestContext(path, includeLast: true).assets
        if !assets.isEmpty {
            InfoSection("素材 · \(assets.count)") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(assets, id: \.versionID) { item in
                        row(item, in: assets)
                    }
                }
            }
        }
    }

    private func row(_ item: AssetExpansion.Introduced, in all: [AssetExpansion.Introduced]) -> some View {
        // A version nested in a conversation snapshot came in with the outermost snapshot's message.
        var top = item
        while let parentID = top.parentID, let parent = all.first(where: { $0.versionID == parentID }) { top = parent }
        let marker = AssetMarkers.marker(top.versionID)
        let node = path.first { $0.text.contains(marker) }
        let quote = node.map { String(engine.displayText($0).replacingOccurrences(of: "\n", with: " ").prefix(24)) } ?? ""
        let parentTitle = item.parentID.flatMap { id in all.first { $0.versionID == id }?.snapshot.title }
        let tokens = TokenEstimate.tokens(item.parentID == nil ? item.expanded : item.snapshot.text)
        return VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "@\(item.snapshot.title) · 第 \(item.snapshot.version) 版 · 约 \(tokens.formatted()) tokens"))
                .uiFont(.callout)
                .foregroundStyle(Color.accentColor)
            Text(parentTitle.map { String(localized: "在「\($0)」里") }
                 ?? (item.beforeCheckpoint
                     ? String(localized: "引入于「\(quote)」· 已提到前情提要前面")
                     : String(localized: "引入于「\(quote)」")))
                .uiFont(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .onTapGesture { if let node { engine.focus(node) } }
        .help("跳到引入它的消息")
    }
}

// MARK: - Pieces

private struct InfoSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .uiFont(.caption, weight: .semibold)
                .foregroundStyle(.secondary)
            content
        }
    }
}

/// A thin horizontal bar of coloured segments (fractions of the whole), like a context meter.
private struct UsageBar: View {
    let segments: [(Color, Double)]
    var marker: Double?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                HStack(spacing: 1) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        if segment.1 > 0 {
                            Rectangle()
                                .fill(segment.0)
                                .frame(width: max(2, geometry.size.width * min(segment.1, 1)))
                        }
                    }
                }
                .clipShape(Capsule())
                if let marker {
                    Rectangle()
                        .fill(.secondary)
                        .frame(width: 1, height: 10)
                        .offset(x: geometry.size.width * marker)
                }
            }
        }
        .frame(height: 6)
        .padding(.vertical, 2)
    }
}

private struct LegendRow: View {
    let color: Color
    let title: String
    let detail: String?
    let value: String
    let share: Double?

    /// With a share (model rows) the details go on a second line, so long model names fit.
    var body: some View {
        HStack(alignment: share == nil ? .center : .firstTextBaseline, spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            if share == nil {
                Text(title).lineLimit(1)
                if let detail { Text(detail).foregroundStyle(.secondary).lineLimit(1) }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).lineLimit(1).truncationMode(.middle)
                    if let detail { Text(detail).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text(value).monospacedDigit()
                if let share {
                    Text("\(Int((share * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
        .uiFont(.caption)
    }
}

private struct Facts: View {
    let rows: [(String, String)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    Text(row.0).foregroundStyle(.secondary).lineLimit(1)
                    Text(row.1).lineLimit(2)
                }
            }
        }
        .uiFont(.caption)
    }
}

// MARK: - Manuscript

/// 汇总 on the manuscript page: the project's overall figures, plus the manuscript's own.
struct ManuscriptInfoPanel: View {
    let project: Project
    @Environment(ChatEngine.self) private var engine
    @State private var book = PriceBook.shared

    var body: some View {
        VStack(spacing: 0) {
            InspectorHeader("汇总")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ProjectInfo(project: project, spend: spend)
                    manuscriptFacts
                    projectAssets
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .controlBackgroundColor))
        }
    }

    private var spend: Spend {
        _ = book.table?.fetchedAt
        _ = book.overrides.count
        _ = engine.revision
        return Spend(conversations: project.sortedConversations, extraAux: project.manuscriptAuxCost, price: engine.priceLookup)
    }

    /// Assets the project's conversations referenced, each with the versions used.
    @ViewBuilder
    private var projectAssets: some View {
        let versions = engine.referencedVersions(in: project)
        if !versions.isEmpty {
            let byAsset = Dictionary(grouping: versions) { $0.asset?.id }
            let order = versions.compactMap { $0.asset?.id }.reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } }
            InfoSection("素材 · \(order.count)") {
                Facts(rows: order.compactMap { id in
                    guard let group = byAsset[id], let asset = group.first?.asset else { return nil }
                    let numbers = group.map(\.number).sorted().map(String.init).joined(separator: "、")
                    return ("@" + asset.name, String(localized: "第 \(numbers) 版"))
                })
            }
        }
    }

    private var manuscriptFacts: some View {
        let blocks = engine.blocks(of: project)
        let collected = blocks.filter { $0.sourceNodeID != nil }.count
        let edited = blocks.filter { engine.versions(of: $0).count > 1 }.count
        let characters = blocks.reduce(0) { $0 + engine.text(of: $1).count }
        return InfoSection("主稿") {
            Facts(rows: [
                (String(localized: "块"), String(localized: "\(blocks.count) 块 · 来自对话 \(collected) · 自己写 \(blocks.count - collected)")),
                (String(localized: "字数"), String(localized: "\(characters.formatted()) 字")),
                (String(localized: "结构"), String(localized: "\(blocks.filter(\.isStructure).count) 个标题")),
                (String(localized: "改动"), String(localized: "\(edited) 块有多个版本")),
                (String(localized: "摘要"), project.manuscriptAuxCost > 0 ? PriceFormat.dollars(project.manuscriptAuxCost) : "—"),

            ])
        }
    }
}
