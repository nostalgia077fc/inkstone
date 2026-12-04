import Foundation

/// References to library assets inside message text.
///
/// The author types `@名称`; when the message is saved, each `@名称` that names an asset becomes a
/// stable marker `⟦@<version id>⟧`, pinning the version current at that moment. Markers are shown as
/// `@名称` in the interface and expanded into the asset's text when the message is sent to a model.
public enum AssetMarkers {
    public static let open = "⟦@"
    public static let close = "⟧"

    public static func marker(_ versionID: UUID) -> String { open + versionID.uuidString + close }

    /// A piece of message text: plain text, or a reference to an asset version.
    public enum Piece: Equatable, Sendable {
        case text(String)
        case reference(UUID)
    }

    /// Splits text into plain stretches and references. Malformed markers stay plain text.
    public static func pieces(_ text: String) -> [Piece] {
        guard text.contains(open) else { return text.isEmpty ? [] : [.text(text)] }
        var result: [Piece] = []
        var plain = ""
        var rest = Substring(text)
        while let start = rest.range(of: open) {
            plain += rest[..<start.lowerBound]
            let afterOpen = rest[start.upperBound...]
            if let end = afterOpen.range(of: close), let id = UUID(uuidString: String(afterOpen[..<end.lowerBound])) {
                if !plain.isEmpty { result.append(.text(plain)); plain = "" }
                result.append(.reference(id))
                rest = afterOpen[end.upperBound...]
            } else {
                plain += open
                rest = afterOpen
            }
        }
        plain += rest
        if !plain.isEmpty { result.append(.text(plain)) }
        return result
    }

    /// The referenced version ids, in order (repeats included).
    public static func references(in text: String) -> [UUID] {
        pieces(text).compactMap { if case let .reference(id) = $0 { id } else { nil } }
    }

    /// Text with every marker replaced by `replacement(id)`.
    public static func replacing(_ text: String, with replacement: (UUID) -> String) -> String {
        guard text.contains(open) else { return text }
        return pieces(text).map { piece in
            switch piece {
            case let .text(plain): plain
            case let .reference(id): replacement(id)
            }
        }.joined()
    }

    /// A name the author can reference, with the version an `@name` should pin.
    public struct Candidate: Equatable, Sendable {
        public var name: String
        public var versionID: UUID
        public init(name: String, versionID: UUID) {
            self.name = name
            self.versionID = versionID
        }
    }

    /// Turns each `@name` in plain text into a marker. The longest matching name wins, so `@陈默`
    /// and `@陈默的妹妹` can both exist; text after the name needs no separator (Chinese has none).
    /// Existing markers are kept as they are.
    public static func resolve(_ text: String, candidates: [Candidate]) -> String {
        let named = candidates.filter { !$0.name.isEmpty }.sorted { $0.name.count > $1.name.count }
        guard !named.isEmpty, text.contains("@") else { return text }
        return pieces(text).map { piece -> String in
            guard case let .text(plain) = piece else {
                if case let .reference(id) = piece { return marker(id) }
                return ""
            }
            var output = ""
            var rest = Substring(plain)
            while let at = rest.firstIndex(of: "@") {
                output += rest[..<at]
                let after = rest[rest.index(after: at)...]
                if let match = named.first(where: { after.hasPrefix($0.name) }) {
                    output += marker(match.versionID)
                    rest = after.dropFirst(match.name.count)
                } else {
                    output += "@"
                    rest = after
                }
            }
            return output + rest
        }.joined()
    }

    /// The `@partial` being typed right before `cursor` (offset in characters), if any: the text after
    /// the last `@` on the line, when it has no whitespace. Used to offer completions.
    public static func partialName(in text: String, cursor: Int) -> (start: Int, typed: String)? {
        let characters = Array(text)
        guard cursor <= characters.count else { return nil }
        var index = cursor - 1
        while index >= 0 {
            let character = characters[index]
            if character == "@" { return (index, String(characters[(index + 1)..<cursor])) }
            if character.isWhitespace || character == "⟧" { return nil }
            index -= 1
        }
        return nil
    }
}
