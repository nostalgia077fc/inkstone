import AppKit
import InkstoneKit
import SwiftUI
import UniformTypeIdentifiers

/// 导出: the manuscript as one document, or the whole project as a folder (see docs/export-design.md).
struct ExportSheet: View {
    let project: Project
    @Environment(ChatEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    enum Kind: Hashable { case manuscript, project }

    @State private var kind: Kind = .manuscript
    @AppStorage("exportFormat") private var formatRaw = ManuscriptText.Format.markdown.rawValue
    @AppStorage("exportSummary") private var includeSummary = false
    @AppStorage("exportSources") private var includeSources = false
    @AppStorage("exportThinking") private var includeThinking = false
    @State private var exported: URL?
    @State private var failure: String?

    private var format: ManuscriptText.Format { ManuscriptText.Format(rawValue: formatRaw) ?? .markdown }
    private var hasSummary: Bool { !(project.manuscriptSummary ?? "").isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("导出「\(project.name)」").uiFont(.headline)
            Picker("导出", selection: $kind) {
                Text("导出主稿").tag(Kind.manuscript)
                Text("导出项目").tag(Kind.project)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: kind) { exported = nil; failure = nil }

            switch kind {
            case .manuscript: manuscriptOptions
            case .project: projectDescription
            }

            if let exported {
                HStack {
                    Label("已导出「\(exported.lastPathComponent)」", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([exported]) }
                        .controlSize(.small)
                }
            }
            if let failure {
                Label(failure, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            HStack {
                Spacer()
                Button(exported == nil ? "取消" : "完成") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(kind == .manuscript ? "导出…" : "选择位置…", action: export)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private var manuscriptOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("格式", selection: $formatRaw) {
                Text(verbatim: "Markdown").tag(ManuscriptText.Format.markdown.rawValue)
                Text("纯文本").tag(ManuscriptText.Format.plainText.rawValue)
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            Toggle("附上主稿摘要（放在正文前面）", isOn: $includeSummary)
                .disabled(!hasSummary)
            Toggle("附上每块的来源（对话、模型、时间）", isOn: $includeSources)
            Text(format == .markdown
                 ? "项目名作一级标题，标星的块作二级标题；粗体、斜体、下划线保留。已移除的块不导出。"
                 : "只留文字，去掉所有格式；标星的块单独成行作标题。已移除的块不导出。")
                .uiFont(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var projectDescription: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("导出成一个文件夹，可以在另一台 Mac 上用 文件 ▸ 导入项目… 导回来：")
            VStack(alignment: .leading, spacing: 4) {
                Text("• project.json：完整数据，导入时读它")
                Text("• 主稿、每条分支、用到的素材：各存一份 Markdown，方便直接阅读")
                Text("• 引用到的素材连同全部版本；对话用到的服务商（不含 API 密钥）；写作提示词设置")
            }
            .foregroundStyle(.secondary)
            Text("回收站里的对话和已移除的主稿块不导出。")
                .foregroundStyle(.secondary)
            Toggle("对话的 Markdown 里附上思考过程", isOn: $includeThinking)
                .padding(.top, 4)
            Text("project.json 里始终有完整的思考过程，导回来不会少；这一项只决定 Markdown 里看不看得到。")
                .foregroundStyle(.secondary)
        }
        .uiFont(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func export() {
        failure = nil
        do {
            switch kind {
            case .manuscript: exported = try exportManuscript() ?? exported
            case .project: exported = try exportProject() ?? exported
            }
        } catch {
            failure = String(localized: "导出失败：\(error.localizedDescription)")
        }
    }

    private func exportManuscript() throws -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = ExportFiles.name(project.name, fallback: String(localized: "主稿")) + "." + format.fileExtension
        panel.allowedContentTypes = [format == .markdown ? (UTType(filenameExtension: "md") ?? .plainText) : .plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let text = engine.manuscriptDocument(of: project, format: format,
                                             includeSummary: includeSummary && hasSummary, includeSources: includeSources)
        try Data(text.utf8).write(to: url)
        return url
    }

    private func exportProject() throws -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "导出到这里")
        panel.message = String(localized: "选一个文件夹，Inkstone 会在里面新建一个以项目命名的文件夹。")
        guard panel.runModal() == .OK, let parent = panel.url else { return nil }
        let access = parent.startAccessingSecurityScopedResource()
        defer { if access { parent.stopAccessingSecurityScopedResource() } }
        return try engine.exportProject(project, into: parent, includeThinking: includeThinking)
    }
}

/// Asks for an exported project folder and imports it. Returns nil if cancelled.
@MainActor
func chooseAndImportProject(_ engine: ChatEngine) -> Result<ProjectImportResult, Error>? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowedContentTypes = [.folder, .json]
    panel.prompt = String(localized: "导入")
    panel.message = String(localized: "选择 Inkstone 导出的项目文件夹（或其中的 project.json）。项目会作为一份副本加进来，现有内容不受影响。")
    guard panel.runModal() == .OK, let url = panel.url else { return nil }
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    return Result { try engine.importProject(from: url) }
}

/// What an import did.
struct ImportResultSheet: View {
    let result: ProjectImportResult
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("已导入「\(result.project.name)」", systemImage: "checkmark.circle.fill")
                .uiFont(.headline)
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 6) {
                Text("\(result.conversations) 个对话，\(result.assetCount) 份素材")
                if !result.reused.isEmpty {
                    line("本机已有、直接沿用的素材", result.reused)
                }
                if !result.extended.isEmpty {
                    line("补上了新版本的素材", result.extended)
                }
                if !result.added.isEmpty {
                    line("新加入素材库的素材", result.added)
                }
                if !result.renamed.isEmpty {
                    line("改了名的素材（本机已有同名或内容不同的素材）",
                         result.renamed.map { "「\($0.from)」→「\($0.to)」" }, quoted: false)
                }
                if !result.promptSettings.isEmpty {
                    line("沿用了导入的写作提示词设置", result.promptSettings)
                }
            }
            .uiFont(.callout)
            if !result.providersAdded.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("新加了服务商：\(result.providersAdded.joined(separator: "、"))", systemImage: "key.fill")
                        .foregroundStyle(.orange)
                    Text("API 密钥不会随项目导出，请到 设置 ▸ 服务商 里填上密钥，这些对话才能继续写。")
                        .foregroundStyle(.secondary)
                }
                .uiFont(.callout)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("好") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func line(_ title: LocalizedStringKey, _ items: [String], quoted: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(.secondary)
            Text(verbatim: items.map { quoted ? "「\($0)」" : $0 }.joined(separator: "、"))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
