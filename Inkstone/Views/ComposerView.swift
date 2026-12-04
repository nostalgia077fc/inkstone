import InkstoneKit
import SwiftData
import SwiftUI

struct ComposerView: View {
    let conversation: Conversation
    let path: [MessageNode]
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let generating = engine.isGenerating(in: conversation)
        VStack(spacing: 8) {
            positionBanner(generating: generating)
            if !generating, draft.isEmpty { suggestionBar }
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("继续写…  （⌘↩ 发送）")
                            .uiFont(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $draft)
                        .uiFont(.body)
                        .scrollContentBackground(.hidden)
                        .focused($focused)
                        // Three lines tall by default; grows with the text.
                        .frame(minHeight: 61 * uiScale, maxHeight: 240 * uiScale)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 10)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                HStack(spacing: 6) {
                    ModelPickerMenu(conversation: conversation)
                    ComposerPromptButton(conversation: conversation)
                    EffortMenu(conversation: conversation)
                    Spacer()
                    sendButton(generating: generating)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            // A native Liquid Glass panel floating over the transcript, so the input area reads as
            // its own surface rather than blending into the window background.
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(focused ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                                  lineWidth: focused ? 1.5 : 1)
            }
            .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
        }
        .frame(maxWidth: 780)
        .padding(.horizontal, 28)
        .padding(.bottom, 18)
        .padding(.top, 6)
        .frame(maxWidth: .infinity)
        .onAppear { focused = true }
    }

    /// Next-step ideas from the auxiliary model. Picking one fills the box; the user still edits and
    /// sends it. Only shown for the head they were generated for, and only while the box is empty.
    @ViewBuilder
    private var suggestionBar: some View {
        if let suggestions = engine.suggestions[conversation.id], suggestions.nodeID == path.last?.id {
            HStack(spacing: 6) {
                Image(systemName: "lightbulb")
                    .foregroundStyle(.tertiary)
                if suggestions.loading {
                    ProgressView().controlSize(.small)
                    Text("正在想下一步…").foregroundStyle(.tertiary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(suggestions.items, id: \.self) { item in
                                Button {
                                    draft = item
                                    focused = true
                                } label: {
                                    Text(item)
                                        .lineLimit(1)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(.quaternary.opacity(0.6), in: .capsule)
                                        .contentShape(.capsule)
                                }
                                .buttonStyle(.plain)
                                .help("填入输入框（不会直接发送）")
                            }
                        }
                    }
                    Button { engine.refreshSuggestions(conversation) } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless)
                        .help("换一批")
                }
                Button { engine.clearSuggestions(conversation) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .help("隐藏建议")
            }
            .uiFont(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func sendButton(generating: Bool) -> some View {
        if generating {
            Button { engine.stop(conversation) } label: {
                Image(systemName: "stop.fill")
                    .frame(width: 22 * uiScale, height: 22 * uiScale)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .help("停止生成（⌘.）")
        } else {
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .fontWeight(.semibold)
                    .frame(width: 22 * uiScale, height: 22 * uiScale)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("发送（⌘↩）")
        }
    }

    /// Explains where a new message will land when the head is not the end of a branch.
    @ViewBuilder
    private func positionBanner(generating: Bool) -> some View {
        if !generating, let head = path.last {
            let hasChildren = !engine.tree(of: conversation).children(of: head.id).isEmpty
            if head.role == .user {
                banner(
                    icon: "text.bubble",
                    text: "当前位置是一条还没有回复的消息。",
                    action: ("生成回复", { engine.generateReply(in: conversation) })
                )
            } else if hasChildren {
                banner(icon: "arrow.triangle.branch", text: "你回到了一个历史节点，发送的内容会开出一条新分支。", action: nil)
            }
        }
    }

    private func banner(icon: String, text: LocalizedStringKey, action: (LocalizedStringKey, () -> Void)?) -> some View {

        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(text)
            Spacer()
            if let action {
                Button(action.0, action: action.1)
                    .controlSize(.small)
            }
        }
        .uiFont(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private func send() {
        let text = draft
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        draft = ""
        engine.send(text, in: conversation)
    }
}

// MARK: - Model and effort pickers

struct ModelPickerMenu: View {
    @Bindable var conversation: Conversation
    @Query(sort: \ProviderConfig.sortIndex) private var providers: [ProviderConfig]

    var body: some View {
        Menu {
            ForEach(providers) { provider in
                Section(provider.name) {
                    let models = provider.models
                    if models.isEmpty {
                        Text("在设置中获取模型列表").foregroundStyle(.secondary)
                    }
                    ForEach(models, id: \.self) { model in
                        Toggle(isOn: Binding(
                            get: { conversation.providerID == provider.id && currentModel == model },
                            set: { _ in
                                conversation.providerID = provider.id
                                conversation.model = model
                            }
                        )) {
                            Text(model)
                        }
                    }
                }
            }
            Divider()
            SettingsLink { Text("管理服务商…") }
        } label: {
            Text(label)
                .uiFont(.callout)
        }
        // Button-style menu with a plain label: AppKit's borderless popup ignores the scaled font.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .foregroundStyle(.secondary)
        .help("切换这个对话使用的服务商和模型")
    }

    private var currentProvider: ProviderConfig? {
        providers.first { $0.id == conversation.providerID }
    }

    private var currentModel: String { conversation.resolvedModel(currentProvider) }

    private var label: String {
        guard let provider = currentProvider else { return String(localized: "选择模型") }
        let model = currentModel
        return model.isEmpty ? provider.name : model
    }
}

struct EffortMenu: View {
    @Bindable var conversation: Conversation
    @Query private var providers: [ProviderConfig]

    var body: some View {
        if providers.first(where: { $0.id == conversation.providerID })?.kind.supportsEffort == true {
            Menu {
                Picker("思考强度", selection: $conversation.effort) {
                    Text("默认").tag(ReasoningEffort?.none)
                    Divider()
                    ForEach(ReasoningEffort.allCases) { effort in
                        Text(effort.localizedName).tag(ReasoningEffort?.some(effort))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Text("思考：\(conversation.effort?.localizedName ?? String(localized: "默认"))")
                    .uiFont(.callout)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
            .foregroundStyle(.secondary)
            .help("思考强度：越高越深入，也越慢、越贵")
        }
    }
}
