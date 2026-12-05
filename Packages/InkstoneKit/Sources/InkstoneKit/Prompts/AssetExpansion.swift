import Foundation

/// The text of one asset version, as a reference pinned it.
public struct AssetSnapshot: Equatable, Sendable {
    public var title: String
    public var version: Int
    public var text: String

    public init(title: String, version: Int, text: String) {
        self.title = title
        self.version = version
        self.text = text
    }
}

/// Builds what a request sends for messages that reference assets (docs/asset-design.md):
///
/// - Without compression, an asset is expanded in the message that first references it, after the
///   author's text. The message reads `@title` where the marker was.
/// - A version already expanded earlier on the path is not repeated: the message gets a short
///   "see above" note instead.
/// - With a compression checkpoint, the assets first referenced up to the checkpoint are not part of
///   the summary: they are placed verbatim, in order, ahead of the story so far.
/// - A version's own text may reference other versions (a conversation snapshot starts with the assets
///   its conversation referenced). They are expanded inside it, where they appear, under the same
///   once-per-path rule, so a snapshot always travels as one piece.
public enum AssetExpansion {
    /// One asset version that entered the context, and where.
    public struct Introduced: Equatable, Sendable {
        public var versionID: UUID
        public var snapshot: AssetSnapshot
        /// Index of the referencing message in `before + after`.
        public var messageIndex: Int
        /// Expanded before the story so far (it was introduced before the checkpoint).
        public var beforeCheckpoint: Bool
        /// The version whose text referenced this one, when it entered nested inside another.
        public var parentID: UUID? = nil
        /// The block as sent, nested versions included (empty for nested ones: their text is in the parent's).
        public var expanded: String = ""
    }

    public struct Result: Equatable, Sendable {
        /// Assets introduced up to the checkpoint, to send ahead of the story so far (nil if none).
        public var preamble: String?
        /// `after`, with references expanded.
        public var messages: [ChatMessage]
        /// Every version that entered the context, in order of first appearance.
        public var introduced: [Introduced]
    }

    /// Text as shown in the interface: each marker reads `@title`.
    public static func display(_ text: String, lookup: (UUID) -> AssetSnapshot?) -> String {
        AssetMarkers.replacing(text) { id in "@" + (lookup(id)?.title ?? missingTitle) }
    }

    static let missingTitle = "（已删除的素材）"

    /// Snapshots of snapshots… deeper than this are left as `@title` (a guard; versions can only point
    /// at versions saved before them, so there are no cycles).
    static let maxDepth = 8

    /// The block for one version entering the context, with the versions its text references expanded
    /// (or noted as seen) in place.
    private static func block(_ id: UUID, _ snapshot: AssetSnapshot, parent: UUID?, depth: Int, messageIndex: Int,
                              beforeCheckpoint: Bool, seen: inout Set<UUID>, introduced: inout [Introduced],
                              lookup: (UUID) -> AssetSnapshot?) -> String {
        seen.insert(id)
        let slot = introduced.count
        introduced.append(Introduced(versionID: id, snapshot: snapshot, messageIndex: messageIndex,
                                     beforeCheckpoint: beforeCheckpoint, parentID: parent))
        var body = ""
        for piece in AssetMarkers.pieces(snapshot.text) {
            switch piece {
            case let .text(plain):
                body += plain
            case let .reference(nested):
                guard let inner = lookup(nested) else { body += "@" + missingTitle; continue }
                if seen.contains(nested) {
                    body += Prompts.assetSeeAbove(title: inner.title, version: inner.version)
                } else if depth >= maxDepth {
                    body += "@" + inner.title
                } else {
                    body += block(nested, inner, parent: id, depth: depth + 1, messageIndex: messageIndex,
                                  beforeCheckpoint: beforeCheckpoint, seen: &seen, introduced: &introduced, lookup: lookup)
                }
            }
        }
        let text = Prompts.assetBlock(title: snapshot.title, version: snapshot.version, text: body)
        if parent == nil { introduced[slot].expanded = text }
        return text
    }

    /// - Parameters:
    ///   - before: messages replaced by the checkpoint's summary (empty without compression). Only
    ///     scanned for references.
    ///   - after: the messages sent verbatim.
    public static func expand(before: [ChatMessage], after: [ChatMessage],
                              lookup: (UUID) -> AssetSnapshot?) -> Result {
        var seen: Set<UUID> = []
        var introduced: [Introduced] = []
        var preambleItems: [(block: String, introducedAt: String)] = []

        for (index, message) in before.enumerated() {
            for id in AssetMarkers.references(in: message.text) where !seen.contains(id) {
                guard let snapshot = lookup(id) else { continue }
                let text = block(id, snapshot, parent: nil, depth: 0, messageIndex: index, beforeCheckpoint: true,
                                 seen: &seen, introduced: &introduced, lookup: lookup)
                preambleItems.append((text, display(message.text, lookup: lookup)))
            }
        }

        let messages = after.enumerated().map { offset, message -> ChatMessage in
            let references = AssetMarkers.references(in: message.text)
            guard !references.isEmpty else { return message }
            var appended: [String] = []
            var handled: Set<UUID> = []
            for id in references where !handled.contains(id) {
                handled.insert(id)
                guard let snapshot = lookup(id) else { continue }
                if seen.contains(id) {
                    appended.append(Prompts.assetSeeAbove(title: snapshot.title, version: snapshot.version))
                } else {
                    appended.append(block(id, snapshot, parent: nil, depth: 0, messageIndex: before.count + offset,
                                          beforeCheckpoint: false, seen: &seen, introduced: &introduced, lookup: lookup))
                }
            }
            let shown = display(message.text, lookup: lookup)
            let text = appended.isEmpty ? shown : shown + "\n\n" + appended.joined(separator: "\n\n")
            return ChatMessage(role: message.role, text: text)
        }

        return Result(preamble: preambleItems.isEmpty ? nil : Prompts.assetsBeforeStory(preambleItems),
                      messages: messages, introduced: introduced)
    }
}
