import Foundation

/// Grid position of a node in the branch map: `column` may be fractional (parents centre over children).
public struct TreePosition: Sendable, Equatable {
    public var column: Double
    public var row: Int
}

public struct TreeLayout: Sendable {
    public private(set) var positions: [UUID: TreePosition] = [:]
    public private(set) var columnCount: Int = 0
    public private(set) var rowCount: Int = 0

    /// Classic tidy layout: each leaf takes the next column, parents centre over their children,
    /// rows are depth. Roots are laid out side by side.
    public init(_ index: TreeIndex) {
        var nextColumn = 0.0
        var maxRow = -1

        // Iterative post-order traversal so very deep conversations can't overflow the stack.
        enum Step { case enter(UUID, Int), exit(UUID, Int) }
        var stack: [Step] = index.roots.reversed().map { .enter($0, 0) }
        while let step = stack.popLast() {
            switch step {
            case let .enter(id, row):
                maxRow = max(maxRow, row)
                let kids = index.children(of: id)
                if kids.isEmpty {
                    positions[id] = TreePosition(column: nextColumn, row: row)
                    nextColumn += 1
                } else {
                    stack.append(.exit(id, row))
                    for kid in kids.reversed() { stack.append(.enter(kid, row + 1)) }
                }
            case let .exit(id, row):
                let kids = index.children(of: id)
                let first = positions[kids.first!]!.column
                let last = positions[kids.last!]!.column
                positions[id] = TreePosition(column: (first + last) / 2, row: row)
            }
        }
        columnCount = Int(nextColumn)
        rowCount = maxRow + 1
    }
}
