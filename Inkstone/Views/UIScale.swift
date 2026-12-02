import SwiftUI

/// Two independent text sizes:
/// - `replyFontSize`: model replies (the reading text).
/// - `uiFontSize`: everything else in the main window — sidebar, the author's messages, the composer,
///   message toolbars, the branch map and branch list, the editor chrome. Icon buttons and map nodes
///   scale with it too.
enum TextSizes {
    static let range: ClosedRange<Double> = 12...25
    static let defaultUI = 13.0
    static let defaultReply = 15.0
}

extension EnvironmentValues {
    /// `uiFontSize / 13`: 1 at the default size.
    @Entry var uiScale: CGFloat = 1
    /// Review mode: the centre column shows only the author's messages (minimal) and reply text.
    @Entry var reviewMode = false
}

/// Scaled stand-ins for the system text styles (base sizes are macOS's).
enum UIText {
    case body, callout, subheadline, caption, caption2, headline

    var baseSize: CGFloat {
        switch self {
        case .body, .headline: 13
        case .callout: 12
        case .subheadline: 11
        case .caption, .caption2: 10
        }
    }

    var weight: Font.Weight { self == .headline ? .semibold : .regular }
}

private struct UIFontModifier: ViewModifier {
    @Environment(\.uiScale) private var scale
    let style: UIText
    let weight: Font.Weight?

    func body(content: Content) -> some View {
        content.font(.system(size: style.baseSize * scale, weight: weight ?? style.weight))
    }
}

extension View {
    func uiFont(_ style: UIText, weight: Font.Weight? = nil) -> some View {
        modifier(UIFontModifier(style: style, weight: weight))
    }

    /// Applies the UI text size to a whole window: sets `uiScale` and the default font.
    func uiTextSize(_ size: Double) -> some View {
        let scale = CGFloat(size / TextSizes.defaultUI)
        return environment(\.uiScale, scale)
            .font(.system(size: CGFloat(size)))
    }
}
