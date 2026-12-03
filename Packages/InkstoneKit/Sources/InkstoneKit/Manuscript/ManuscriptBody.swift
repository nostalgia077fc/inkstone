import Foundation

/// Where a manuscript paragraph came from: a reply in a conversation.
///
/// Everything except `nodeID` is a snapshot taken when the text was collected, so the colour bar can still say
/// where a paragraph came from after the reply (or the whole conversation) is deleted.
public struct ParagraphSource: Codable, Hashable, Sendable {
    public var nodeID: UUID
    public var conversationID: UUID?
    public var conversationTitle: String
    public var model: String
    public var collectedAt: Date
    /// The paragraph's text as collected. A paragraph counts as edited while its text differs from this.
    public var originalText: String

    public init(nodeID: UUID, conversationID: UUID? = nil, conversationTitle: String, model: String,
                collectedAt: Date, originalText: String) {
        self.nodeID = nodeID
        self.conversationID = conversationID
        self.conversationTitle = conversationTitle
        self.model = model
        self.collectedAt = collectedAt
        self.originalText = originalText
    }
}

/// One paragraph of a chapter. `text` uses the same inline markup as messages (see `InlineMarkup`).
public struct ManuscriptParagraph: Codable, Hashable, Sendable, Identifiable {
    /// Stable across edits, so the editor and the colour bar can follow a paragraph while it changes.
    public var id: UUID
    public var text: String
    /// Nil for text the author wrote.
    public var source: ParagraphSource?

    public init(id: UUID = UUID(), text: String, source: ParagraphSource? = nil) {
        self.id = id
        self.text = text
        self.source = source
    }

    /// Collected text the author has since changed (the colour bar turns pale).
    public var isEdited: Bool { source.map { $0.originalText != text } ?? false }
}

/// A chapter's content, stored as one JSON value on the chapter (plan A2).
public struct ManuscriptBody: Codable, Equatable, Sendable {
    public static let currentFormat = 1

    public var format: Int
    public var paragraphs: [ManuscriptParagraph]

    public init(paragraphs: [ManuscriptParagraph] = []) {
        self.format = Self.currentFormat
        self.paragraphs = paragraphs
    }

    /// Upgrades a chapter stored as one plain string (the current `Chapter.body`): one paragraph per non-empty line,
    /// none of them with a source.
    public init(plainText: String) {
        self.init(paragraphs: Self.splitParagraphs(plainText).map { ManuscriptParagraph(text: $0) })
    }

    // MARK: Paragraph text

    /// The editor's text: one paragraph per line.
    public var editorText: String { paragraphs.map(\.text).joined(separator: "\n") }

    /// Splits text into paragraphs: one per line, blank lines dropped, line ends trimmed.
    /// Model replies separate paragraphs with blank lines; the editor uses single newlines. Both split the same way.
    public static func splitParagraphs(_ text: String) -> [String] {
        text.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    // MARK: Collecting replies

    /// Inserts collected text (a whole reply, or a selection from one) as new paragraphs carrying `source`.
    /// `index` nil appends to the end. Returns the inserted paragraphs' ids.
    @discardableResult
    public mutating func collect(_ text: String, from source: ParagraphSource, at index: Int? = nil) -> [UUID] {
        let new = Self.splitParagraphs(text).map { piece -> ManuscriptParagraph in
            var paragraphSource = source
            paragraphSource.originalText = piece
            return ManuscriptParagraph(text: piece, source: paragraphSource)
        }
        let position = min(max(index ?? paragraphs.count, 0), paragraphs.count)
        paragraphs.insert(contentsOf: new, at: position)
        return new.map(\.id)
    }

    // MARK: JSON

    public func jsonString() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    public init(jsonString: String) throws {
        self = try JSONDecoder().decode(Self.self, from: Data(jsonString.utf8))
    }

    // Stored form: sources go in one table on the chapter, and each paragraph refers to its source by position in it.
    // A paragraph stores its collected text only once edited (otherwise it equals `text`). Collecting a reply of
    // fifteen paragraphs thus stores its conversation title, model and ids once, not fifteen times.

    private enum CodingKeys: String, CodingKey { case format, sources, paragraphs }

    private struct StoredSource: Codable, Hashable {
        var nodeID: UUID
        var conversationID: UUID?
        var conversationTitle: String
        var model: String
        var collectedAt: Date
    }

    private struct StoredParagraph: Codable {
        var id: UUID
        var text: String
        /// Position in `sources`.
        var source: Int?
        /// The collected text, present only when it differs from `text`.
        var original: String?
    }

    public func encode(to encoder: Encoder) throws {
        var table: [StoredSource] = []
        var positions: [StoredSource: Int] = [:]
        let stored = paragraphs.map { paragraph -> StoredParagraph in
            guard let source = paragraph.source else { return StoredParagraph(id: paragraph.id, text: paragraph.text) }
            let key = StoredSource(nodeID: source.nodeID, conversationID: source.conversationID,
                                   conversationTitle: source.conversationTitle, model: source.model,
                                   collectedAt: source.collectedAt)
            let position = positions[key] ?? {
                table.append(key)
                positions[key] = table.count - 1
                return table.count - 1
            }()
            return StoredParagraph(id: paragraph.id, text: paragraph.text, source: position,
                                   original: source.originalText == paragraph.text ? nil : source.originalText)
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(table, forKey: .sources)
        try container.encode(stored, forKey: .paragraphs)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decodeIfPresent(Int.self, forKey: .format) ?? 1
        let table = try container.decodeIfPresent([StoredSource].self, forKey: .sources) ?? []
        let stored = try container.decodeIfPresent([StoredParagraph].self, forKey: .paragraphs) ?? []
        paragraphs = stored.map { paragraph in
            // A reference outside the table (a damaged file) drops the source rather than the paragraph.
            let source = paragraph.source.flatMap { table.indices.contains($0) ? table[$0] : nil }.map {
                ParagraphSource(nodeID: $0.nodeID, conversationID: $0.conversationID,
                                conversationTitle: $0.conversationTitle, model: $0.model,
                                collectedAt: $0.collectedAt, originalText: paragraph.original ?? paragraph.text)
            }
            return ManuscriptParagraph(id: paragraph.id, text: paragraph.text, source: source)
        }
    }
}
