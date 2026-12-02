import Foundation
import Testing
@testable import InkstoneKit

/// Builds a tree from (name, parentName) pairs; creation order follows array order.
private func makeTree(_ spec: [(String, String?)], selected: [String: String] = [:]) -> (TreeIndex, [String: UUID]) {
    var ids: [String: UUID] = [:]
    for (name, _) in spec { ids[name] = UUID() }
    let base = Date(timeIntervalSince1970: 1_000)
    let infos = spec.enumerated().map { offset, item in
        TreeNodeInfo(
            id: ids[item.0]!,
            parentID: item.1.flatMap { ids[$0] },
            createdAt: base.addingTimeInterval(Double(offset)),
            selectedChildID: selected[item.0].flatMap { ids[$0] }
        )
    }
    return (TreeIndex(infos), ids)
}

@Suite struct TreeIndexTests {
    //   u1 ─ a1 ─ u2 ─ a2
    //      │         └ a2b
    //      └ a1b ─ u3
    let spec: [(String, String?)] = [
        ("u1", nil), ("a1", "u1"), ("u2", "a1"), ("a2", "u2"),
        ("a1b", "u1"), ("u3", "a1b"), ("a2b", "u2"),
    ]

    @Test func pathAndSiblings() {
        let (tree, id) = makeTree(spec)
        #expect(tree.path(to: id["a2"]!) == [id["u1"]!, id["a1"]!, id["u2"]!, id["a2"]!])
        #expect(tree.siblings(of: id["a1"]!) == [id["a1"]!, id["a1b"]!])
        #expect(tree.siblings(of: id["a2b"]!) == [id["a2"]!, id["a2b"]!])
        #expect(tree.roots == [id["u1"]!])
        #expect(tree.depth(of: id["a2"]!) == 3)
    }

    @Test func leafFollowsNewestChildByDefault() {
        let (tree, id) = makeTree(spec)
        #expect(tree.leaf(from: id["u1"]!) == id["u3"]!)
        #expect(tree.leaf(from: id["a1"]!) == id["a2b"]!)
        #expect(tree.defaultLeaf() == id["u3"]!)
    }

    @Test func leafHonoursRememberedSelection() {
        let (tree, id) = makeTree(spec, selected: ["u1": "a1", "u2": "a2"])
        #expect(tree.leaf(from: id["u1"]!) == id["a2"]!)
    }

    @Test func descendantsAndForkPoint() {
        let (tree, id) = makeTree(spec)
        #expect(Set(tree.descendants(of: id["a1"]!)) == [id["u2"]!, id["a2"]!, id["a2b"]!])
        #expect(tree.forkPoint(of: id["a2"]!) == id["u2"]!)
        #expect(tree.forkPoint(of: id["u3"]!) == id["u1"]!)
        #expect(tree.forkPoint(of: id["u1"]!) == nil)
    }

    @Test func orphansBecomeRoots() {
        let orphan = TreeNodeInfo(id: UUID(), parentID: UUID(), createdAt: .now)
        let tree = TreeIndex([orphan])
        #expect(tree.roots == [orphan.id])
        #expect(tree.path(to: orphan.id) == [orphan.id])
    }

    @Test func layoutCentresParents() {
        let (tree, id) = makeTree(spec)
        let layout = TreeLayout(tree)
        #expect(layout.columnCount == 3)
        #expect(layout.rowCount == 4)
        #expect(layout.positions[id["a2"]!] == TreePosition(column: 0, row: 3))
        #expect(layout.positions[id["a2b"]!] == TreePosition(column: 1, row: 3))
        #expect(layout.positions[id["u2"]!] == TreePosition(column: 0.5, row: 2))
        #expect(layout.positions[id["u3"]!] == TreePosition(column: 2, row: 2))
        #expect(layout.positions[id["u1"]!] == TreePosition(column: 1.25, row: 0))
    }

    @Test func layoutHandlesDeepChains() {
        var infos: [TreeNodeInfo] = []
        var parent: UUID?
        for i in 0..<5_000 {
            let node = TreeNodeInfo(id: UUID(), parentID: parent, createdAt: Date(timeIntervalSince1970: Double(i)))
            infos.append(node)
            parent = node.id
        }
        let layout = TreeLayout(TreeIndex(infos))
        #expect(layout.rowCount == 5_000)
        #expect(layout.columnCount == 1)
    }
}

@Suite struct TranscriptTests {
    @Test func normalizeMergesAndDropsEmpty() {
        let input: [ChatMessage] = [
            .init(role: .assistant, text: "stray"),
            .init(role: .user, text: "a"),
            .init(role: .assistant, text: "  "),
            .init(role: .user, text: "b"),
            .init(role: .assistant, text: "c"),
        ]
        #expect(TranscriptNormalizer.normalize(input) == [
            .init(role: .user, text: "a\n\nb"),
            .init(role: .assistant, text: "c"),
        ])
    }

    @Test func localTitle() {
        #expect(Prompts.localTitle(from: "\n") == "新对话")
        #expect(Prompts.localTitle(from: "写一个雨夜开头\n第二行") == "写一个雨夜开头")
    }
}
