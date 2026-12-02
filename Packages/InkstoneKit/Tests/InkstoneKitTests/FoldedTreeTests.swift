import Foundation
import Testing
@testable import InkstoneKit

@Suite struct FoldedTreeTests {
    /// r → a → b → c → d (fork) → e1 → f1
    ///                          └→ e2
    private func sample() -> (TreeIndex, [String: UUID]) {
        let names = ["r", "a", "b", "c", "d", "e1", "f1", "e2"]
        let parents: [String: String] = ["a": "r", "b": "a", "c": "b", "d": "c", "e1": "d", "f1": "e1", "e2": "d"]
        var ids: [String: UUID] = [:]
        for name in names { ids[name] = UUID() }
        let infos = names.enumerated().map { offset, name in
            TreeNodeInfo(id: ids[name]!, parentID: parents[name].flatMap { ids[$0] },
                         createdAt: Date(timeIntervalSince1970: Double(offset)))
        }
        return (TreeIndex(infos), ids)
    }

    @Test func foldsStraightRuns() {
        let (tree, id) = sample()
        let folded = FoldedTree(tree)
        // Visible: root, fork d, branch starts e1/e2, leaf f1, leaf e2.
        #expect(Set(folded.index.nodes.keys) == [id["r"]!, id["d"]!, id["e1"]!, id["f1"]!, id["e2"]!])
        #expect(folded.index.parent(of: id["d"]!) == id["r"]!)
        #expect(folded.hiddenCounts[id["d"]!] == 3)             // a, b, c
        #expect(folded.segmentEnd[id["b"]!] == id["d"]!)
        #expect(folded.anchor(for: id["a"]!) == id["d"]!)
        #expect(folded.anchor(for: id["r"]!) == id["r"]!)
        #expect(folded.hiddenCounts[id["f1"]!] == nil)
    }

    @Test func keepVisibleSplitsARun() {
        let (tree, id) = sample()
        // Keeping b splits a-b-c into one-node runs, which are not worth folding.
        let folded = FoldedTree(tree, keepVisible: [id["b"]!])
        #expect(folded.index.nodes.count == 8)
        #expect(folded.hiddenCounts.isEmpty)
        #expect(folded.index.parent(of: id["d"]!) == id["c"]!)
    }

    @Test func singleNodeRunsAreNotFolded() {
        // r → a → b (fork) → c1, c2 : the run is just "a".
        let ids = (0..<5).map { _ in UUID() }
        let parents = [nil, 0, 1, 2, 2]
        let infos = ids.indices.map { i in
            TreeNodeInfo(id: ids[i], parentID: parents[i].map { ids[$0] }, createdAt: Date(timeIntervalSince1970: Double(i)))
        }
        let folded = FoldedTree(TreeIndex(infos))
        #expect(folded.index.contains(ids[1]))
        #expect(folded.hiddenCounts.isEmpty)
    }

    @Test func expandedRunIsShown() {
        let (tree, id) = sample()
        let folded = FoldedTree(tree, expanded: [id["d"]!])
        #expect(folded.index.nodes.count == 8)
        #expect(folded.hiddenCounts.isEmpty)
        #expect(folded.index.parent(of: id["d"]!) == id["c"]!)
    }

    @Test func layoutStillOldestTopLeft() {
        let (tree, id) = sample()
        let layout = TreeLayout(FoldedTree(tree).index)
        let e1 = layout.positions[id["e1"]!]!, e2 = layout.positions[id["e2"]!]!
        #expect(e1.column < e2.column)                           // older sibling on the left
        #expect(layout.positions[id["r"]!]!.row == 0)
        #expect(layout.positions[id["d"]!]!.row == 1)            // folded run takes no rows
    }
}
