import AppKit

/// Which typeface family a stretch of text should use.
enum ScriptClass: Equatable {
    case latin, chinese, japanese, korean
}

/// Reply fonts. With 书卷字体 on, each script gets a reading serif: Songti for Chinese, Tiempos Text
/// (if installed, else Apple's New York) for Latin / Greek / Cyrillic, Hiragino Mincho for Japanese,
/// Nanum Myeongjo for Korean. Off: the system font everywhere.
struct ReplyTypography {
    let size: CGFloat
    let bookFonts: Bool

    static let latinSerifName: String = latinSerif(size: 13).familyName == "Tiempos Text" ? "Tiempos" : "New York"

    static func latinSerif(size: CGFloat) -> NSFont {
        if let tiempos = NSFontManager.shared.font(withFamily: "Tiempos Text", traits: [], weight: 5, size: size) {
            return tiempos
        }
        let descriptor = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif)
        return descriptor.flatMap { NSFont(descriptor: $0, size: size) } ?? .systemFont(ofSize: size)
    }

    func font(for script: ScriptClass) -> NSFont {
        guard bookFonts else { return .systemFont(ofSize: size) }
        switch script {
        case .latin: return Self.latinSerif(size: size)
        case .chinese: return NSFont(name: "STSongti-SC-Regular", size: size) ?? Self.latinSerif(size: size)
        case .japanese: return NSFont(name: "HiraMinProN-W3", size: size) ?? NSFont(name: "STSongti-SC-Regular", size: size)!
        case .korean: return NSFont(name: "NanumMyeongjo", size: size) ?? NSFont(name: "AppleMyungjo", size: size) ?? .systemFont(ofSize: size)
        }
    }

    /// Font used for line metrics and non-text decorations.
    var baseFont: NSFont { font(for: .latin) }

    func scaled(_ factor: CGFloat) -> ReplyTypography {
        ReplyTypography(size: size * factor, bookFonts: bookFonts)
    }

    // MARK: Script segmentation

    /// The CJK flavour of a whole text: kana → Japanese, Hangul → Korean, otherwise Chinese.
    static func cjkClass(for text: String) -> ScriptClass {
        var sawKana = false, sawHangul = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: sawKana = true
            case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F: sawHangul = true
            default: break
            }
            if sawKana { return .japanese }
        }
        return sawHangul ? .korean : .chinese
    }

    private enum CharClass { case script(ScriptClass), neutral }

    private static func classify(_ character: Character, cjk: ScriptClass) -> CharClass {
        guard let scalar = character.unicodeScalars.first else { return .neutral }
        switch scalar.value {
        case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F:
            return .script(.korean)
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F:
            return .script(.japanese)
        case 0x3000...0x303F, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFE30...0xFE4F,
             0xFF00...0xFF65, 0xFFA0...0xFFEF, 0x20000...0x2FA1F:
            return .script(cjk)
        // Quotes, dashes, ellipsis, middle dot: follow the surrounding text.
        case 0x2010...0x2027, 0x00B7:
            return .neutral
        default:
            return character.isWhitespace ? .neutral : .script(.latin)
        }
    }

    /// Splits text into runs that share a script. Neutral characters join the preceding script
    /// (or the following one at the start of the text).
    static func segments(_ text: String, cjk: ScriptClass) -> [(text: String, script: ScriptClass)] {
        let characters = Array(text)
        let classes = characters.map { classify($0, cjk: cjk) }
        var resolved: [ScriptClass] = []
        resolved.reserveCapacity(characters.count)
        var previous: ScriptClass?
        for (index, kind) in classes.enumerated() {
            switch kind {
            case let .script(script):
                resolved.append(script)
                previous = script
            case .neutral:
                // Opening quotes / dashes lean towards what follows; the rest towards what precedes.
                let next = classes[(index + 1)...].lazy.compactMap { if case let .script(s) = $0 { s } else { nil } }.first
                let opening = "“‘(（「『".contains(characters[index])
                resolved.append((opening ? next ?? previous : previous ?? next) ?? .latin)
            }
        }
        var result: [(text: String, script: ScriptClass)] = []
        for (character, script) in zip(characters, resolved) {
            if let last = result.last, last.script == script {
                result[result.count - 1].text.append(character)
            } else {
                result.append((String(character), script))
            }
        }
        return result
    }
}
