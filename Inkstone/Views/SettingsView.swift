import InkstoneKit
import SwiftData
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("服务商", systemImage: "network") { ProvidersSettings() }
            Tab("通用", systemImage: "gearshape") { GeneralSettings() }
            Tab("价格", systemImage: "dollarsign.circle") { PriceSettings() }
        }
        .frame(width: 760, height: 520)
    }
}

// MARK: - Providers

private struct ProviderPreset: Identifiable {
    let name: String
    let kind: ProviderKind
    let baseURL: String
    var id: String { name }

    static let all: [ProviderPreset] = [
        .init(name: "Anthropic", kind: .anthropic, baseURL: ProviderKind.anthropic.defaultBaseURL),
        .init(name: "OpenAI", kind: .openAICompatible, baseURL: "https://api.openai.com/v1"),
        .init(name: "DeepSeek", kind: .openAICompatible, baseURL: "https://api.deepseek.com/v1"),
        .init(name: "OpenRouter", kind: .openAICompatible, baseURL: "https://openrouter.ai/api/v1"),
        .init(name: String(localized: "Ollama（本地）"), kind: .openAICompatible, baseURL: "http://localhost:11434/v1"),
        .init(name: String(localized: "LM Studio（本地）"), kind: .openAICompatible, baseURL: "http://localhost:1234/v1"),
        .init(name: "Google Gemini", kind: .gemini, baseURL: ProviderKind.gemini.defaultBaseURL),
    ]
}

private struct ProvidersSettings: View {
    @Environment(\.modelContext) private var context
    @Environment(ChatEngine.self) private var engine
    @Query(sort: \ProviderConfig.sortIndex) private var providers: [ProviderConfig]
    @State private var selection: UUID?

