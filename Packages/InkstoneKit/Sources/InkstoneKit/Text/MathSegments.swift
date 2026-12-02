import Foundation

/// Splits a run of text into plain text and inline math: `$…$`, `\(…\)`, and `$$…$$` mid-line.
/// Dollar signs follow pandoc's rule so prices aren't mistaken for math: the opening `$` must be
/// followed by a non-space, the closing one preceded by a non-space and not followed by a digit.
/// Anything unclosed (e.g. while streaming) stays text.
public enum MathSegments {
    public enum Segment: Equatable, Sendable {
        case text(String)
        case math(String, display: Bool)
    }

    public static func split(_ text: String) -> [Segment] {
        guard text.contains("$") || text.contains("\\(") else { return [.text(text)] }
        let chars = Array(text)
        var segments: [Segment] = []
        var plain = ""
        var i = 0

        func flushPlain() {
            if !plain.isEmpty { segments.append(.text(plain)) }
            plain = ""
        }
        func find(_ needle: [Character], from start: Int) -> Int? {
            guard needle.count <= chars.count else { return nil }
            var j = start
            while j + needle.count <= chars.count {
                if chars[j] == "\\", needle != ["\\", ")"] { j += 2; continue }
                if Array(chars[j..<j + needle.count]) == needle { return j }
                j += 1
            }
            return nil
        }

        while i < chars.count {
            let c = chars[i]
            // Inline code: copy through untouched.
            if c == "`", let end = chars[(i + 1)...].firstIndex(of: "`") {
                plain.append(contentsOf: chars[i...end])
                i = end + 1
                continue
            }
            if c == "\\", i + 1 < chars.count {
                if chars[i + 1] == "(", let end = find(["\\", ")"], from: i + 2), end > i + 2 {
                    flushPlain()
                    segments.append(.math(String(chars[(i + 2)..<end]).trimmingCharacters(in: .whitespaces), display: false))
                    i = end + 2
                    continue
                }
                // Other escapes (\$ included) stay as written for InlineMarkup.
                plain.append(c)
                plain.append(chars[i + 1])
                i += 2
                continue
            }
            if c == "$" {
                if i + 1 < chars.count, chars[i + 1] == "$" {
                    if let end = find(["$", "$"], from: i + 2), end > i + 2 {
                        flushPlain()
                        segments.append(.math(String(chars[(i + 2)..<end]).trimmingCharacters(in: .whitespaces), display: true))
                        i = end + 2
                        continue
                    }
                } else if i + 1 < chars.count, !chars[i + 1].isWhitespace, let end = closingDollar(chars, from: i + 1) {
                    flushPlain()
                    segments.append(.math(String(chars[(i + 1)..<end]), display: false))
                    i = end + 1
                    continue
                }
            }
            plain.append(c)
            i += 1
        }
        flushPlain()
        return segments
    }

    private static func closingDollar(_ chars: [Character], from start: Int) -> Int? {
        var j = start
        while j < chars.count {
            let c = chars[j]
            if c == "\\" { j += 2; continue }
            if c == "\n" { return nil }
            if c == "$" {
                let before = chars[j - 1]
                let after = j + 1 < chars.count ? chars[j + 1] : " "
                if j > start, !before.isWhitespace, !after.isNumber { return j }
                return nil
            }
            j += 1
        }
        return nil
    }
}
