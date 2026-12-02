import Foundation

/// Rough token counts from text, for planning only (meters, compression cut points). Real counts come
/// from the provider's usage report; callers scale these estimates to match it when they can.
public enum TokenEstimate {
    public static func tokens(_ text: String) -> Int {
        var cjk = 0, other = 0
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x2E80...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x2FFFF: cjk += 1
            default: other += 1
            }
        }
        return Int((Double(cjk) * 0.9 + Double(other) / 3.8).rounded(.up))
    }
}