    var body: some View {
        // A plain HStack (not HSplitView + sidebar list) so the list stays below the tab bar.
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(providers) { provider in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(provider.name)
                            Text(provider.kind.localizedName).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                        .tag(provider.id)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                Divider()
                HStack(spacing: 0) {
                    Menu {
                        ForEach(ProviderPreset.all) { preset in
                            Button(preset.name) { add(preset) }
                        }
                    } label: {
                        Image(systemName: "plus").frame(width: 24, height: 20)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("添加服务商")
                    Divider().frame(height: 16)
                    Button { removeSelected() } label: {
                        Image(systemName: "minus").frame(width: 24, height: 20)
                    }
                    .buttonStyle(.borderless)
                    .disabled(selection == nil)
                    .help("删除所选服务商")
                    Spacer()
                }
                .padding(4)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(.rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            .frame(width: 210)
            .padding([.leading, .vertical], 20)

            Group {
                if let provider = providers.first(where: { $0.id == selection }) {
                    ProviderDetail(provider: provider).id(provider.id)
                } else {
                    ContentUnavailableView(
                        "添加一个服务商",
                        systemImage: "network",
                        description: Text("点左下角的 + 选择预设：Anthropic、OpenAI、DeepSeek、OpenRouter、Ollama、Gemini……")
                    )
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { if selection == nil { selection = providers.first?.id } }
    }

    private func add(_ preset: ProviderPreset) {
        let provider = ProviderConfig(kind: preset.kind, name: preset.name)
        provider.baseURL = preset.baseURL
        provider.sortIndex = (providers.map(\.sortIndex).max() ?? 0) + 1
        context.insert(provider)
        selection = provider.id
    }

    private func removeSelected() {
        guard let provider = providers.first(where: { $0.id == selection }) else { return }
        Keychain.deleteAPIKey(for: provider.id)
        selection = providers.first { $0.id != provider.id }?.id
        engine.deleteProvider(provider)
    }
}

private struct ProviderDetail: View {
    @Bindable var provider: ProviderConfig
    @State private var apiKey = ""
    @State private var keySaved = true
    /// Set when the saved key couldn't be read: the empty field then must not overwrite it.
    @State private var unreadable: OSStatus?
    @State private var status: Status = .idle
    @State private var newModel = ""

    enum Status: Equatable {
        case idle, working(String), success(String), failure(String)
    }

    var body: some View {
        Form {
            Section {
                TextField("名称", text: $provider.name)
                Picker("类型", selection: Binding(
                    get: { provider.kind },
                    set: { newKind in
                        if provider.baseURL == provider.kind.defaultBaseURL || provider.baseURL.isEmpty {
                            provider.baseURL = newKind.defaultBaseURL
                        }
                        provider.kind = newKind
                    }
                )) {
                    ForEach(ProviderKind.allCases) { Text($0.localizedName).tag($0) }
                }
                TextField("接口地址", text: $provider.baseURL, prompt: Text(provider.kind.defaultBaseURL))
                    .textContentType(.URL)
                HStack {
                    SecureField("API 密钥", text: $apiKey, prompt: Text(provider.kind == .openAICompatible ? "本地模型可留空" : "必填"))
                        .onChange(of: apiKey) { keySaved = false }
                        .onSubmit(saveKey)
                    Button(keySaved ? "已保存" : "保存", action: saveKey)
                        .disabled(keySaved)
                }
            } footer: {
                if let unreadable {
                    Text("读不到钥匙串里已保存的密钥（错误 \(String(unreadable))），原来的密钥没有动。重新填写并保存会替换它。")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Text("API 密钥只保存在本机钥匙串中，不会写入数据库，也不会同步。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("模型") {
                Picker("默认模型", selection: $provider.defaultModel) {
                    if provider.defaultModel.isEmpty { Text("未选择").tag("") }
                    ForEach(provider.models, id: \.self) { Text($0).tag($0) }
                }
                HStack {
                    TextField("手动添加模型 ID", text: $newModel)
                        .onSubmit(addModel)
                    Button("添加", action: addModel)
                        .disabled(newModel.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    Button("从服务商获取模型列表") { Task { await fetchModels() } }
                    Button("测试连接") { Task { await test() } }
                        .disabled(provider.defaultModel.isEmpty)
                    Spacer()
                    statusView
                }
                if !provider.models.isEmpty {
                    Text(provider.models.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        // A scroll view touching the top safe-area edge extends its backdrop under the tab bar, which
        // drew a seam above the provider list. Keeping a small gap stops that.
        .padding(.top, 6)
        .onAppear {
            switch Keychain.lookup(for: provider.id) {
            case let .found(key): apiKey = key
            case .missing: apiKey = ""
            case let .failed(status): apiKey = ""; unreadable = status
            }
            keySaved = true
        }
        .onDisappear { if !keySaved { saveKey() } }
    }

    @ViewBuilder
    private var statusView: some View {
        switch status {
        case .idle: EmptyView()
        case let .working(text):
            HStack(spacing: 6) { ProgressView().controlSize(.small); Text(text) }.foregroundStyle(.secondary)
        case let .success(text):
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green).lineLimit(2)
        case let .failure(text):
            Label(text, systemImage: "xmark.octagon.fill").foregroundStyle(.red).lineLimit(3).textSelection(.enabled)
        }
    }

    private func saveKey() {
        keySaved = true
        // The field is empty only because the saved key couldn't be read: keep the saved key.
        if unreadable != nil, apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        Keychain.setAPIKey(apiKey, for: provider.id)
        unreadable = nil
    }

    private func addModel() {
        let model = newModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { return }
        if !provider.models.contains(model) { provider.models = provider.models + [model] }
        if provider.defaultModel.isEmpty { provider.defaultModel = model }
        newModel = ""
    }

    private func fetchModels() async {
        saveKey()
        status = .working(String(localized: "获取中…"))
        do {
            let models = try await provider.makeProvider().listModels()
            provider.models = models
            if provider.defaultModel.isEmpty || !models.contains(provider.defaultModel) {
                provider.defaultModel = models.first(where: { $0 == provider.kind.suggestedModel }) ?? models.first ?? ""
            }
            status = .success(String(localized: "获取到 \(models.count) 个模型"))
        } catch {
            status = .failure(KitStrings.describe(error))
        }
    }

    private func test() async {
        saveKey()
        status = .working(String(localized: "测试中…"))
        let request = ChatRequest(
            model: provider.defaultModel,
            messages: [ChatMessage(role: .user, text: "Reply with the single word: OK")],
            maxTokens: 2_000,
            effort: provider.kind.supportsEffort ? .low : nil
        )
        do {
            var reply = ""
            for try await event in provider.makeProvider().stream(request) {
                if case let .textDelta(delta) = event { reply += delta }
            }
            let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            status = text.isEmpty ? .failure(ChatEngine.emptyReplyMessage)
                : .success(String(localized: "连接正常：\(String(text.prefix(40)))"))
        } catch {
            status = .failure(KitStrings.describe(error))
        }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @Query(sort: \ProviderConfig.sortIndex) private var providers: [ProviderConfig]
    @AppStorage(NewConversationSettings.providerKey) private var defaultProviderID = ""
    @AppStorage(NewConversationSettings.modelKey) private var defaultModel = ""
    @AppStorage(TextSettings.serifRepliesKey) private var serifReplies = true
    @AppStorage(TextSettings.replySizeKey) private var replyFontSize = TextSizes.defaultReply
    @AppStorage(TextSettings.uiSizeKey) private var uiFontSize = TextSizes.defaultUI
    @AppStorage(PromptSettings.enabledKey) private var baseEnabled = true
    @AppStorage(PromptSettings.familyNotesKey) private var familyNotes = true
    @State private var editingBase = false
    @AppStorage(AuxSettings.providerKey) private var auxProviderID = ""
    @AppStorage(AuxSettings.modelKey) private var auxModel = ""
    @AppStorage(AuxSettings.autoSummariesKey) private var auxSummaries = true
    @AppStorage(AuxSettings.autoTitlesKey) private var auxTitles = true
    @AppStorage(AuxSettings.suggestionsKey) private var auxSuggestions = true

    var body: some View {
        Form {
            LanguageSection()
            Section("新对话默认使用") {
                Picker("服务商", selection: $defaultProviderID) {
                    Text("第一个服务商").tag("")
                    ForEach(providers) { Text($0.name).tag($0.id.uuidString) }
                }
                .onChange(of: defaultProviderID) { defaultModel = "" }
                if let provider = providers.first(where: { $0.id.uuidString == defaultProviderID }) {
                    Picker("模型", selection: $defaultModel) {
                        Text("服务商的默认模型").tag("")
                        ForEach(provider.models, id: \.self) { Text($0).tag($0) }
                    }
                }
            }
            Section {
                Picker("模型", selection: Binding(
                    get: { auxModel.isEmpty ? "" : "\(auxProviderID)|\(auxModel)" },
                    set: { value in
                        let parts = value.split(separator: "|", maxSplits: 1).map(String.init)
                        auxProviderID = parts.first ?? ""
                        auxModel = parts.count > 1 ? parts[1] : ""
                    }
                )) {
                    Text("未设置").tag("")
                    ForEach(providers) { provider in
                        Section(provider.name) {
                            ForEach(provider.models, id: \.self) { model in
                                Text(model).tag("\(provider.id.uuidString)|\(model)")
                            }
                        }
                    }
                }
                Toggle("回复后自动生成摘要", isOn: $auxSummaries).disabled(auxModel.isEmpty)
                Toggle("自动起对话标题", isOn: $auxTitles).disabled(auxModel.isEmpty)
                Toggle("输入框上方的建议", isOn: $auxSuggestions).disabled(auxModel.isEmpty)
            } header: {
                Text("辅助模型")
            } footer: {
                Text(auxModel.isEmpty
                     ? "未设置时以上都不会自动运行；摘要仍可在分支列表或结构图上手动生成。"
                     : "每条回复后会额外发出几次很短的请求。建议选便宜、快的模型。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("写作提示词") {
                Toggle(isOn: $baseEnabled) {
                    Text("基础写作规范")
                    Text("让模型直接写正文：不寒暄、不总结、不加标题列表，中文全角标点")
                }
                Toggle(isOn: $familyNotes) {
                    Text("按模型调整")
                    Text("针对 Claude、GPT、Gemini、DeepSeek 各自的习惯补充几句")
                }
                .disabled(!baseEnabled)
                LabeledContent("规范内容") {
                    Button("编辑…") { editingBase = true }
                }
                .disabled(!baseEnabled)
            }
            Section("文字") {
                Toggle(isOn: $serifReplies) {
                    Text("书卷字体")
                    Text("回复使用衬线体：中文宋体，西文 \(ReplyTypography.latinSerifName)，日韩文明朝体")
                }
                sizeSlider("回复字号", value: $replyFontSize, hint: "回复正文")
                sizeSlider("界面字号", value: $uiFontSize, hint: "其余文字与按钮")
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $editingBase) { BasePromptEditor() }
    }

    /// Fixed-width slider so both rows line up regardless of their labels.
    private func sizeSlider(_ title: LocalizedStringKey, value: Binding<Double>, hint: LocalizedStringKey) -> some View {

        LabeledContent {
            HStack(spacing: 10) {
                Slider(value: value, in: TextSizes.range, step: 1)
                    .frame(width: 220)
                Text("\(Int(value.wrappedValue))").monospacedDigit().frame(width: 24, alignment: .trailing)
            }
        } label: {
            Text(title)
            Text(hint)
        }
    }
}

/// 界面语言: follow the system, or pick one; applies after a restart.
private struct LanguageSection: View {
    @State private var choice = LanguageSettings.choice()

    var body: some View {
        Section("语言") {
            Picker("界面语言", selection: $choice) {
                Text("跟随系统").tag(LanguageSettings.Choice.system)
                Text(verbatim: "简体中文").tag(LanguageSettings.Choice.simplifiedChinese)
                Text(verbatim: "English").tag(LanguageSettings.Choice.english)
            }
            .onChange(of: choice) { LanguageSettings.setChoice(choice) }
            if choice != LanguageSettings.atLaunch {
                LabeledContent {
                    Button("立即重新启动") { Self.relaunch() }
                } label: {
                    Text("重新启动 Inkstone 后生效")
                    Text("对话、主稿和提示词的内容不会改变。")
                }
            }
        }
    }

    /// Opens a fresh instance (with the same launch arguments), then quits this one.
    private static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = Array(CommandLine.arguments.dropFirst())
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

/// Edits the base writing guidelines. An empty custom text means "use the built-in default".
private struct BasePromptEditor: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PromptSettings.textKey) private var custom = ""
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("基础写作规范").font(.headline)
            Text("对所有对话生效，位于系统提示词的最前面。项目文风和对话说明会接在它后面。")
                .font(.callout)
                .foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.body)
                .padding(6)
                .scrollContentBackground(.hidden)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
            HStack {
                Button("恢复默认") { draft = WritingPrompt.defaultBase }
                    .disabled(draft == WritingPrompt.defaultBase)
                Spacer()
                Button("取消", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    custom = trimmed == WritingPrompt.defaultBase.trimmingCharacters(in: .whitespacesAndNewlines) ? "" : draft
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 620, height: 520)
        .onAppear { draft = custom.isEmpty ? WritingPrompt.defaultBase : custom }
    }
}
