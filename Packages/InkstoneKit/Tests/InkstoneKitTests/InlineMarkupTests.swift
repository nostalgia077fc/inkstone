import Foundation
import Testing
@testable import InkstoneKit

@Suite struct InlineMarkupTests {
    @Test func parsesBasicStyles() {
        #expect(InlineMarkup.parse("a **b** *c* <u>d</u>") == [
            StyledRun("a "), StyledRun("b", .bold), StyledRun(" "), StyledRun("c", .italic),
            StyledRun(" "), StyledRun("d", .underline),
        ])
    }

    @Test func parsesNestedAndAdjacentStyles() {
        #expect(InlineMarkup.parse("***ab***") == [StyledRun("ab", [.bold, .italic])])
        #expect(InlineMarkup.parse("*a**b**c*") == [
            StyledRun("a", .italic), StyledRun("b", [.italic, .bold]), StyledRun("c", .italic),
        ])
        #expect(InlineMarkup.parse("*a***b**") == [StyledRun("a", .italic), StyledRun("b", .bold)])
        #expect(InlineMarkup.parse("<u>**口音**更重</u>") == [
            StyledRun("口音", [.underline, .bold]), StyledRun("更重", .underline),
        ])
    }

    @Test func leavesUnpairedMarkersLiteral() {
        #expect(InlineMarkup.parse("* 列表项") == [StyledRun("* 列表项")])
        #expect(InlineMarkup.parse("5 * 3 = 15") == [StyledRun("5 * 3 = 15")])
        #expect(InlineMarkup.parse("**未闭合") == [StyledRun("**未闭合")])
        #expect(InlineMarkup.parse("<u>没有结尾") == [StyledRun("<u>没有结尾")])
        #expect(InlineMarkup.parse("a ** b") == [StyledRun("a ** b")])
        #expect(InlineMarkup.parse("****x****") == [StyledRun("****x****")])
    }

    @Test func markersDoNotSpanLines() {
        #expect(InlineMarkup.parse("**a\nb**") == [StyledRun("**a\nb**")])
        #expect(InlineMarkup.parse("**a**\n*b*") == [
            StyledRun("a", .bold), StyledRun("\n"), StyledRun("b", .italic),
        ])
    }

    @Test func escapes() {
        #expect(InlineMarkup.parse(#"\*不是斜体\*"#) == [StyledRun("*不是斜体*")])
        #expect(InlineMarkup.serialize([StyledRun("a*b<u>c\\")]) == #"a\*b\<u>c\\"#)
    }

    @Test func serializeMovesWhitespaceOutsideMarkers() {
        #expect(InlineMarkup.serialize([StyledRun("a "), StyledRun("b ", .bold), StyledRun("c")]) == "a **b** c")
        #expect(InlineMarkup.serialize([StyledRun("x\ny", .italic)]) == "*x*\n*y*")
    }

    @Test func plainModelOutputIsUntouched() {
        let text = "## 标题\n\n- 列表\n* 另一种列表\n\n“引号”与 5 * 3，路径 C:\\x"
        let runs = InlineMarkup.parse(text)
        #expect(runs.map(\.text).joined() == text.replacingOccurrences(of: "\\x", with: "\\x"))
        #expect(runs.allSatisfy { $0.style.isEmpty })
    }

    /// Whatever the editor produces must survive a save / load cycle exactly.
    @Test func randomRoundTrip() {
        var rng = SeededGenerator(seed: 42)
        let alphabet: [Character] = Array("雾港灯塔ab ,，。*\\<u>/\n")
        let styles: [InlineStyle] = [[], .bold, .italic, .underline, [.bold, .italic], [.bold, .underline],
                                     [.italic, .underline], [.bold, .italic, .underline]]
        for _ in 0..<3_000 {
            var runs: [StyledRun] = []
            for _ in 0..<Int.random(in: 1...6, using: &rng) {
                let length = Int.random(in: 1...5, using: &rng)
                let text = String((0..<length).map { _ in alphabet.randomElement(using: &rng)! })
                runs.append(StyledRun(text, styles.randomElement(using: &rng)!))
            }
            let expected = InlineMarkup.normalize(runs)
            let serialized = InlineMarkup.serialize(runs)
            let parsed = InlineMarkup.parse(serialized)
            #expect(parsed == expected, "round trip failed for \(serialized.debugDescription)")
            if parsed != expected { return }
        }
    }
}

/// Deterministic RNG so failures are reproducible.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
