import AppKit
import InkstoneKit
import Observation
import SwiftUI

extension NSAttributedString.Key {
    /// Semantic style flags. Fonts are derived from these, so a font without a real italic face
    /// (e.g. Songti) still gets a visible slant.
    static let inkBold = NSAttributedString.Key("app.inkstone.bold")
    static let inkItalic = NSAttributedString.Key("app.inkstone.italic")
}

/// Owns the NSTextView and translates between it and Inkstone's inline markup.
@Observable
final class RichTextController {
    /// Styles active at the caret / across the whole selection (drives the B / I / U buttons).
    private(set) var activeStyles: InlineStyle = []
    private(set) var isModified = false
    private(set) var characterCount = 0

    @ObservationIgnored weak var textView: NSTextView? {
        // Deferred: this is set from makeNSView, during a SwiftUI update.
        didSet { if let pending { pendingMarkup = nil; DispatchQueue.main.async { self.load(pending) } } }
    }
    @ObservationIgnored private var pendingMarkup: String?
    private var pending: String? { pendingMarkup }
    @ObservationIgnored private var original = ""
    @ObservationIgnored private var typography = ReplyTypography(size: 15, bookFonts: false)
    @ObservationIgnored var onCancel: () -> Void = {}

    // MARK: Fonts and attributes

    func configure(bookFonts: Bool, size: Double) {
        typography = ReplyTypography(size: CGFloat(size), bookFonts: bookFonts)
    }

    private var fontSize: CGFloat { typography.size }

    private var baseFont: NSFont {
        typography.baseFont
    }

