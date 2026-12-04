import InkstoneKit
import SwiftData
import SwiftUI

// MARK: - Geometry

struct MapGeometry {
    static let scaleRange = 0.1...3.0
    static func clamp(_ scale: Double) -> Double { min(max(scale, scaleRange.lowerBound), scaleRange.upperBound) }

    let layout: TreeLayout
    let scale: Double
    /// Visible area of the map. The content is never smaller than this, and the tree is centred in it.
    var viewport: CGSize = .zero
    /// Upper bound for stretched row spacing (points, already including the UI text scale).
    var rowCap: CGFloat = 60
    let padding: CGFloat = 24

    /// Horizontal spacing follows the zoom. Everything scales together, so fitting a large tree can
    /// zoom out as far as needed; nodes, rings and badges shrink instead of overlapping.
    var spacingX: CGFloat { 30 * scale }

    /// Vertical spacing: never tighter than horizontal; when the map has room to spare it stretches to
    /// fill the height, but not beyond `rowCap` (flat trees only get a little taller).
    var spacingY: CGFloat {
        guard layout.rowCount > 1, viewport.height > 0 else { return spacingX }
        let fill = (viewport.height - padding * 2) / CGFloat(layout.rowCount - 1)
        return max(spacingX, min(fill, rowCap))
    }

    var nodeSize: CGFloat { max(11 * scale, 2.5) }
    /// Gap between a node and its focus ring.
    var ringGap: CGFloat { min(5, min(spacingX, spacingY) * 0.15) }

    /// The tree's own extent.
    var treeSize: CGSize {
        CGSize(
            width: CGFloat(max(layout.columnCount - 1, 0)) * spacingX + padding * 2,
            height: CGFloat(max(layout.rowCount - 1, 0)) * spacingY + padding * 2
        )
    }

    /// Content size: at least the viewport, so the whole visible area can be dragged.
    var size: CGSize {
        CGSize(width: max(treeSize.width, viewport.width), height: max(treeSize.height, viewport.height))
    }

    /// Top-left of the grid, centring the tree when it is smaller than the viewport.
    var origin: CGPoint {
        CGPoint(x: (size.width - treeSize.width) / 2 + padding, y: (size.height - treeSize.height) / 2 + padding)
    }

    func point(_ id: UUID) -> CGPoint? {
        layout.positions[id].map(point(for:))
    }

    func point(for position: TreePosition) -> CGPoint {
        CGPoint(x: origin.x + position.column * spacingX, y: origin.y + CGFloat(position.row) * spacingY)
    }

    /// Converts a content point to fractional grid coordinates (scale-independent).
    func grid(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) / spacingX, y: (point.y - origin.y) / spacingY)
    }

    func content(_ grid: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + grid.x * spacingX, y: origin.y + grid.y * spacingY)
    }

    /// Nearest node within a comfortable click radius.
    func node(at point: CGPoint) -> UUID? {
        let g = grid(point)
        let row = Int(g.y.rounded())
        let reach = max(nodeSize, 12)
        guard abs(g.y - CGFloat(row)) <= reach / spacingY else { return nil }
        let radius = reach / spacingX
        var best: (UUID, CGFloat)?
        for (id, position) in layout.positions where position.row == row {
            let distance = abs(position.column - g.x)
            if distance <= radius, distance < (best?.1 ?? .infinity) { best = (id, distance) }
        }
        return best?.0
    }
}

// MARK: - Canvas

/// The whole tree is drawn in one Canvas (cheap to redraw), with hit testing for hover, click and
/// right-click. Straight runs are folded into a dashed edge with a count badge (click to expand).
/// Keyboard: ↑ parent, ↓ child, ←/→ siblings, ↩ jump there. Drag to pan, pinch to zoom.
struct BranchMapCanvas: View {
    let conversation: Conversation
    @Binding var scale: Double
    /// Bumped by the 适应当前分支 button.
    var fitRequest = 0
    @Environment(ChatEngine.self) private var engine
    @Environment(\.uiScale) private var uiScale

    @State private var position = ScrollPosition()
    @State private var scroll = ScrollState()
    @State private var hovered: UUID?
    @State private var pinchStart: Double?
    @State private var dragStart: CGPoint?
    @State private var didInitialScroll = false
    @State private var pendingDelete: MessageNode?
    @State private var expandedRuns: Set<UUID> = []
    @FocusState private var keyboardFocus: Bool

