import AppKit
import InkstoneKit
import SwiftUI

extension NSAttributedString.Key {
    /// An `@name` that refers to an asset or a conversation: drawn as a rounded chip.
    nonisolated static let inkReference = NSAttributedString.Key("app.inkstone.reference")
}

/// How a reference looks wherever it is shown: accent-coloured text on a rounded accent tint.
nonisolated enum ReferenceChip {
    /// Room on each side of the text, inside the chip and between chips and their neighbours.
    static let padding: CGFloat = 3
    static let cornerRadius: CGFloat = 5

    static let fill = NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor.controlAccentColor.withAlphaComponent(dark ? 0.22 : 0.12)
    }

    /// The chip's rectangle on one line: the text plus `padding` on each side, and as tall as the
    /// font on every line (so the last line, with no line spacing below it, looks the same).
    /// `textMaxX` is where the text ends, without the extra spacing after it.
    static func rect(textMinX: CGFloat, textMaxX: CGFloat, baseline: CGFloat, font: NSFont) -> CGRect {
        CGRect(x: textMinX - padding, y: baseline - font.ascender - 1,
               width: textMaxX - textMinX + padding * 2, height: font.ascender - font.descender + 2)
    }
}

/// Owns the composer's NSTextView, so SwiftUI can insert text at the cursor and move focus.
@MainActor
final class ComposerTextController {
    weak var textView: ComposerNSTextView?

    /// The cursor as a character offset into the text (the end when unknown).
    var cursor: Int {
        guard let textView else { return 0 }
        let text = textView.string
        let location = min(textView.selectedRange().location, (text as NSString).length)
        let index = String.Index(utf16Offset: location, in: text)
        return text.distance(from: text.startIndex, to: index)
    }

    /// Replaces characters `start..<end` (character offsets) and puts the cursor after the new text.
    /// Goes through the text view, so it can be undone.
    func replace(characters start: Int, _ end: Int, with replacement: String) {
        guard let textView else { return }
        let text = textView.string
        let lower = text.index(text.startIndex, offsetBy: min(start, text.count))
        let upper = text.index(text.startIndex, offsetBy: min(end, text.count))
        let range = NSRange(lower..<upper, in: text)
        textView.insertText(replacement, replacementRange: range)
        focus()
    }

    func focus() {
        guard let textView else { return }
        if let window = textView.window {
            window.makeFirstResponder(textView)
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let textView = self?.textView else { return }
                textView.window?.makeFirstResponder(textView)
            }
        }
    }
}

/// The composer's text field: plain text that grows with its content, with every `@name` that
/// refers to an asset or conversation shown as a chip.
struct ComposerTextView: NSViewRepresentable {
    @Binding var text: String
    /// The cursor's character offset, kept current for `@` completion.
    @Binding var cursor: Int
    @Binding var isFocused: Bool
    let names: [String]
    /// Shown in the first line while the text is empty.
    let placeholder: String
    let fontSize: CGFloat
    let minHeight: CGFloat
    let maxHeight: CGFloat
    let controller: ComposerTextController
    /// Tab: returns true if it completed an `@`.
    var onTab: () -> Bool = { false }

