import SwiftData
import SwiftUI

/// The 概览 inspector: three sibling panes 结构 / 分支 · N / 汇总, each with the same header bar.
struct BranchMapPanel: View {
    let conversation: Conversation
    @Environment(\.openWindow) private var openWindow
    @AppStorage("branchMapScale") private var scale = 1.0
    @State private var fitRequest = 0

    var body: some View {
        VSplitView {
            VStack(spacing: 0) {
                InspectorHeader("结构") {
                    FitButton { fitRequest += 1 }
                    ZoomControls(scale: $scale)
                    MapHeaderButton(systemImage: "arrow.up.left.and.arrow.down.right", help: "在新窗口中打开") {
                        openWindow(id: "branch-map", value: conversation.id)
                    }
                }
                BranchMapCanvas(conversation: conversation, scale: $scale, fitRequest: fitRequest)
            }
            .frame(minHeight: 160, idealHeight: 340)

            BranchListView(conversation: conversation)
                .frame(minHeight: 100, idealHeight: 200)

            InfoPanel(conversation: conversation)
                .frame(minHeight: 100, idealHeight: 280)
        }
    }
}

/// Standalone, resizable window for large trees.
struct BranchMapWindow: View {
    let conversationID: UUID?
    @Environment(\.modelContext) private var context
    @State private var scale = 1.4
    @AppStorage(TextSettings.uiSizeKey) private var uiFontSize = TextSizes.defaultUI
    @State private var fitRequest = 0

    var body: some View {
        if let conversation {
            HSplitView {
                BranchMapCanvas(conversation: conversation, scale: $scale, fitRequest: fitRequest)
                    .frame(minWidth: 400)
                BranchListView(conversation: conversation)
                    .frame(minWidth: 240, idealWidth: 300, maxWidth: 420)
            }
            .navigationTitle("结构 · \(conversation.displayTitle)")
            .uiTextSize(uiFontSize)
            .toolbar {
                ToolbarItem {
                    HStack(spacing: 2) {
                        FitButton { fitRequest += 1 }
                        ZoomControls(scale: $scale)
                    }
                }
            }
        } else {
            ContentUnavailableView("对话已不存在", systemImage: "questionmark.bubble")
        }
    }

    private var conversation: Conversation? {
        guard let id = conversationID else { return nil }
        return try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.id == id })).first
    }
}

private struct ZoomControls: View {
    @Binding var scale: Double

    var body: some View {
        HStack(spacing: 2) {
            MapHeaderButton(systemImage: "minus.magnifyingglass", help: "缩小（也可以用触控板双指捏合）") {
                scale = MapGeometry.clamp(scale / 1.25)
            }
            MapHeaderButton(systemImage: "plus.magnifyingglass", help: "放大") {
                scale = MapGeometry.clamp(scale * 1.25)
            }
        }
    }
}

private struct FitButton: View {
    let action: () -> Void
    var body: some View {
        MapHeaderButton(systemImage: "viewfinder", help: "适应当前分支：缩放并定位到从开头到当前位置的整条分支", action: action)
    }
}

/// Header bar of an inspector pane: title on the left, controls on the right, divider below.
/// Same height whether or not it has buttons.
struct InspectorHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let trailing: Trailing
    @Environment(\.uiScale) private var uiScale

    init(_ title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).uiFont(.headline).lineLimit(1)
                Spacer()
                trailing
            }
            .frame(minHeight: 26 * uiScale)
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .padding(.vertical, 4)
            Divider()
        }
    }
}

/// Icon button sized like a toolbar control (the bare borderless icons were too small to hit).
private struct MapHeaderButton: View {
    let systemImage: String
    let help: LocalizedStringKey

    let action: () -> Void
    @State private var hovering = false
    @Environment(\.uiScale) private var uiScale

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15 * uiScale, weight: .regular))
                .frame(width: 28 * uiScale, height: 26 * uiScale)
                .contentShape(.rect(cornerRadius: 6))
                .background(hovering ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

