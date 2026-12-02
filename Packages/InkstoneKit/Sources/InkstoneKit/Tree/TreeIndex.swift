import Foundation

public struct TreeNodeInfo: Sendable, Hashable {
    public var id: UUID
    public var parentID: UUID?
    public var createdAt: Date
    /// The child the user last had selected under this node, if any.
    public var selectedChildID: UUID?

    public init(id: UUID, parentID: UUID?, createdAt: Date, selectedChildID: UUID? = nil) {
        self.id = id
        self.parentID = parentID
        self.createdAt = createdAt
        self.selectedChildID = selectedChildID
    }
}

/// Read-only index over a conversation tree. Multiple roots are allowed (editing the first message forks at the root).
public struct TreeIndex: Sendable {
    public private(set) var nodes: [UUID: TreeNodeInfo] = [:]
    private var childrenByParent: [UUID?: [UUID]] = [:]

    public init(_ infos: [TreeNodeInfo]) {
        for info in infos { nodes[info.id] = info }
        var grouped: [UUID?: [TreeNodeInfo]] = [:]
        for info in infos {
            // Orphans (parent missing, e.g. a sync gap) are treated as roots.
            let parent = info.parentID.flatMap { nodes[$0] != nil ? $0 : nil }
            grouped[parent, default: []].append(info)
        }
        for (parent, children) in grouped {
            childrenByParent[parent] = children
                .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
                .map(\.id)
        }
    }

    public var isEmpty: Bool { nodes.isEmpty }
    public var roots: [UUID] { childrenByParent[nil] ?? [] }

    public func contains(_ id: UUID) -> Bool { nodes[id] != nil }

    public func parent(of id: UUID) -> UUID? {
        guard let parent = nodes[id]?.parentID, nodes[parent] != nil else { return nil }
        return parent
    }

    public func children(of id: UUID?) -> [UUID] {
        childrenByParent[id] ?? []
    }

    /// Siblings including the node itself, in creation order.
    public func siblings(of id: UUID) -> [UUID] {
        guard contains(id) else { return [] }
        return children(of: parent(of: id))
    }

    /// Root-to-node path, inclusive.
    public func path(to id: UUID) -> [UUID] {
        var path: [UUID] = []
        var current: UUID? = contains(id) ? id : nil
        var guardCount = 0
        while let node = current, guardCount <= nodes.count {
            path.append(node)
            current = parent(of: node)
            guardCount += 1
        }
        return path.reversed()
    }

    public func depth(of id: UUID) -> Int { max(path(to: id).count - 1, 0) }

    /// Follows remembered selections (falling back to the newest child) down to a leaf.
    public func leaf(from id: UUID) -> UUID {
        var current = id
        var visited: Set<UUID> = [id]
        while true {
            let kids = children(of: current)
            guard !kids.isEmpty else { return current }
            let preferred = nodes[current]?.selectedChildID
            let next = preferred.flatMap { kids.contains($0) ? $0 : nil } ?? kids.last!
            guard visited.insert(next).inserted else { return current }
            current = next
        }
    }

    /// The default head when a conversation has no stored head.
    public func defaultLeaf() -> UUID? {
        roots.last.map { leaf(from: $0) }
    }

    /// All descendants (excluding the node itself), breadth-first.
    public func descendants(of id: UUID) -> [UUID] {
        var result: [UUID] = []
        var queue = children(of: id)
        while !queue.isEmpty {
            let next = queue.removeFirst()
            result.append(next)
            queue.append(contentsOf: children(of: next))
        }
        return result
    }

    public var leaves: [UUID] {
        nodes.keys.filter { children(of: $0).isEmpty }
    }

    /// Nearest ancestor (inclusive) that has more than one child, or is a root among several roots.
    public func forkPoint(of id: UUID) -> UUID? {
        for node in path(to: id).reversed().dropFirst() where children(of: node).count > 1 {
            return node
        }
        return nil
    }
}