    func makeNSView(context: Context) -> NSScrollView {
        let storage = NSTextStorage()
        let layout = ReferenceLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        let textView = ComposerNSTextView(frame: .zero, textContainer: container)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = NSSize(width: 0, height: 8)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.delegate = context.coordinator
        textView.onFocusChange = { focused in
            DispatchQueue.main.async { context.coordinator.parent.isFocused = focused }
        }

        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        controller.textView = textView
        textView.placeholder = placeholder
        textView.placeholderFont = .systemFont(ofSize: fontSize)
        context.coordinator.apply(text: text, to: textView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? ComposerNSTextView else { return }
        controller.textView = textView
        textView.placeholder = placeholder
        textView.placeholderFont = .systemFont(ofSize: fontSize)
        if textView.string != text, !textView.hasMarkedText() {
            context.coordinator.apply(text: text, to: textView)
        } else {
            context.coordinator.restyleIfNeeded(textView)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let textView = nsView.documentView as? NSTextView, let layout = textView.layoutManager,
              let container = textView.textContainer else { return nil }
        let width = proposal.width ?? nsView.frame.width
        if width > 0, container.containerSize.width != width {
            container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        }
        layout.ensureLayout(for: container)
        let content = layout.usedRect(for: container).height + textView.textContainerInset.height * 2
        return CGSize(width: width, height: min(max(content, minHeight), maxHeight))
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ComposerTextView
        /// What the text was last styled for; restyled when either changes.
        private var styledFor: (names: [String], size: CGFloat)?
        init(_ parent: ComposerTextView) { self.parent = parent }

        func restyleIfNeeded(_ textView: NSTextView) {
            if styledFor?.names != parent.names || styledFor?.size != parent.fontSize { restyle(textView) }
        }

        /// Room between lines, so chips on neighbouring lines don't touch.
        private var baseAttributes: [NSAttributedString.Key: Any] {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = (parent.fontSize * 0.3).rounded()
            return [.font: NSFont.systemFont(ofSize: parent.fontSize), .foregroundColor: NSColor.textColor,
                    .paragraphStyle: paragraph]
        }

        func apply(text: String, to textView: NSTextView) {
            textView.string = text
            textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            restyle(textView)
            textView.invalidateIntrinsicContentSize()
        }

        /// Sets the base font and marks every `@name` that refers to something. Changes attributes
        /// only, never characters, and never while an input method is composing.
        func restyle(_ textView: NSTextView) {
            guard let storage = textView.textStorage, !textView.hasMarkedText() else { return }
            let string = storage.string
            let whole = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.setAttributes(baseAttributes, range: whole)
            let kern = ReferenceChip.padding * 2
            for range in AssetMarkers.mentionRanges(in: string, names: parent.names) {
                let ns = NSRange(range, in: string)
                storage.addAttributes([.inkReference: true, .foregroundColor: NSColor.controlAccentColor], range: ns)
                // Room for the chip on both sides.
                if ns.location > 0 {
                    storage.addAttribute(.kern, value: kern, range: NSRange(location: ns.location - 1, length: 1))
                }
                storage.addAttribute(.kern, value: kern, range: NSRange(location: NSMaxRange(ns) - 1, length: 1))
            }
            storage.endEditing()
            styledFor = (parent.names, parent.fontSize)
            textView.typingAttributes = baseAttributes
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            restyle(textView)
            if parent.text != textView.string { parent.text = textView.string }
            updateCursor(textView)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            updateCursor(textView)
        }

        private func updateCursor(_ textView: NSTextView) {
            let cursor = parent.controller.cursor
            if parent.cursor != cursor { parent.cursor = cursor }
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.insertTab(_:)) { return parent.onTab() }
            return false
        }
    }
}

final class ComposerNSTextView: NSTextView {
    var onFocusChange: (Bool) -> Void = { _ in }
    var placeholder = "" { didSet { if placeholder != oldValue { needsDisplay = true } } }
    var placeholderFont = NSFont.systemFont(ofSize: NSFont.systemFontSize) {
        didSet { if placeholderFont != oldValue { needsDisplay = true } } }

    /// The placeholder is drawn where the first line of text goes, so it lines up with the caret.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !hasMarkedText(), !placeholder.isEmpty else { return }
        let padding = textContainer?.lineFragmentPadding ?? 0
        let origin = NSPoint(x: textContainerOrigin.x + padding, y: textContainerOrigin.y)
        (placeholder as NSString).draw(at: origin, withAttributes: [
            .font: placeholderFont, .foregroundColor: NSColor.placeholderTextColor,
        ])
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange(false) }
        return resigned
    }

    /// Copy and paste plain text only.
    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }
}

/// Draws a rounded chip behind every `.inkReference` run, under the text and the selection.
nonisolated final class ReferenceLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        if let storage = textStorage, let container = textContainers.first {
            let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
            ReferenceChip.fill.setFill()
            storage.enumerateAttribute(.inkReference, in: characters) { value, range, _ in
                guard value != nil else { return }
                let font = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
                    ?? .systemFont(ofSize: NSFont.systemFontSize)
                let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                enumerateLineFragments(forGlyphRange: glyphs) { lineRect, _, _, lineGlyphs, _ in
                    let part = NSIntersectionRange(lineGlyphs, glyphs)
                    guard part.length > 0 else { return }
                    let bounds = self.boundingRect(forGlyphRange: part, in: container)
                    let baseline = lineRect.minY + self.location(forGlyphAt: part.location).y
                    // The last piece's width includes the spacing kerned in after the reference.
                    let ends = NSMaxRange(part) == NSMaxRange(glyphs)
                    let maxX = bounds.maxX - (ends ? ReferenceChip.padding * 2 : 0)
                    let rect = ReferenceChip.rect(textMinX: bounds.minX, textMaxX: maxX,
                                                  baseline: baseline, font: font)
                        .offsetBy(dx: origin.x, dy: origin.y)
                    NSBezierPath(roundedRect: rect, xRadius: ReferenceChip.cornerRadius,
                                 yRadius: ReferenceChip.cornerRadius).fill()
                }
            }
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }
}
