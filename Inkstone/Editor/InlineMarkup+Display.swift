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

    /// Colours each `@title` of a referenced asset (the transcript shows references as `@名称`).
    static func highlightingReferences(_ text: AttributedString, titles: [String]) -> AttributedString {
        guard !titles.isEmpty else { return text }
        var result = text
        for title in Set(titles) {
            let needle = "@" + title
            var searchStart = result.startIndex
            while searchStart < result.endIndex,
                  let range = result[searchStart...].range(of: needle) {
                result[range].foregroundColor = .accentColor
                searchStart = range.upperBound
            }
        }
        return result
    }

    static func styledFont(_ base: NSFont, style: InlineStyle) -> CTFont {
        let weighted = style.contains(.bold) ? NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask) : base
        guard style.contains(.italic) else { return weighted as CTFont }
        var skew = CGAffineTransform(a: 1, b: 0, c: italicSkew, d: 1, tx: 0, ty: 0)
        return CTFontCreateWithFontDescriptor(weighted.fontDescriptor as CTFontDescriptor, weighted.pointSize, &skew)
    }
}
