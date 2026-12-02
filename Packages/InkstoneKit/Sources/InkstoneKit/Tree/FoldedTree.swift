import Foundation

/// The branch map's view of a tree: straight runs (nodes with exactly one child, inside a single
/// line) are folded away, leaving roots, branch starts, forks, leaves and anything kept on purpose.
public struct FoldedTree: Sendable {
    /// Tree of visible nodes only; each node's parent is its nearest visible ancestor.
    public let index: TreeIndex
    /// Visible node → number of folded nodes between it and its visible parent.
    public let hiddenCounts: [UUID: Int]
    /// Folded node → the visible node that ends its run (where its badge is drawn).
    public let segmentEnd: [UUID: UUID]

    /// - Parameters:
    ///   - keepVisible: never folded (e.g. the current head).
    ///   - expanded: visible run ends whose folded run should be shown.
    public init(_ full: TreeIndex, keepVisible: Set<UUID> = [], expanded: Set<UUID> = []) {
        func isStructural(_ id: UUID) -> Bool {
            guard let parent = full.parent(of: id) else { return true }       // root
            if full.children(of: id).count != 1 { return true }               // leaf or fork
            if full.children(of: parent).count > 1 { return true }            // first node of a branch
            return keepVisible.contains(id)
        }

        var visible = Set(full.nodes.keys.filter(isStructural))
        var hiddenCounts: [UUID: Int] = [:]
        var segmentEnd: [UUID: UUID] = [:]

        // Walk up from every visible node to its visible ancestor, collecting the run in between.
        for id in visible {
            var run: [UUID] = []
            var current = full.parent(of: id)
            while let node = current, !visible.contains(node) {
                run.append(node)
                current = full.parent(of: node)
            }
            guard !run.isEmpty else { continue }
            // A single node isn't worth a badge: a badge takes more room than the node it hides.
            if expanded.contains(id) || run.count < 2 {
                // Expanded (or one-node) runs stay visible; recorded below.
                for node in run { segmentEnd[node] = nil }
            } else {
                hiddenCounts[id] = run.count
                for node in run { segmentEnd[node] = id }
            }
        }
        visible.formUnion(full.nodes.keys.filter { segmentEnd[$0] == nil })

        var infos: [TreeNodeInfo] = []
        for id in visible {
            guard let info = full.nodes[id] else { continue }
            var parent = full.parent(of: id)
            while let node = parent, !visible.contains(node) { parent = full.parent(of: node) }
            infos.append(TreeNodeInfo(id: id, parentID: parent, createdAt: info.createdAt))
        }
        self.index = TreeIndex(infos)
        self.hiddenCounts = hiddenCounts
        self.segmentEnd = segmentEnd
    }

    /// The node to show for `id`: itself if visible, else the end of the run it is folded into.
    public func anchor(for id: UUID) -> UUID? {
        index.contains(id) ? id : segmentEnd[id]
    }
}
