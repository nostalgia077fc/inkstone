import AppKit
import SwiftMath
import SwiftUI

/// LaTeX math → image, via SwiftMath (native typesetting, no web view). Results are cached: replies
/// re-render on every streaming update.
@MainActor
enum MathRenderer {
    struct Rendered {
        let image: NSImage
        /// Distance from the image's bottom edge to the math baseline.
        let descent: CGFloat
    }

    private struct Key: Hashable {
        let latex: String
        let size: CGFloat
        let dark: Bool
        let display: Bool
    }

    private static var cache: [Key: Rendered?] = [:]

    static func render(_ latex: String, size: CGFloat, dark: Bool, display: Bool) -> Rendered? {
        let key = Key(latex: latex, size: size, dark: dark, display: display)
        if let cached = cache[key] { return cached }
        var math = MathImage(latex: latex, fontSize: size,
                             textColor: dark ? NSColor(white: 0.92, alpha: 1) : NSColor(white: 0.1, alpha: 1),
                             labelMode: display ? .display : .text, textAlignment: .left)
        math.font = .latinModernFont
        let (error, image, layout) = math.asImage()
        let result: Rendered? = if error == nil, let image, let layout, image.size.width > 0 {
            Rendered(image: image, descent: layout.descent)
        } else {
            nil
        }
        if cache.count > 2_000 { cache.removeAll() }
        cache[key] = result
        return result
    }
}

/// A display formula on its own line; scrolls sideways when wider than the column.
struct DisplayMathView: View {
    let latex: String
    let closed: Bool
    let fontSize: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if closed, let rendered = MathRenderer.render(latex, size: fontSize * 1.1, dark: colorScheme == .dark, display: true) {
            let image = Image(nsImage: rendered.image).padding(.vertical, fontSize * 0.2)
            // Centred when it fits; scrolls sideways when wider than the column.
            ViewThatFits(in: .horizontal) {
                image.frame(maxWidth: .infinity)
                ScrollView(.horizontal, showsIndicators: false) { image }
            }
            .help(latex)
        } else {
            // Still streaming, or not valid LaTeX: show the source.
            VStack(alignment: .leading, spacing: 4) {
                Text(latex)
                    .font(.system(size: fontSize * 0.85, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if closed {
                    Text("公式无法渲染，显示原文").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
