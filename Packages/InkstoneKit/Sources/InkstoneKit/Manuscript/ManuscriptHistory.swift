import Foundation

/// One entry in a chapter's history. Entries are only ever appended.
public struct ManuscriptRevision: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        /// Text was collected from a reply.
        case collect
        /// Taken automatically after the author paused.
        case auto
        /// Saved by hand (⌘S), usually with a note.
        case milestone
        /// An earlier revision was brought back.
        case restore
    }

    public var id: UUID
    public var date: Date
    public var kind: Kind
    public var note: String
    /// For `.restore`: the revision that was brought back.
    public var restoredFrom: UUID?
    /// The whole chapter at that moment: the same value the chapter stores.
    public var snapshot: ManuscriptBody

    public init(id: UUID = UUID(), date: Date, kind: Kind, note: String = "", restoredFrom: UUID? = nil,
                snapshot: ManuscriptBody) {
        self.id = id
        self.date = date
        self.kind = kind
        self.note = note
        self.restoredFrom = restoredFrom
        self.snapshot = snapshot
    }
}

/// When and what to record. In the app each revision would be its own SwiftData record; this holds the rules.
public struct ManuscriptHistory: Codable, Equatable, Sendable {
    /// Seconds without typing before an automatic snapshot.
    public static let autoSnapshotIdle: TimeInterval = 120

    public private(set) var revisions: [ManuscriptRevision] = []

    public init(revisions: [ManuscriptRevision] = []) {
        self.revisions = revisions
    }

    public var latest: ManuscriptRevision? { revisions.last }

    /// Appends a revision. Automatic snapshots identical to the latest revision are skipped; collect, milestone and
    /// restore entries are always kept, since they mark an action. Returns the new revision, if one was added.
    @discardableResult
    public mutating func record(_ kind: ManuscriptRevision.Kind, body: ManuscriptBody, at date: Date, note: String = "",
                                restoredFrom: UUID? = nil) -> ManuscriptRevision? {
        if kind == .auto, latest?.snapshot == body { return nil }
        let revision = ManuscriptRevision(date: date, kind: kind, note: note, restoredFrom: restoredFrom, snapshot: body)
        revisions.append(revision)
        return revision
    }

    /// Brings back an earlier revision: returns its content and appends a `.restore` entry. Nothing is removed.
    public mutating func restore(_ id: UUID, at date: Date) -> ManuscriptBody? {
        guard let revision = revisions.first(where: { $0.id == id }) else { return nil }
        record(.restore, body: revision.snapshot, at: date, note: revision.note, restoredFrom: id)
        return revision.snapshot
    }

    /// Whether an automatic snapshot is due: there were edits after the latest revision, and none for `idle` seconds.
    public func autoSnapshotDue(lastEdit: Date?, now: Date, idle: TimeInterval = autoSnapshotIdle) -> Bool {
        guard let lastEdit else { return false }
        if let latest, latest.date >= lastEdit { return false }
        return now.timeIntervalSince(lastEdit) >= idle
    }
}

/// Export of chapters to files. Sources and colour bars are not exported.
public enum ManuscriptExport {
    public enum Format: Sendable { case markdown, plainText }

    public static func chapter(title: String, body: ManuscriptBody, as format: Format) -> String {
        let paragraphs = body.paragraphs.map { format == .markdown ? $0.text : plain($0.text) }
        let heading = title.isEmpty ? [] : [format == .markdown ? "# \(title)" : title]
        return (heading + paragraphs).joined(separator: "\n\n") + "\n"
    }

    /// Chapters in the given order, separated by a blank line.
    public static func project(_ chapters: [(title: String, body: ManuscriptBody)], as format: Format) -> String {
        chapters.map { chapter(title: $0.title, body: $0.body, as: format) }.joined(separator: "\n")
    }

    /// Text with the inline markup removed.
    static func plain(_ text: String) -> String {
        InlineMarkup.parse(text).map(\.text).joined()
    }
}
