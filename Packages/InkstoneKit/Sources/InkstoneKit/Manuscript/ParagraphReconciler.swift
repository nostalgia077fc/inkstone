import Foundation

/// Carries paragraph identities and sources across an edit, given only the text before and after.
///
/// The editor hands back plain text (one paragraph per line). Matching, in order:
/// 1. unchanged paragraphs, by the longest common subsequence of lines (keeps duplicates in order);
/// 2. paragraphs moved elsewhere unchanged, by exact text anywhere;
/// 3. paragraphs edited in place: within each gap between the matches above, an order-preserving alignment by
///    character-bigram similarity;
/// 4. pieces of a split paragraph: a remaining new line mostly made of one old sourced paragraph's text inherits that
///    source (with a new id).
/// Everything else is new, author-written text. A paragraph keeps at most one source: merging two collected
/// paragraphs keeps the source of the one it resembles more.
public enum ParagraphReconciler {
    /// Minimum similarity for an edited paragraph to keep its identity.
    public static let editThreshold = 0.5
    /// Minimum share of a new line's bigrams found in an old paragraph for the line to inherit that source.
    public static let splitThreshold = 0.6

    public static func reconcile(_ old: [ManuscriptParagraph], editedText: String) -> [ManuscriptParagraph] {
        reconcile(old, newLines: ManuscriptBody.splitParagraphs(editedText))
    }

    public static func reconcile(_ old: [ManuscriptParagraph], newLines: [String]) -> [ManuscriptParagraph] {
        var match = [Int?](repeating: nil, count: newLines.count)  // new index -> old index
        var oldUsed = [Bool](repeating: false, count: old.count)

        // 1. Unchanged, in order.
        let anchors = longestCommonSubsequence(old.map(\.text), newLines)
        for (o, n) in anchors {
            match[n] = o
            oldUsed[o] = true
        }

        // 2. Moved unchanged.
        var unusedByText: [String: [Int]] = [:]
        for (o, paragraph) in old.enumerated() where !oldUsed[o] {
            unusedByText[paragraph.text, default: []].append(o)
        }
        for n in newLines.indices where match[n] == nil {
            if var candidates = unusedByText[newLines[n]], !candidates.isEmpty {
                let o = candidates.removeFirst()
                unusedByText[newLines[n]] = candidates
                match[n] = o
                oldUsed[o] = true
            }
        }

        // 3. Edited in place, gap by gap between the in-order anchors.
        let bounds = [(-1, -1)] + anchors + [(old.count, newLines.count)]
        for (lower, upper) in zip(bounds, bounds.dropFirst()) {
            let oldGap = ((lower.0 + 1)..<upper.0).filter { !oldUsed[$0] }
            let newGap = ((lower.1 + 1)..<upper.1).filter { match[$0] == nil }
            for (o, n) in alignBySimilarity(oldGap.map { old[$0].text }, newGap.map { newLines[$0] }) {
                match[newGap[n]] = oldGap[o]
                oldUsed[oldGap[o]] = true
            }
        }

        // 4. Pieces split off a sourced paragraph.
        let oldBigrams = old.map { bigrams($0.text) }
        var result: [ManuscriptParagraph] = []
        result.reserveCapacity(newLines.count)
        for (n, line) in newLines.enumerated() {
            if let o = match[n] {
                var paragraph = old[o]
                paragraph.text = line
                result.append(paragraph)
                continue
            }
            let lineBigrams = bigrams(line)
            var best: (index: Int, share: Double)?
            for (o, paragraph) in old.enumerated() where paragraph.source != nil {
                let share = containment(lineBigrams, in: oldBigrams[o])
                if share >= splitThreshold, share > (best?.share ?? 0) { best = (o, share) }
            }
            result.append(ManuscriptParagraph(text: line, source: best.flatMap { old[$0.index].source }))
        }
        return result
    }

    // MARK: Matching helpers

    /// Index pairs (old, new) of a longest common subsequence of equal strings.
    static func longestCommonSubsequence(_ a: [String], _ b: [String]) -> [(Int, Int)] {
        // Trim the common prefix and suffix first: most edits touch a few paragraphs of a long chapter.
        var start = 0
        while start < a.count, start < b.count, a[start] == b[start] { start += 1 }
        var endA = a.count, endB = b.count
        while endA > start, endB > start, a[endA - 1] == b[endB - 1] { endA -= 1; endB -= 1 }

        var pairs = (0..<start).map { ($0, $0) }
        let m = endA - start, n = endB - start
        if m > 0, n > 0 {
            var table = [[Int]](repeating: [Int](repeating: 0, count: n + 1), count: m + 1)
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    table[i][j] = a[start + i] == b[start + j]
                        ? table[i + 1][j + 1] + 1
                        : max(table[i + 1][j], table[i][j + 1])
                }
            }
            var i = 0, j = 0
            while i < m, j < n {
                if a[start + i] == b[start + j] {
                    pairs.append((start + i, start + j)); i += 1; j += 1
                } else if table[i + 1][j] >= table[i][j + 1] {
                    i += 1
                } else {
                    j += 1
                }
            }
        }
        pairs += (0..<(a.count - endA)).map { (endA + $0, endB + $0) }
        return pairs
    }

    /// Order-preserving pairs (old, new) maximising total similarity, counting only pairs at or above the threshold.
    static func alignBySimilarity(_ a: [String], _ b: [String]) -> [(Int, Int)] {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        let aGrams = a.map(bigrams), bGrams = b.map(bigrams)
        let m = a.count, n = b.count
        var score = [[Double]](repeating: [Double](repeating: 0, count: n + 1), count: m + 1)
        var similar = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        for i in 0..<m { for j in 0..<n { similar[i][j] = dice(aGrams[i], bGrams[j]) } }
        for i in stride(from: m - 1, through: 0, by: -1) {
            for j in stride(from: n - 1, through: 0, by: -1) {
                let pair = similar[i][j] >= editThreshold ? score[i + 1][j + 1] + similar[i][j] : -1
                score[i][j] = max(pair, score[i + 1][j], score[i][j + 1])
            }
        }
        var pairs: [(Int, Int)] = []
        var i = 0, j = 0
        while i < m, j < n {
            if similar[i][j] >= editThreshold, score[i][j] == score[i + 1][j + 1] + similar[i][j] {
                pairs.append((i, j)); i += 1; j += 1
            } else if score[i][j] == score[i + 1][j] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }

    /// Character bigrams with counts. A one-character string counts as one "bigram" of itself.
    static func bigrams(_ text: String) -> [String: Int] {
        let characters = Array(text)
        guard characters.count > 1 else { return characters.isEmpty ? [:] : [String(characters): 1] }
        var counts: [String: Int] = [:]
        for index in 0..<(characters.count - 1) {
            counts[String(characters[index...index + 1]), default: 0] += 1
        }
        return counts
    }

    static func dice(_ a: [String: Int], _ b: [String: Int]) -> Double {
        let total = a.values.reduce(0, +) + b.values.reduce(0, +)
        guard total > 0 else { return 1 }
        return 2 * Double(overlap(a, b)) / Double(total)
    }

    /// Share of `part`'s bigrams that also occur in `whole`.
    static func containment(_ part: [String: Int], in whole: [String: Int]) -> Double {
        let size = part.values.reduce(0, +)
        guard size > 0 else { return 0 }
        return Double(overlap(part, whole)) / Double(size)
    }

    private static func overlap(_ a: [String: Int], _ b: [String: Int]) -> Int {
        a.reduce(0) { sum, entry in sum + min(entry.value, b[entry.key] ?? 0) }
    }
}
