import AppKit
import CoreText
import Foundation
import InkstoneKit
import SwiftUI

extension InlineMarkup {
    /// Horizontal skew used for italic everywhere. CJK fonts (Songti, PingFang) have no italic face,
    /// so italic is drawn by slanting the regular glyphs — same value in the editor and the chat.
    static let italicSkew: CGFloat = 0.18

    /// Message text in a single font family (the author's messages, system font).
    static func attributed(_ text: String, baseFont: NSFont) -> AttributedString {
        render(text, extra: [], codeSize: baseFont.pointSize) { piece in [(piece, baseFont)] }
    }

    /// Reply text: every run gets the font for its script (Songti / New York / Mincho…) when book
    /// fonts are on, plus bold / italic / underline. `extra` adds a style to everything (headings).
    static func attributed(_ text: String, typography: ReplyTypography, extra: InlineStyle = []) -> AttributedString {
        guard typography.bookFonts else {
            return render(text, extra: extra, codeSize: typography.size) { piece in [(piece, typography.baseFont)] }
        }
        let cjk = ReplyTypography.cjkClass(for: text)
        return render(text, extra: extra, codeSize: typography.size) { piece in
            ReplyTypography.segments(piece, cjk: cjk).map { ($0.text, typography.font(for: $0.script)) }
        }
    }

    /// Splits off `code` spans, parses inline styles, then asks `fonts` how to set each stretch.
    private static func render(_ text: String, extra: InlineStyle, codeSize: CGFloat,
                               fonts: (String) -> [(String, NSFont)]) -> AttributedString {
        var result = AttributedString()
        let pieces = text.components(separatedBy: "`")
        for (index, piece) in pieces.enumerated() {
            // Odd pieces sit between a pair of backticks, except after an unmatched last backtick.
            let isCode = pieces.count >= 3 && index % 2 == 1 && index < pieces.count - 1
            if isCode && !piece.isEmpty {
                var code = AttributedString(piece)
                code.font = .system(size: codeSize * 0.9, design: .monospaced)
                code.backgroundColor = Color.secondary.opacity(0.15)
                result.append(code)
            } else if isCode {
                result.append(AttributedString("``"))
            } else {
                if index % 2 == 1 { result.append(AttributedString("`")) }
                for run in parse(piece) {
                    let style = run.style.union(extra)
                    for (stretch, font) in fonts(run.text) {
                        var part = AttributedString(stretch)
                        part.font = Font(styledFont(font, style: style))
                        if style.contains(.underline) { part.underlineStyle = .single }
                        result.append(part)
                    }
                }
            }
        }
        return result
    }

    /// Wrap a reference in text passed to `attributed`, so `referenceChips` can find it.
    /// Private-use characters: never in a message itself.
    static let referenceOpen: Character = "\u{E000}"
    static let referenceClose: Character = "\u{E001}"

    /// A message with its references shown as chips: `text` is what is shown and selected (references
    /// in the accent colour); `chips`, if there are references, is the same text marked for
    /// `ReferenceChipBackground`, to lay out identically behind it. (Text joined from parts can't be
    /// selected, so the visible text is one attributed string.)
    static func referenceChips(_ text: AttributedString) -> (text: Text, chips: Text?) {
        guard text.characters.contains(referenceOpen) else { return (Text(text), nil) }
        var shown = AttributedString()
        var parts: [Text] = []
        var rest = text[text.startIndex..<text.endIndex]
        func plain(_ piece: AttributedSubstring, spaced: Bool) {
            guard !piece.characters.isEmpty else { return }
            var piece = AttributedString(piece)
            if spaced { kernLast(&piece) }
            shown.append(piece)
            parts.append(Text(piece))
        }
        while let open = rest.characters.firstIndex(of: referenceOpen) {
            let inside = rest[rest.characters.index(after: open)..<rest.endIndex]
            guard let close = inside.characters.firstIndex(of: referenceClose) else { break }
            plain(rest[rest.startIndex..<open], spaced: true)
            var chip = AttributedString(inside[inside.startIndex..<close])
            if !chip.characters.isEmpty {
                chip.foregroundColor = Color.accentColor
                // The last character carries the spacing after the chip; the background leaves it out.
                kernLast(&chip)
                shown.append(chip)
                let last = chip.characters.index(before: chip.endIndex)
                parts.append(Text(AttributedString(chip[chip.startIndex..<last]))
                    .customAttribute(ReferenceChipAttribute(ends: false)))
                parts.append(Text(AttributedString(chip[last..<chip.endIndex]))
                    .customAttribute(ReferenceChipAttribute(ends: true)))
            }
            rest = inside[inside.characters.index(after: close)..<inside.endIndex]
        }
        plain(rest, spaced: false)
        // `Text + Text` is deprecated; interpolation keeps each part's styling.
        var interpolation = LocalizedStringKey.StringInterpolation(literalCapacity: 0, interpolationCount: parts.count)
        for part in parts { interpolation.appendInterpolation(part) }
        return (Text(shown), Text(LocalizedStringKey(stringInterpolation: interpolation)))
    }

    private static func kernLast(_ text: inout AttributedString) {
        guard !text.characters.isEmpty else { return }
        let last = text.characters.index(before: text.endIndex)
        text[last..<text.endIndex].kern = ReferenceChip.padding * 2
    }

    static func styledFont(_ base: NSFont, style: InlineStyle) -> CTFont {
        let weighted = style.contains(.bold) ? NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask) : base
        guard style.contains(.italic) else { return weighted as CTFont }
        var skew = CGAffineTransform(a: 1, b: 0, c: italicSkew, d: 1, tx: 0, ty: 0)
        return CTFontCreateWithFontDescriptor(weighted.fontDescriptor as CTFontDescriptor, weighted.pointSize, &skew)
    }
}

/// Marks the text of a reference; `ends` is its last character, which carries the spacing after it.
struct ReferenceChipAttribute: TextAttribute {
    var ends: Bool
}

/// Draws only the rounded chips behind each reference (the `chips` of `InlineMarkup.referenceChips`),
/// the same as the composer's, behind the visible text.
struct ReferenceChipBackground: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let fill = Color(nsColor: ReferenceChip.fill)
        for line in layout {
            var chip: CGRect?
            func finish(ends: Bool) {
                guard var rect = chip else { return }
                if ends { rect.size.width -= ReferenceChip.padding * 2 }
                let shape = CGRect(x: rect.minX - ReferenceChip.padding, y: rect.minY - 1,
                                   width: rect.width + ReferenceChip.padding * 2, height: rect.height + 2)
                context.fill(Path(roundedRect: shape, cornerRadius: ReferenceChip.cornerRadius), with: .color(fill))
                chip = nil
            }
            for run in line {
                guard let attribute = run[ReferenceChipAttribute.self] else {
                    finish(ends: false)
                    continue
                }
                let bounds = run.typographicBounds.rect
                chip = chip.map { $0.union(bounds) } ?? bounds
                if attribute.ends { finish(ends: true) }
            }
            finish(ends: false)
        }
    }
}