    var baseAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = fontSize * 0.45
        paragraph.paragraphSpacing = fontSize * 0.3
        return [.font: baseFont, .foregroundColor: NSColor.textColor, .paragraphStyle: paragraph]
    }

    private func attributes(for style: InlineStyle) -> [NSAttributedString.Key: Any] {
        var attributes = baseAttributes
        if style.contains(.bold) {
            attributes[.font] = NSFontManager.shared.convert(baseFont, toHaveTrait: .boldFontMask)
            attributes[.inkBold] = true
        }
        if style.contains(.italic) {
            attributes[.obliqueness] = InlineMarkup.italicSkew
            attributes[.inkItalic] = true
        }
        if style.contains(.underline) {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        return attributes
    }

    private static func style(of attributes: [NSAttributedString.Key: Any]) -> InlineStyle {
        var style: InlineStyle = []
        if attributes[.inkBold] as? Bool == true { style.insert(.bold) }
        if attributes[.inkItalic] as? Bool == true { style.insert(.italic) }
        if let underline = attributes[.underlineStyle] as? Int, underline != 0 { style.insert(.underline) }
        return style
    }

    // MARK: Loading and saving

    func load(_ markup: String) {
        guard textView != nil else {
            pendingMarkup = markup
            return
        }
        original = markup
        let content = NSMutableAttributedString()
        for run in InlineMarkup.parse(markup) {
            content.append(NSAttributedString(string: run.text, attributes: attributes(for: run.style)))
        }
        guard let textView else { return }
        textView.textStorage?.setAttributedString(content)
        textView.typingAttributes = baseAttributes
        textView.undoManager?.removeAllActions()
        textView.setSelectedRange(NSRange(location: content.length, length: 0))
        applyScriptFonts()
        textDidChange()
    }

    /// With book fonts, give every stretch the font for its script (Songti / New York / Mincho…),
    /// keeping bold. Italic is drawn with obliqueness, so it survives font changes.
    private func applyScriptFonts() {
        guard typography.bookFonts, let textView, let storage = textView.textStorage,
              !textView.hasMarkedText() else { return }   // never disturb an IME composition
        let string = storage.string as NSString
        let cjk = ReplyTypography.cjkClass(for: storage.string)
        var changes: [(NSRange, NSFont)] = []
        storage.enumerateAttribute(.inkBold, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            let bold = value as? Bool == true
            var location = range.location
            for segment in ReplyTypography.segments(string.substring(with: range), cjk: cjk) {
                let length = (segment.text as NSString).length
                var font = typography.font(for: segment.script)
                if bold { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
                changes.append((NSRange(location: location, length: length), font))
                location += length
            }
        }
        storage.beginEditing()
        for (range, font) in changes where (storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont) != font {
            storage.addAttribute(.font, value: font, range: range)
        }
        storage.endEditing()
    }

    /// The edited text in storage format.
    func markup() -> String {
        guard let storage = textView?.textStorage else { return original }
        var runs: [StyledRun] = []
        storage.enumerateAttributes(in: NSRange(location: 0, length: storage.length)) { attributes, range, _ in
            runs.append(StyledRun(storage.attributedSubstring(from: range).string, Self.style(of: attributes)))
        }
        return InlineMarkup.serialize(runs)
    }

    // MARK: Formatting

    func toggle(_ style: InlineStyle) {
        guard let textView, let storage = textView.textStorage else { return }
        let range = textView.selectedRange()
        if range.length == 0 {
            var current = Self.style(of: textView.typingAttributes)
            current.formSymmetricDifference(style)
            textView.typingAttributes = attributes(for: current)
            refreshActiveStyles()
            return
        }
        let applying = !coverage(of: range, in: storage).contains(style)
        guard textView.shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        storage.enumerateAttributes(in: range) { attributes, subrange, _ in
            var runStyle = Self.style(of: attributes)
            if applying { runStyle.formUnion(style) } else { runStyle.subtract(style) }
            storage.setAttributes(self.attributes(for: runStyle), range: subrange)
        }
        storage.endEditing()
        textView.didChangeText()
        applyScriptFonts()
        refreshActiveStyles()
    }

    /// Styles present across every character of `range`.
    private func coverage(of range: NSRange, in storage: NSTextStorage) -> InlineStyle {
        var common: InlineStyle = [.bold, .italic, .underline]
        storage.enumerateAttributes(in: range) { attributes, _, _ in
            common.formIntersection(Self.style(of: attributes))
        }
        return common
    }

    func refreshActiveStyles() {
        guard let textView, let storage = textView.textStorage else { return }
        let range = textView.selectedRange()
        activeStyles = range.length == 0
            ? Self.style(of: textView.typingAttributes)
            : coverage(of: range, in: storage)
    }

    func textDidChange() {
        applyScriptFonts()
        let text = textView?.string ?? ""
        characterCount = text.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count
        isModified = markup() != original
        refreshActiveStyles()
    }

    func focus() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
    }
}

/// NSTextView wrapped for SwiftUI. Paste is always plain text (formatting comes only from B / I / U).
struct RichTextEditor: NSViewRepresentable {
    let controller: RichTextController

    func makeNSView(context: Context) -> NSScrollView {
        let textView = InkTextView(usingTextLayoutManager: true)
        textView.controller = controller
        textView.isRichText = true
        textView.allowsUndo = true
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.usesRuler = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.drawsBackground = false
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.autohidesScrollers = true

        controller.textView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let controller: RichTextController
        init(controller: RichTextController) { self.controller = controller }

        func textDidChange(_ notification: Notification) { controller.textDidChange() }
        func textViewDidChangeSelection(_ notification: Notification) { controller.refreshActiveStyles() }
    }
}

final class InkTextView: NSTextView {
    weak var controller: RichTextController?
    private let columnWidth: CGFloat = 720

    /// Keep a comfortable reading column centred in wide windows.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let side = max(28, (newSize.width - columnWidth) / 2)
        if textContainerInset.width != side {
            textContainerInset = NSSize(width: side, height: 24)
        }
    }

    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "b": controller?.toggle(.bold); return true
            case "i": controller?.toggle(.italic); return true
            case "u": controller?.toggle(.underline); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        controller?.onCancel()
    }
}