    private struct NodeStyle {
        let id: UUID
        let point: CGPoint
        let parentPoint: CGPoint?
        let isUser: Bool
        let isError: Bool
        let isStarred: Bool
        /// Compression checkpoint: original messages up to here are sent as a summary.
        let isCheckpoint: Bool
        let onPath: Bool
        let edgeOnPath: Bool
        /// Folded nodes between this node and its parent (drawn as a dashed edge with a badge).
        let folded: Int
    }

    private struct Model {
        let snapshot: ChatEngine.TreeSnapshot
        let folded: FoldedTree
        let geometry: MapGeometry
        let head: UUID?
        let activePath: Set<UUID>
    }

    private func model() -> Model {
        let snapshot = engine.snapshot(of: conversation)
        let head = engine.headID(of: conversation, in: snapshot.index)
        // The head and compression checkpoints are never folded away.
        let checkpoints = snapshot.lookup.values.filter(\.isCheckpoint).map(\.id)
        let folded = FoldedTree(snapshot.index, keepVisible: Set([head].compactMap { $0 } + checkpoints), expanded: expandedRuns)
        let geometry = geometry(TreeLayout(folded.index), zoom: scale)
        let activePath = Set(head.map(snapshot.index.path(to:)) ?? [])
        return Model(snapshot: snapshot, folded: folded, geometry: geometry, head: head, activePath: activePath)
    }

