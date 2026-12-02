import Foundation

public enum TableAlignment: Equatable, Sendable {
    case leading, center, trailing
}

public enum ListMarker: Equatable, Sendable {
    case bullet
    case number(Int)
}

/// Block-level structure of a reply. Inline styling inside each block is handled by `InlineMarkup`.
public enum MarkdownBlock: Equatable, Sendable {
    case paragraph(String)
    case heading(level: Int, text: String)
    case listItem(marker: ListMarker, indent: Int, text: String)
    case quote(String)
    case rule
    /// `closed == false` while a fenced block is still streaming.
    case code(language: String, text: String, closed: Bool)
    /// Display math (`$$ … $$` or `\[ … \]`). `closed == false` while still streaming.
    case math(String, closed: Bool)
    case table(header: [String], alignments: [TableAlignment], rows: [[String]])
}

/// A small, forgiving block parser meant to be re-run on every streaming update: any prefix of a
/// reply parses to something sensible (an unterminated fence is a code block, a half-typed marker is
/// plain text).
public enum MarkdownBlocks {
    public static func parse(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var quote: [String] = []
        var code: (language: String, lines: [String])?
        /// Open display-math block: its lines so far and the closing delimiter.
        var math: (lines: [String], close: String)?

        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
            paragraph.removeAll()
        }
        func flushQuote() {
            if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))) }
            quote.removeAll()
        }
        func flush() {
            flushParagraph()
            flushQuote()
        }

        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if var open = math {
                if trimmed.hasSuffix(open.close) {
                    open.lines.append(String(trimmed.dropLast(open.close.count)))
                    blocks.append(.math(Self.joinMath(open.lines), closed: true))
                    math = nil
                } else {
                    open.lines.append(line)
                    math = open
                }
                continue
            }

            if var open = code {
                if trimmed.hasPrefix("```") {
                    blocks.append(.code(language: open.language, text: open.lines.joined(separator: "\n"), closed: true))
                    code = nil
                } else {
                    open.lines.append(line)
                    code = open
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flush()
                code = (String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces), [])
                continue
            }
            if trimmed.isEmpty {
                flush()
                continue
            }
            if let (open, close) = [("$$", "$$"), ("\\[", "\\]")].first(where: { trimmed.hasPrefix($0.0) }) {
                let rest = String(trimmed.dropFirst(open.count))
                // "$$x$$ and more" on one line is inline; only a line that is all math is a block.
                if rest.hasSuffix(close), case let body = String(rest.dropLast(close.count)), !body.contains(close) {
                    flush()
                    blocks.append(.math(body.trimmingCharacters(in: .whitespaces), closed: true))
                    continue
                }
                if !rest.contains(close) {
                    flush()
                    math = ([rest], close)
                    continue
                }
            }
            if trimmed.contains("|"), index < lines.count, let alignments = Self.delimiterRow(lines[index]),
               Self.cells(trimmed).count == alignments.count {
                flush()
                let header = Self.cells(trimmed)
                index += 1
                var rows: [[String]] = []
                while index < lines.count {
                    let row = lines[index].trimmingCharacters(in: .whitespaces)
                    guard !row.isEmpty, row.contains("|") else { break }
                    var cells = Self.cells(row)
                    cells = Array(cells.prefix(header.count)) + Array(repeating: "", count: max(0, header.count - cells.count))
                    rows.append(cells)
                    index += 1
                }
                blocks.append(.table(header: header, alignments: alignments, rows: rows))
                continue
            }
            if let heading = heading(trimmed) {
                flush()
                blocks.append(.heading(level: heading.level, text: heading.text))
                continue
            }
            if isRule(trimmed) {
                flush()
                blocks.append(.rule)
                continue
            }
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var content = trimmed.dropFirst()
                if content.hasPrefix(" ") { content = content.dropFirst() }
                quote.append(String(content))
                continue
            }
            if let item = listItem(line) {
                flush()
                blocks.append(.listItem(marker: item.marker, indent: item.indent, text: item.text))
                continue
            }
            flushQuote()
            paragraph.append(line)
        }

        flush()
        if let open = math {
            blocks.append(.math(Self.joinMath(open.lines), closed: false))
        }
        if let open = code {
            blocks.append(.code(language: open.language, text: open.lines.joined(separator: "\n"), closed: false))
        }
        return blocks
    }

    private static func joinMath(_ lines: [String]) -> String {
        lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits a table row into cells: outer pipes optional, `\|` is a literal pipe, and pipes inside
    /// `code` or `$math$` don't split.
    static func cells(_ row: String) -> [String] {
        var line = row.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("|") { line.removeFirst() }
        if line.hasSuffix("|"), !line.hasSuffix("\\|") { line.removeLast() }
        var cells: [String] = []
        var current = ""
        var inCode = false, inMath = false
        var characters = line.makeIterator()
        while let character = characters.next() {
            switch character {
            case "\\":
                if let next = characters.next() {
                    if next == "|" { current.append("|") } else { current.append(character); current.append(next) }
                } else {
                    current.append(character)
                }
            case "`": inCode.toggle(); current.append(character)
            case "$" where !inCode: inMath.toggle(); current.append(character)
            case "|" where !inCode && !inMath:
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            default: current.append(character)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    /// `| --- | :-: | --: |` → alignments; nil if the line isn't a delimiter row.
    static func delimiterRow(_ line: String) -> [TableAlignment]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") else { return nil }
        var alignments: [TableAlignment] = []
        for cell in cells(trimmed) {
            guard !cell.isEmpty, cell.allSatisfy({ "-:".contains($0) }), cell.contains("-") else { return nil }
            switch (cell.hasPrefix(":"), cell.hasSuffix(":")) {
            case (true, true): alignments.append(.center)
            case (false, true): alignments.append(.trailing)
            default: alignments.append(.leading)
            }
        }
        // A lone "---" is a rule, not a table.
        return trimmed.contains("|") || alignments.count > 1 ? alignments : nil
    }

    private static func heading(_ line: String) -> (level: Int, text: String)? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        // Allow closing hashes ("## Title ##").
        let cleaned = text.hasSuffix("#") ? String(text.reversed().drop { $0 == "#" }.reversed()).trimmingCharacters(in: .whitespaces) : text
        return (hashes, cleaned)
    }

    private static func isRule(_ line: String) -> Bool {
        let marks = line.filter { !$0.isWhitespace }
        guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else { return false }
        return marks.allSatisfy { $0 == first }
    }

    private static func listItem(_ line: String) -> (marker: ListMarker, indent: Int, text: String)? {
        let leading = line.prefix { $0 == " " || $0 == "\t" }
        let indentWidth = leading.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let body = line.dropFirst(leading.count)

        if let first = body.first, "-*+".contains(first), body.dropFirst().first == " " {
            let text = body.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            return (.bullet, indentWidth / 2, text)
        }
        let digits = body.prefix { $0.isASCII && $0.isNumber }
        if (1...3).contains(digits.count) {
            let after = body.dropFirst(digits.count)
            if let delimiter = after.first, delimiter == "." || delimiter == ")", after.dropFirst().first == " " {
                let text = after.dropFirst(2).trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty, let number = Int(digits) else { return nil }
                return (.number(number), indentWidth / 2, text)
            }
        }
        return nil
    }
}
