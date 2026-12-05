import Foundation

/// A manuscript written out as a document (see docs/export-design.md). The caller passes text that is
/// ready to read (references already shown as `@名称`) and any labels already in the reader's language.
public enum ManuscriptText {
    public enum Format: String, CaseIterable, Sendable {
        case markdown, plainText

        public var fileExtension: String { self == .markdown ? "md" : "txt" }
    }

    public struct Block: Sendable, Equatable {
        public var text: String
        /// A starred structure block: its first line is a heading.
        public var isHeading: Bool
        /// Where it came from, already worded (nil: leave it out).
        public var source: String?

        public init(text: String, isHeading: Bool, source: String? = nil) {
            self.text = text
            self.isHeading = isHeading
            self.source = source
        }
    }

    public static func render(title: String, summary: String?, blocks: [Block], format: Format) -> String {
        var parts: [String] = []
        let summary = summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        switch format {
        case .markdown:
            parts.append("# \(title)")
            if let summary, !summary.isEmpty {
                parts.append(summary.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { $0.isEmpty ? ">" : "> \($0)" }.joined(separator: "\n"))
                parts.append("---")
            }
            for block in blocks {
                var text = trimmed(block.text)
                if block.isHeading {
                    let (first, rest) = split(text)
                    text = "## \(first)" + (rest.isEmpty ? "" : "\n\n\(rest)")
                }
                if let source = block.source { text += "\n\n> \(source)" }
                parts.append(text)
            }
            return finish(parts)
        case .plainText:
            parts.append(title)
            if let summary, !summary.isEmpty { parts.append(plain(summary)) }
            for block in blocks {
                var text = plain(trimmed(block.text))
                if let source = block.source { text += "\n\n\(source)" }
                if block.isHeading {
                    // A heading stands on a line of its own with an extra blank line around it.
                    let (first, rest) = split(text)
                    text = "\n\(first)\n" + (rest.isEmpty ? "" : "\n\(rest)")
                }
                parts.append(text)
            }
            return finish(parts)
        }
    }

    /// Text without any markup: `**粗**`, `*斜*` and `<u>下划线</u>` keep only their words.
    public static func plain(_ text: String) -> String {
        InlineMarkup.parse(text).map(\.text).joined()
    }

    private static func finish(_ parts: [String]) -> String {
        var text = parts.joined(separator: "\n\n")
        while text.hasSuffix("\n") { text.removeLast() }
        return text + "\n"
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func split(_ text: String) -> (String, String) {
        guard let newline = text.firstIndex(of: "\n") else { return (text, "") }
        return (String(text[..<newline]), trimmed(String(text[text.index(after: newline)...])))
    }
}
