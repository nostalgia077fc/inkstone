import SwiftData
import SwiftUI

/// Every configured model, one section per provider: the 换模型 submenus (regenerate, summarise).
struct ModelMenuItems: View {
    let action: (ProviderConfig, String) -> Void
    @Query(sort: \ProviderConfig.sortIndex) private var providers: [ProviderConfig]

    var body: some View {
        ForEach(providers) { provider in
            Section(provider.name) {
                ForEach(provider.models, id: \.self) { model in
                    Button(model) { action(provider, model) }
                }
            }
        }
    }
}

extension View {
    /// The one confirmation for deleting a single message (chat, map and branch list).
    func confirmDeleteMessage(_ node: Binding<MessageNode?>, engine: ChatEngine) -> some View {
        confirmationDialog("永久删除这条消息？",
                           isPresented: Binding(get: { node.wrappedValue != nil },
                                                set: { if !$0 { node.wrappedValue = nil } })) {
            Button("删除", role: .destructive) {
                if let target = node.wrappedValue { engine.deleteMessage(target) }
                node.wrappedValue = nil
            }
        } message: {
            Text("之后的内容会接到上一条消息后面，分支不受影响。此操作无法撤销。")
        }
    }

    /// Surface of the floating hover panels (node preview, reply info, system prompt).
    func floatingCard(scale: CGFloat) -> some View {
        padding(12 * scale)
            .background(.regularMaterial, in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }
}

extension MessageNode {
    var starActionTitle: LocalizedStringKey { isStarred ? "取消星标" : "星标" }
}