    var body: some View {
        let model = model()
        let geometry = model.geometry
        let folded = model.folded
        // Read model properties here (not inside the Canvas closure) so SwiftUI tracks them.
        let styles: [NodeStyle] = folded.index.nodes.keys.compactMap { id in
            guard let node = model.snapshot.lookup[id], let point = geometry.point(id) else { return nil }
            let parent = folded.index.parent(of: id)
            return NodeStyle(
                id: id, point: point, parentPoint: parent.flatMap(geometry.point),
                isUser: node.role == .user, isError: node.errorMessage != nil, isStarred: node.isStarred,
                isCheckpoint: node.isCheckpoint,
                onPath: model.activePath.contains(id),
                edgeOnPath: model.activePath.contains(id) && parent.map(model.activePath.contains) == true,
                folded: folded.hiddenCounts[id] ?? 0
            )
        }
        let hoveredID = hovered ?? engine.hoveredNodeID
        let rings = Rings(focused: engine.focusedNodeID.flatMap(folded.anchor(for:)),
                          focusedIsFolded: engine.focusedNodeID.map { !folded.index.contains($0) } ?? false,
                          hovered: hoveredID.flatMap(folded.anchor(for:)),
                          hoveredIsFolded: hoveredID.map { !folded.index.contains($0) } ?? false,
                          head: model.head)
        let generatingIDs = Set(model.snapshot.lookup.keys.filter { engine.generating[$0] != nil }.compactMap(folded.anchor(for:)))

        ScrollView([.horizontal, .vertical]) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: generatingIDs.isEmpty)) { timeline in
                Canvas { context, _ in
                    draw(styles, rings: rings, generating: generatingIDs, geometry: geometry,
                         time: timeline.date.timeIntervalSinceReferenceDate, in: &context)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                // No node previews while dragging the map around.
                let id: UUID? = if dragStart == nil, case let .active(location) = phase { geometry.node(at: location) } else { nil }
                guard id != hovered else { return }
                hovered = id
                if let id, let node = model.snapshot.lookup[id] {
                    NodePreviewPanel.show(node, scale: uiScale, engine: engine)
                } else {
                    NodePreviewPanel.hide()
                }
            }
            .onDisappear { NodePreviewPanel.hide() }
            .gesture(SpatialTapGesture().onEnded { tap in
                NodePreviewPanel.hide()
                keyboardFocus = true
                if let end = badge(at: tap.location, styles: styles, geometry: geometry) {
                    withAnimation(.snappy) { _ = expandedRuns.insert(end) }
                } else if let id = geometry.node(at: tap.location), let node = model.snapshot.lookup[id] {
                    engine.focus(node)
                }
            })
            .simultaneousGesture(
                // Mouse drag pans the map (trackpads can also scroll with two fingers).
                // Measured in window coordinates: the canvas itself moves while panning, so local
                // coordinates fed back into the translation and made the map jitter.
                DragGesture(minimumDistance: 4, coordinateSpace: .global)
                    .onChanged { value in
                        if dragStart == nil {
                            dragStart = scroll.offset
                            hovered = nil
                            NodePreviewPanel.hide()
                        }
                        guard let start = dragStart else { return }
                        // No clamping of our own: the scroll view limits the offset to its real
                        // range, so a drag can always reach every edge of the canvas.
                        position.scrollTo(point: CGPoint(x: start.x - value.translation.width,
                                                         y: start.y - value.translation.height))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .contextMenu {
                if let id = hovered, let node = model.snapshot.lookup[id] {
                    NodeMenu(node: node) { pendingDelete = node }
                }
            }
        }
        .scrollPosition($position)
        .focusable()
        .focusEffectDisabled()
        .focused($keyboardFocus)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return]) { press in
            navigate(press.key, model: model) ? .handled : .ignored
        }
        .onScrollGeometryChange(for: ScrollState.self, of: {
            ScrollState(offset: $0.contentOffset, viewport: $0.visibleRect.size, content: $0.contentSize,
                        container: $0.containerSize, insets: $0.contentInsets)
        }) { _, new in
            scroll = new
            // First pass where the content is actually laid out: jump to where the user is.
            guard !didInitialScroll, new.viewport.width > 0, new.content.width > 0 else { return }
            didInitialScroll = true
            // Opening a conversation shows the folded map fitted to the current branch. (The scroll
            // view ignores programmatic scrolls until its first layout pass has settled.)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                fitCurrentBranch(model, animated: false)
            }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    if pinchStart == nil { pinchStart = scale }
                    scale = MapGeometry.clamp((pinchStart ?? scale) * value.magnification)
                }
                .onEnded { _ in pinchStart = nil }
        )
        .onChange(of: scale) { old, new in keepCenter(oldScale: old, newScale: new, layout: geometry.layout) }
        .onChange(of: engine.focusedNodeID) { _, id in
            center(on: id.flatMap(folded.anchor(for:)), geometry: geometry)
        }
        .onChange(of: fitRequest) { fitCurrentBranch(model) }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.4))
        .confirmDeleteMessage($pendingDelete, engine: engine)
        .overlay {
            if model.snapshot.index.isEmpty {
                Text("还没有消息").foregroundStyle(.tertiary)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !expandedRuns.isEmpty {
                Button {
                    withAnimation(.snappy) { expandedRuns.removeAll() }
                } label: {
                    Label("重新折叠", systemImage: "arrow.down.right.and.arrow.up.left")
                        .uiFont(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                // Keep clear of the scroll bars: the area they cover is the container minus the
                // visible rect (zero for overlay scrollers, which still flash in on scroll).
                .padding(.trailing, max(scroll.container.width - scroll.viewport.width, 12) + 6)
                .padding(.bottom, max(scroll.container.height - scroll.viewport.height, 12) + 6)
                .help("把展开的直线段重新折叠起来")
            }
        }
    }

    private struct ScrollState: Equatable {
        var offset: CGPoint = .zero
        /// Visible area (used for layout and centring).
        var viewport: CGSize = .zero
        var content: CGSize = .zero
        /// The whole scroll container and its insets: the scrollable offset range is
        /// [-inset.leading, content - container + inset.trailing] (same for top / bottom).
        var container: CGSize = .zero
        var insets = EdgeInsets()

        var minOffset: CGPoint { CGPoint(x: -insets.leading, y: -insets.top) }
        var maxOffset: CGPoint {
            CGPoint(x: max(content.width - container.width + insets.trailing, -insets.leading),
                    y: max(content.height - container.height + insets.bottom, -insets.top))
        }
    }

    private struct Rings {
        let focused: UUID?
        let focusedIsFolded: Bool
        let hovered: UUID?
        let hoveredIsFolded: Bool
        let head: UUID?
    }

    // MARK: Drawing

    private func badgeRadius(_ geometry: MapGeometry) -> CGFloat { min(max(8 * geometry.scale, 4), 12) }

    /// Beside the dashed edge (to the right of its midpoint), so it never covers the nodes.
    private func badgeCenter(_ style: NodeStyle, geometry: MapGeometry) -> CGPoint? {
        guard style.folded > 0, let from = style.parentPoint else { return nil }
        let mid = CGPoint(x: (from.x + style.point.x) / 2, y: (from.y + style.point.y) / 2)
        return CGPoint(x: mid.x + badgeRadius(geometry) + geometry.nodeSize / 2 + 3, y: mid.y)
    }

    private func badge(at point: CGPoint, styles: [NodeStyle], geometry: MapGeometry) -> UUID? {
        let radius = badgeRadius(geometry) + 3
        return styles.first { style in
            guard let center = badgeCenter(style, geometry: geometry) else { return false }
            return hypot(center.x - point.x, center.y - point.y) <= radius
        }?.id
    }

    private func draw(_ styles: [NodeStyle], rings: Rings, generating: Set<UUID>, geometry: MapGeometry,
                      time: TimeInterval, in context: inout GraphicsContext) {
        let accent = Color.accentColor
        let muted = Color.secondary.opacity(0.55)

        // Off-path edges first, then the active path on top. Folded runs are dashed.
        for onPathPass in [false, true] {
            for style in styles where style.edgeOnPath == onPathPass {
                guard let from = style.parentPoint else { continue }
                var line = Path()
                line.move(to: from)
                let midY = (from.y + style.point.y) / 2
                line.addCurve(to: style.point,
                              control1: CGPoint(x: from.x, y: midY),
                              control2: CGPoint(x: style.point.x, y: midY))
                let width: CGFloat = onPathPass ? 2.2 : 1
                context.stroke(line, with: .color(onPathPass ? accent : .secondary.opacity(0.35)),
                               style: StrokeStyle(lineWidth: width, dash: style.folded > 0 ? [4, 3] : []))
            }
        }

        // Count badges on folded runs.
        let radius = badgeRadius(geometry)
        for style in styles {
            guard let center = badgeCenter(style, geometry: geometry) else { continue }
            let rect = CGRect(x: center.x - radius, y: center.y - radius * 0.75, width: radius * 2, height: radius * 1.5)
            let capsule = Path(roundedRect: rect, cornerRadius: radius * 0.75)
            context.fill(capsule, with: .color(Color(nsColor: .controlBackgroundColor)))
            let highlighted = (rings.focusedIsFolded && rings.focused == style.id) || (rings.hoveredIsFolded && rings.hovered == style.id)
            context.stroke(capsule, with: .color(highlighted ? accent : (style.edgeOnPath ? accent.opacity(0.6) : .secondary.opacity(0.5))),
                           lineWidth: highlighted ? 2 : 1)
            context.draw(Text("\(style.folded)").font(.system(size: max(radius * 1.1, 5), weight: .medium))
                            .foregroundStyle(.secondary), at: center)
        }

        let size = geometry.nodeSize
        for style in styles {
            let rect = CGRect(x: style.point.x - size / 2, y: style.point.y - size / 2, width: size, height: size)
            // Starred nodes are always yellow, whatever path they are on.
            let color: Color = style.isError ? .red : style.isStarred ? .yellow : (style.onPath ? accent : muted)
            if style.isUser {
                let shape = Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: size * 0.25)
                context.fill(shape, with: .color(style.isStarred ? .yellow : Color(nsColor: .textBackgroundColor)))
                context.stroke(shape, with: .color(color), lineWidth: 2)
            } else {
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }

            // Checkpoint: a short purple bar under the node, like a cut line.
            if style.isCheckpoint {
                let bar = CGRect(x: style.point.x - size * 0.8, y: style.point.y + size * 0.5 + geometry.ringGap + 1,
                                 width: size * 1.6, height: max(2, size * 0.18))
                context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(.purple))
            }

            let gap = geometry.ringGap
            if style.id == rings.focused && !rings.focusedIsFolded {
                context.stroke(Path(ellipseIn: rect.insetBy(dx: -gap, dy: -gap)), with: .color(accent.opacity(0.9)),
                               lineWidth: min(2.5, gap * 0.6 + 1))
            } else if (style.id == rings.hovered && !rings.hoveredIsFolded) || style.id == rings.head {
                context.stroke(Path(ellipseIn: rect.insetBy(dx: -gap * 0.9, dy: -gap * 0.9)), with: .color(accent.opacity(0.4)),
                               lineWidth: min(1.5, gap * 0.4 + 0.5))
            }

            if generating.contains(style.id) {
                let phase = time.truncatingRemainder(dividingBy: 1)
                let grow = 4 + 8 * phase
                context.stroke(Path(ellipseIn: rect.insetBy(dx: -grow, dy: -grow)),
                               with: .color(accent.opacity(0.9 * (1 - phase))), lineWidth: 1.5)
            }
        }
    }

    // MARK: Keyboard

    /// Arrow keys move the focus ring over visible nodes; Return jumps there.
    private func navigate(_ key: KeyEquivalent, model: Model) -> Bool {
        let tree = model.folded.index
        guard let current = engine.focusedNodeID.flatMap(model.folded.anchor(for:)) ?? model.head else { return false }
        var target: UUID?
        switch key {
        case .upArrow:
            target = tree.parent(of: current)
        case .downArrow:
            let children = tree.children(of: current)
            target = children.first(where: model.activePath.contains) ?? children.last
        case .leftArrow, .rightArrow:
            let siblings = tree.siblings(of: current)
            if let index = siblings.firstIndex(of: current) {
                let next = index + (key == .leftArrow ? -1 : 1)
                if siblings.indices.contains(next) { target = siblings[next] }
            }
        case .return:
            if let node = model.snapshot.lookup[current] { engine.focus(node) }
            return true
        default:
            return false
        }
        if let target { engine.focusedNodeID = target }
        return true
    }

    // MARK: Scrolling and zoom

    /// Map zoom × UI text size: nodes and spacing grow with the UI size too.
    private func geometry(_ layout: TreeLayout, zoom: Double) -> MapGeometry {
        MapGeometry(layout: layout, scale: zoom * uiScale, viewport: scroll.viewport, rowCap: 60 * uiScale)
    }

    /// Zooms and scrolls so the whole current branch (root → head) fits the viewport.
    private func fitCurrentBranch(_ model: Model, animated: Bool = true) {
        guard scroll.viewport.width > 0 else { return }
        let positions = model.activePath.compactMap { id in model.folded.index.contains(id) ? model.geometry.layout.positions[id] : nil }
        guard let first = positions.first else { return }
        var minC = first.column, maxC = first.column, minR = first.row, maxR = first.row
        for p in positions {
            minC = min(minC, p.column); maxC = max(maxC, p.column)
            minR = min(minR, p.row); maxR = max(maxR, p.row)
        }
        let margin = model.geometry.padding * 2 + 24
        let unit = 30 * uiScale
        var fits: [Double] = []
        if maxC > minC { fits.append(Double((scroll.viewport.width - margin) / (CGFloat(maxC - minC) * unit))) }
        if maxR > minR { fits.append(Double((scroll.viewport.height - margin) / (CGFloat(maxR - minR) * unit))) }
        let newScale = MapGeometry.clamp(min(fits.min() ?? scale, 2.0))
        let gridCenter = CGPoint(x: (minC + maxC) / 2, y: CGFloat(minR + maxR) / 2)
        withAnimation(animated ? .snappy : nil) { scale = newScale }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            let geometry = geometry(model.geometry.layout, zoom: newScale)
            withAnimation(animated ? .snappy : nil) {
                position.scrollTo(point: clampedOrigin(centeredOn: geometry.content(gridCenter), content: geometry.size))
            }
        }
    }

    /// Scrolls so `id` sits in the middle of the viewport (clamped to the content).
    private func center(on id: UUID?, geometry: MapGeometry) {
        guard let id, let point = geometry.point(id), scroll.viewport.width > 0 else { return }
        let target = clampedOrigin(centeredOn: point, content: geometry.size)
        withAnimation(.snappy) { position.scrollTo(point: target) }
    }

    /// While zooming, keep whatever is at the viewport centre in place.
    private func keepCenter(oldScale: Double, newScale: Double, layout: TreeLayout) {
        guard scroll.viewport.width > 0 else { return }
        let old = geometry(layout, zoom: oldScale)
        let new = geometry(layout, zoom: newScale)
        let centre = CGPoint(x: scroll.offset.x + scroll.viewport.width / 2, y: scroll.offset.y + scroll.viewport.height / 2)
        let target = new.content(old.grid(centre))
        position.scrollTo(point: clampedOrigin(centeredOn: target, content: new.size))
    }

    private func clampedOrigin(centeredOn point: CGPoint, content: CGSize) -> CGPoint {
        clampedOrigin(CGPoint(x: point.x - scroll.viewport.width / 2, y: point.y - scroll.viewport.height / 2), content: content)
    }

    /// Clamps to the scroll view's real offset range (content, whole container and insets).
    private func clampedOrigin(_ origin: CGPoint, content: CGSize) -> CGPoint {
        guard scroll.container.width > 0 else { return origin }
        let low = scroll.minOffset, high = scroll.maxOffset
        return CGPoint(x: min(max(origin.x, low.x), high.x), y: min(max(origin.y, low.y), high.y))
    }
}

private struct NodeMenu: View {
    let node: MessageNode
    let onDelete: () -> Void
    @Environment(ChatEngine.self) private var engine

    var body: some View {
        Button("跳到这里") { engine.focus(node) }
        Button("回到这里（之后的内容保留为分支）") { engine.rollback(to: node) }
        Button(node.starActionTitle) { engine.toggleStar(node) }
        SummarizeMenuItems(node: node)
        CompressionMenuItems(node: node)
        Divider()
        Button("删除这条消息…", role: .destructive, action: onDelete)
    }
}
