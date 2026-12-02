import Foundation

/// The only formatting Inkstone supports: bold, italic, underline.
public struct InlineStyle: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let bold = InlineStyle(rawValue: 1)
    public static let italic = InlineStyle(rawValue: 2)
    public static let underline = InlineStyle(rawValue: 4)
}

public struct StyledRun: Equatable, Sendable {
    public var text: String
    public var style: InlineStyle

    public init(_ text: String, _ style: InlineStyle = []) {
        self.text = text
        self.style = style
    }
}

/// Converts between message text and styled runs.
///
/// Storage format (what the model sees): `**bold**`, `*italic*`, `<u>underline</u>`, with `\` escaping
/// literal `*`, `\` and `<`. Markers never span lines. Anything that doesn't pair up stays literal, so
/// arbitrary model output (bullets like `* item`, stray asterisks) round-trips unchanged.
public enum InlineMarkup {

    // MARK: Parsing

    public static func parse(_ source: String) -> [StyledRun] {
        var output: [(Character, InlineStyle)] = []
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in lines.enumerated() {
            if index > 0 { output.append(("\n", [])) }
            output += parseLine(Array(line))
        }
        return merge(output)
    }

    private enum Token {
        case char(Character)
        case stars(Int)
        case underlineOpen
        case underlineClose
    }

    private enum Part: Hashable { case bold, italic, underline }

    private struct Override: Hashable {
        let token: Int
        let part: Part
    }

    /// Tokens with their source position and width (so flanking can look at the real neighbours).
    private static func tokenize(_ chars: [Character]) -> [(token: Token, start: Int, width: Int)] {
        var tokens: [(token: Token, start: Int, width: Int)] = []
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count, ["*", "\\", "<"].contains(chars[i + 1]) {
                tokens.append((.char(chars[i + 1]), i, 2))
                i += 2
            } else if c == "*" {
                var j = i
                while j < chars.count, chars[j] == "*" { j += 1 }
                tokens.append((.stars(j - i), i, j - i))
                i = j
            } else if c == "<", hasPrefix(chars, at: i, "<u>") {
                tokens.append((.underlineOpen, i, 3))
                i += 3
            } else if c == "<", hasPrefix(chars, at: i, "</u>") {
                tokens.append((.underlineClose, i, 4))
                i += 4
            } else {
                tokens.append((.char(c), i, 1))
                i += 1
            }
        }
        return tokens
    }

    private static func hasPrefix(_ chars: [Character], at index: Int, _ prefix: String) -> Bool {
        let p = Array(prefix)
        guard index + p.count <= chars.count else { return false }
        return Array(chars[index..<index + p.count]) == p
    }

    private static func literal(_ token: Token) -> [Character] {
        switch token {
        case let .char(c): [c]
        case let .stars(n): Array(repeating: "*", count: n)
        case .underlineOpen: Array("<u>")
        case .underlineClose: Array("</u>")
        }
    }

    private static func parseLine(_ chars: [Character]) -> [(Character, InlineStyle)] {
        let positioned = tokenize(chars)
        let tokens = positioned.map(\.token)
        // Flanking looks at the neighbouring source characters: an opener must be followed by
        // non-space, a closer preceded by non-space.
        let neighbours: [(prev: Character?, next: Character?)] = positioned.map { item in
            (item.start > 0 ? chars[item.start - 1] : nil,
             item.start + item.width < chars.count ? chars[item.start + item.width] : nil)
        }

        var overrides: Set<Override> = []
        for _ in 0...tokens.count {
            var out: [(Character, InlineStyle)] = []
            var style: InlineStyle = []
            var openBold: Int?, openItalic: Int?, openUnderline: Int?

            for (index, token) in tokens.enumerated() {
                let (prev, next) = neighbours[index]
                let canOpen = next.map { !$0.isWhitespace } ?? false
                let canClose = prev.map { !$0.isWhitespace } ?? false
                switch token {
                case let .char(c):
                    out.append((c, style))
                case let .stars(n) where n <= 3:
                    var used = 0
                    if n >= 2 {
                        if openBold != nil, canClose {
                            style.remove(.bold); openBold = nil; used += 2
                        } else if openBold == nil, canOpen, !overrides.contains(Override(token: index, part: .bold)) {
                            style.insert(.bold); openBold = index; used += 2
                        }
                    }
                    if n == 1 || n == 3 {
                        if openItalic != nil, canClose {
                            style.remove(.italic); openItalic = nil; used += 1
                        } else if openItalic == nil, canOpen, !overrides.contains(Override(token: index, part: .italic)) {
                            style.insert(.italic); openItalic = index; used += 1
                        }
                    }
                    out += Array(repeating: ("*", style), count: n - used)
                case .stars:
                    out += literal(token).map { ($0, style) }
                case .underlineOpen:
                    if openUnderline == nil, !overrides.contains(Override(token: index, part: .underline)) {
                        style.insert(.underline); openUnderline = index
                    } else {
                        out += literal(token).map { ($0, style) }
                    }
                case .underlineClose:
                    if openUnderline != nil {
                        style.remove(.underline); openUnderline = nil
                    } else {
                        out += literal(token).map { ($0, style) }
                    }
                }
            }

            // Anything still open at the end of the line was never a marker: make it literal and re-run.
            var changed = false
            if let i = openBold { changed = overrides.insert(Override(token: i, part: .bold)).inserted || changed }
            if let i = openItalic { changed = overrides.insert(Override(token: i, part: .italic)).inserted || changed }
            if let i = openUnderline { changed = overrides.insert(Override(token: i, part: .underline)).inserted || changed }
            if !changed { return out }
        }
        return chars.map { ($0, []) }
    }

    // MARK: Serializing

    /// Bold/italic don't apply to whitespace and no style crosses a line break (markers are per line).
    public static func normalize(_ runs: [StyledRun]) -> [StyledRun] {
        var chars: [(Character, InlineStyle)] = []
        for run in runs {
            for c in run.text {
                var style = run.style
                if c == "\n" { style = [] } else if c.isWhitespace { style.remove([.bold, .italic]) }
                chars.append((c, style))
            }
        }
        return merge(chars)
    }

    public static func serialize(_ runs: [StyledRun]) -> String {
        var out = ""
        var current: InlineStyle = []
        for run in normalize(runs) {
            let target = run.style
            // Close innermost first: italic, bold, then underline.
            var closes = ""
            if current.contains(.italic), !target.contains(.italic) { closes += "*" }
            if current.contains(.bold), !target.contains(.bold) { closes += "**" }
            out += closes
            if current.contains(.underline), !target.contains(.underline) { out += "</u>" }
            if !current.contains(.underline), target.contains(.underline) { out += "<u>" }
            var opens = ""
            if !current.contains(.bold), target.contains(.bold) { opens += "**" }
            if !current.contains(.italic), target.contains(.italic) { opens += "*" }
            out += opens
            out += escape(run.text)
            current = target
        }
        if current.contains(.italic) { out += "*" }
        if current.contains(.bold) { out += "**" }
        if current.contains(.underline) { out += "</u>" }
        return out
    }

    private static func escape(_ text: String) -> String {
        var out = ""
        for c in text {
            if c == "*" || c == "\\" || c == "<" { out.append("\\") }
            out.append(c)
        }
        return out
    }

    private static func merge(_ chars: [(Character, InlineStyle)]) -> [StyledRun] {
        var runs: [StyledRun] = []
        for (c, style) in chars {
            if let last = runs.last, last.style == style {
                runs[runs.count - 1].text.append(c)
            } else {
                runs.append(StyledRun(String(c), style))
            }
        }
        return runs
    }
}
