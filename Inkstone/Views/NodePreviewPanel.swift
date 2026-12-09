import AppKit
import InkstoneKit
import SwiftUI

/// A borderless, click-through floating panel for hover previews (branch-map nodes, system prompts).
/// It floats above everything instead of being clipped by its view, and stays on screen.
@MainActor
final class FloatingPreview {
    static let shared = FloatingPreview()

    private var panel: NSPanel?
    private var currentKey: AnyHashable?
    private let cursorGap: CGFloat = 14

    /// Shows `content` near the pointer. Re-showing the same key while visible does nothing.
    func show(key: AnyHashable, _ content: some View) {
        guard currentKey != key || panel?.isVisible != true else { return }
        currentKey = key

        let host = NSHostingView(rootView: content)
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let panel = self.panel ?? makePanel()
        panel.contentView = host
        panel.setContentSize(size)
        panel.setFrameOrigin(origin(for: size, near: NSEvent.mouseLocation))
        panel.orderFront(nil)
        self.panel = panel
    }

    /// Hides the panel (only if it is still showing `key`, when given).
    func hide(key: AnyHashable? = nil) {
        if let key, key != currentKey { return }
        currentKey = nil
        panel?.orderOut(nil)
    }

    /// Below-right of the cursor by default; flips left near the right edge and above near the
    /// bottom, then clamps to the visible area of the cursor's screen.
    private func origin(for size: NSSize, near mouse: NSPoint) -> NSPoint {
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 10_000, height: 10_000)

        var x = mouse.x + cursorGap
        if x + size.width > visible.maxX { x = mouse.x - cursorGap - size.width }
        x = min(max(x, visible.minX + 4), visible.maxX - size.width - 4)

        var y = mouse.y - cursorGap - size.height
        if y < visible.minY { y = mouse.y + cursorGap }
        y = min(max(y, visible.minY + 4), visible.maxY - size.height - 4)
        return NSPoint(x: x, y: y)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        return panel
    }
}

/// Branch-map node previews.
enum NodePreviewPanel {
    @MainActor static func show(_ node: MessageNode, scale: CGFloat, engine: ChatEngine) {
        FloatingPreview.shared.show(key: node.id, NodePreviewContent(node: node, text: engine.displayText(node), scale: scale))
    }

    @MainActor static func hide() { FloatingPreview.shared.hide() }
}

private struct NodePreviewContent: View {
    let node: MessageNode
    /// The message as shown (references read `@名称`).
    let text: String
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 6 * scale) {
            if let title = node.label ?? node.validSummary, !title.isEmpty {
                Text(title)
                    .font(.system(size: 13 * scale, weight: .semibold))
            }
            HStack(spacing: 6) {
                Image(systemName: node.role == .user ? "person" : "sparkle")
                Text(node.role == .user ? String(localized: "作者") : (node.model ?? "AI"))

                if node.role == .assistant {
                    // Same model + prompt pairing as everywhere else (static here: the panel is click-through).
                    Image(systemName: PromptIndicator.symbol)
                    Text(PromptIndicator.shortDescription(node.systemPromptUsed))
                }
                if node.isStarred { Image(systemName: "star.fill").foregroundStyle(.yellow) }
            }
            .font(.system(size: 11 * scale))
            .foregroundStyle(.secondary)
            Text(preview)
                .font(.system(size: 13 * scale))
                .lineSpacing(3 * scale)
                .lineLimit(14)
                .foregroundStyle(node.text.isEmpty ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
            if let path = node.pathSummary, !path.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 3 * scale) {
                    Text("到这里为止")
                        .font(.system(size: 11 * scale, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(path)
                        .font(.system(size: 12 * scale))
                        .lineSpacing(2 * scale)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(width: 356 * scale, alignment: .leading)
        .floatingCard(scale: scale)
    }

    private var preview: String {
        if text.isEmpty { return node.errorMessage ?? String(localized: "（空）") }
        let plain = InlineMarkup.parse(text).map(\.text).joined()
        return plain.count > 900 ? String(plain.prefix(900)) + "…" : plain
    }
}
