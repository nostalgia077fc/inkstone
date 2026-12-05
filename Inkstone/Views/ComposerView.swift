import InkstoneKit
import SwiftData
import SwiftUI

struct ComposerView: View {
    let conversation: Conversation
    let path: [MessageNode]
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale
    @State private var draft = ""
    @State private var selection: TextSelection?
    /// Sending is waiting for snapshots of the conversations the draft mentions.
    @State private var preparing: [String]?
    @State private var prepareError: String?
    @FocusState private var focused: Bool

    var body: some View {
        let generating = engine.isGenerating(in: conversation)
        VStack(spacing: 8) {
            positionBanner(generating: generating)
            if !generating, draft.isEmpty { suggestionBar }
            assetBar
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
                    TextEditor(text: $draft, selection: $selection)
                        .uiFont(.body)
                        .scrollContentBackground(.hidden)
                        .focused($focused)
                        // Three lines tall by default; grows with the text.
                        .frame(minHeight: 61 * uiScale, maxHeight: 240 * uiScale)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 10)
                        .onKeyPress(.tab) {
                            guard let first = completions.first else { return .ignored }
                            complete(with: first)
                            return .handled
                        }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                HStack(spacing: 6) {
                    ModelPickerMenu(conversation: conversation)
                    ComposerPromptButton(conversation: conversation)
                    EffortMenu(conversation: conversation)
                    assetMenu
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

    // MARK: Assets

    /// Character offset of the cursor in the draft (the end when unknown).
    private var cursor: Int {
        guard case let .selection(range)? = selection?.indices,
              range.upperBound <= draft.endIndex else { return draft.count }
        return draft.distance(from: draft.startIndex, to: range.upperBound)
    }

    /// The `@…` being typed at the cursor.
    private var partial: (start: Int, typed: String)? {
        AssetMarkers.partialName(in: draft, cursor: cursor)
    }

    /// Assets and conversations the `@…` being typed could mean, unless it already names one exactly.
    private var completions: [ChatEngine.Mention] {
        guard let partial else { return [] }
        let matches = engine.mentionCompletions(for: partial.typed, in: conversation)
        if matches.count == 1, matches[0].name == partial.typed { return [] }
        return Array(matches.prefix(8))
    }

    /// While typing `@…`: the matching assets and conversations. Otherwise: what the message will reference.
    @ViewBuilder
    private var assetBar: some View {
        let options = completions
        let referenced = options.isEmpty ? engine.pendingReferences(in: draft, from: conversation) : []
        if let preparing {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("正在压缩「\(preparing.joined(separator: "」「"))」，压完就发送…")
            }
            .uiFont(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        } else if let prepareError {
            HStack(spacing: 6) {
                Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                Text(verbatim: prepareError).textSelection(.enabled).lineLimit(3)
                Spacer()
                Button { self.prepareError = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
            }
            .uiFont(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        } else if !options.isEmpty || !referenced.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "doc.text")
                    .foregroundStyle(.tertiary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if !options.isEmpty {
                            ForEach(options) { option in
                                Button { complete(with: option) } label: {
                                    HStack(spacing: 4) {
                                        if case .conversation = option {
                                            Image(systemName: "bubble.left.and.text.bubble.right")
                                        }
                                        Text(verbatim: "@" + option.name)
                                    }
                                    .lineLimit(1)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(.quaternary.opacity(0.6), in: .capsule)
                                    .contentShape(.capsule)
                                }
                                .buttonStyle(.plain)
                                .help(help(for: option, first: options.first?.id == option.id))
                            }
                        } else {
                            Text("将引用")
                            ForEach(referenced) { reference in
                                if let label = label(for: reference) {
                                    Text(verbatim: label)
                                        .lineLimit(1)
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.accentColor.opacity(0.1), in: .capsule)
                                }
                            }
                        }
                    }
                }
            }
            .uiFont(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        }
    }

    private func help(for option: ChatEngine.Mention, first: Bool) -> String {
        switch option {
        case .asset: first ? String(localized: "引用这份素材（Tab）") : String(localized: "引用这份素材")
        case .conversation: first ? String(localized: "引用这个对话压缩后的样子，发送时压缩（Tab）")
                                  : String(localized: "引用这个对话压缩后的样子，发送时压缩")
        }
    }

    private func label(for reference: ChatEngine.PendingReference) -> String? {
        switch reference {
        case let .version(id):
            guard let snapshot = engine.assetSnapshot(id) else { return nil }
            return String(localized: "@\(snapshot.title) · 第 \(snapshot.version) 版 · 约 \(TokenEstimate.tokens(snapshot.text).formatted()) tokens")
        case let .conversation(source, current?):
            return String(localized: "@\(source.displayTitle) · 沿用「\(current.title)」第 \(current.number) 版")
        case let .conversation(source, nil):
            return String(localized: "@\(source.displayTitle) · 发送时压缩")
        }
    }

    /// Inserts a reference to an asset or another conversation of the project at the cursor.
    private var assetMenu: some View {
        Menu {
            let assets = engine.referenceableAssets()
            let conversations = engine.referenceableConversations(from: conversation)
            Section("素材") {
                if assets.isEmpty {
                    Text("素材库还是空的")
                }
                ForEach(assets) { asset in
                    Button(asset.name) { insert("@" + asset.name) }
                }
            }
            Section("这个项目里的对话") {
                if conversations.isEmpty {
                    Text("没有其他对话")
                }
                ForEach(conversations) { other in
                    Button(other.displayTitle) { insert("@" + other.displayTitle) }
                }
            }
        } label: {
            Image(systemName: "at")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("引用一份素材，或这个项目里的另一个对话（也可以直接输入 @）")
        .accessibilityLabel("引用素材或对话")
    }

    /// Replaces the `@…` being typed with the full reference.
    private func complete(with option: ChatEngine.Mention) {
        guard let partial else { return insert("@" + option.name) }
        let start = draft.index(draft.startIndex, offsetBy: partial.start)
        let end = draft.index(draft.startIndex, offsetBy: cursor)
        replace(start..<end, with: "@" + option.name)
    }

    private func insert(_ text: String) {
        let at = draft.index(draft.startIndex, offsetBy: min(cursor, draft.count))
        replace(at..<at, with: text)
    }

    private func replace(_ range: Range<String.Index>, with text: String) {
        let offset = draft.distance(from: draft.startIndex, to: range.lowerBound) + text.count
        draft.replaceSubrange(range, with: text)
        selection = TextSelection(insertionPoint: draft.index(draft.startIndex, offsetBy: offset))
        focused = true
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
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || preparing != nil)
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
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, preparing == nil else { return }
        prepareError = nil
        let sources = engine.mentionedConversations(in: text, from: conversation)
        guard !sources.isEmpty else {
            draft = ""
            engine.send(text, in: conversation)
            return
        }
        // Conversations are compressed when the message is sent; the draft stays until that worked.
        let pending = sources.filter { engine.currentSnapshot(of: $0) == nil }.map(\.displayTitle)
        preparing = pending.isEmpty ? nil : pending
        Task {
            defer { preparing = nil }
            do {
                try await engine.sendWithConversationReferences(text, in: conversation)
                if draft == text { draft = "" }
            } catch {
                prepareError = KitStrings.describe(error)
            }
        }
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
