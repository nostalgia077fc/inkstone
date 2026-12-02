import AppKit
import InkstoneKit
import SwiftUI

/// Renders a reply as Markdown blocks. Re-parsed on every streaming update, so structure appears as
/// soon as it is typed. Consecutive paragraphs stay in a single Text so prose can be selected across
/// paragraphs.
struct ReplyMarkdownView: View {
    let text: String
    let typography: ReplyTypography
    let lineSpacing: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    private var baseFont: NSFont { typography.baseFont }

    private enum Group: Identifiable {
        case prose(String, id: Int)
        case block(MarkdownBlock, id: Int)
        case list([(marker: ListMarker, indent: Int, text: String)], id: Int)

        var id: Int {
            switch self {
            case let .prose(_, id), let .block(_, id), let .list(_, id): id
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: baseFont.pointSize * 0.85) {
            ForEach(groups) { group in
                switch group {
                case let .prose(text, _):
                    styled(text)
                case let .list(items, _):
                    list(items)
                case let .block(block, _):
                    view(for: block)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    private var groups: [Group] {
        var groups: [Group] = []
        var prose: [String] = []
        var items: [(marker: ListMarker, indent: Int, text: String)] = []
        func flush() {
            if !prose.isEmpty { groups.append(.prose(prose.joined(separator: "\n\n"), id: groups.count)) }
            if !items.isEmpty { groups.append(.list(items, id: groups.count)) }
            prose.removeAll()
            items.removeAll()
        }
        for block in MarkdownBlocks.parse(text) {
            switch block {
            case let .paragraph(text):
                if !items.isEmpty { flush() }
                prose.append(text)
            case let .listItem(marker, indent, text):
                if !prose.isEmpty { flush() }
                items.append((marker, indent, text))
            default:
                flush()
                groups.append(.block(block, id: groups.count))
            }
        }
        flush()
        return groups
    }

    // MARK: Pieces

    private func styled(_ text: String, typography: ReplyTypography? = nil, extra: InlineStyle = []) -> some View {
        let typography = typography ?? self.typography
        return inlineText(text, typography: typography, extra: extra)
            .font(Font(typography.baseFont as CTFont))
            .lineSpacing(lineSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Prose with inline math: formulas are images sitting on the text baseline.
    private func inlineText(_ text: String, typography: ReplyTypography, extra: InlineStyle) -> Text {
        let segments = MathSegments.split(text)
        if segments.count == 1, case let .text(plain) = segments[0] {
            return Text(InlineMarkup.attributed(plain, typography: typography, extra: extra))
        }
        var result = Text(verbatim: "")
        for segment in segments {
            let piece: Text
            switch segment {
            case let .text(plain):
                piece = Text(InlineMarkup.attributed(plain, typography: typography, extra: extra))
            case let .math(latex, display):
                if let rendered = MathRenderer.render(latex, size: typography.size * 1.05,
                                                      dark: colorScheme == .dark, display: display) {
                    piece = Text(Image(nsImage: rendered.image)).baselineOffset(-rendered.descent)
                } else {
                    piece = Text(verbatim: display ? "$$\(latex)$$" : "$\(latex)$")
                        .font(.system(size: typography.size * 0.9, design: .monospaced))
                }
            }
            result = Text("\(result)\(piece)")
        }
        return result
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case let .heading(level, text):
            let scale: [CGFloat] = [1.45, 1.3, 1.15, 1.05, 1, 1]
            styled(text, typography: typography.scaled(scale[min(level, 6) - 1]), extra: .bold)
                .padding(.top, level <= 2 ? baseFont.pointSize * 0.4 : 0)
        case let .quote(text):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.tertiary)
                    .frame(width: 3)
                styled(text)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .rule:
            Divider()
                .padding(.vertical, baseFont.pointSize * 0.3)
        case let .code(_, text, _):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .font(.system(size: baseFont.pointSize * 0.85, design: .monospaced))
                    .lineSpacing(2)
                    .padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        case let .math(latex, closed):
            DisplayMathView(latex: latex, closed: closed, fontSize: baseFont.pointSize)
        case let .table(header, alignments, rows):
            table(header: header, alignments: alignments, rows: rows)
        case .paragraph, .listItem:
            EmptyView() // grouped into prose / lists
        }
    }

    private func list(_ items: [(marker: ListMarker, indent: Int, text: String)]) -> some View {
        VStack(alignment: .leading, spacing: baseFont.pointSize * 0.35) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: baseFont.pointSize * 0.5) {
                    Text(markerText(item.marker))
                        .font(Font(baseFont as CTFont))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: baseFont.pointSize, alignment: .trailing)
                    styled(item.text)
                }
                .padding(.leading, CGFloat(item.indent) * baseFont.pointSize * 1.5)
            }
        }
    }

    private func table(header: [String], alignments: [TableAlignment], rows: [[String]]) -> some View {
        let padding = EdgeInsets(top: baseFont.pointSize * 0.35, leading: baseFont.pointSize * 0.6,
                                 bottom: baseFont.pointSize * 0.35, trailing: baseFont.pointSize * 0.6)
        func cell(_ text: String, column: Int, bold: Bool) -> some View {
            let alignment: Alignment = switch alignments[column] {
            case .leading: .leading
            case .center: .center
            case .trailing: .trailing
            }
            return inlineText(text, typography: typography, extra: bold ? .bold : [])
                .font(Font(baseFont as CTFont))
                .lineSpacing(lineSpacing * 0.5)
                .multilineTextAlignment(alignments[column] == .center ? .center : alignments[column] == .trailing ? .trailing : .leading)
                .frame(maxWidth: .infinity, alignment: alignment)
                .padding(padding)
        }
        return Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(header.indices, id: \.self) { column in
                    cell(header[column], column: column, bold: true)
                }
            }
            .background(.quaternary.opacity(0.6))
            ForEach(rows.indices, id: \.self) { index in
                Divider()
                GridRow {
                    ForEach(header.indices, id: \.self) { column in
                        cell(rows[index][column], column: column, bold: false)
                    }
                }
            }
        }
        .clipShape(.rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
    }

    private func markerText(_ marker: ListMarker) -> String {
        switch marker {
        case .bullet: "•"
        case let .number(n): "\(n)."
        }
    }
}
