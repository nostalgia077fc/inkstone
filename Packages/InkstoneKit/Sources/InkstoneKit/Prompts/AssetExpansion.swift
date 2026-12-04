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
public enum AssetExpansion {
    /// One asset version that entered the context, and where.
    public struct Introduced: Equatable, Sendable {
        public var versionID: UUID
        public var snapshot: AssetSnapshot
        /// Index of the referencing message in `before + after`.
        public var messageIndex: Int
        /// Expanded before the story so far (it was introduced before the checkpoint).
        public var beforeCheckpoint: Bool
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
                seen.insert(id)
                introduced.append(Introduced(versionID: id, snapshot: snapshot, messageIndex: index, beforeCheckpoint: true))
                preambleItems.append((Prompts.assetBlock(title: snapshot.title, version: snapshot.version, text: snapshot.text),
                                      display(message.text, lookup: lookup)))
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
                    seen.insert(id)
                    introduced.append(Introduced(versionID: id, snapshot: snapshot, messageIndex: before.count + offset,
                                                 beforeCheckpoint: false))
                    appended.append(Prompts.assetBlock(title: snapshot.title, version: snapshot.version, text: snapshot.text))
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
