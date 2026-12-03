import Foundation
@testable import InkstoneKit

/// Test manuscript: chapter three of the 雾港 mystery (see Tools/make_seed.py, 「第三章：房东登场」).
///
/// The replies are the seed conversation's; the author's own lines are written for these tests. Story:
/// the author writes an opening, collects the starred Opus reply whole, then collects one sentence from the
/// DeepSeek 克制版 reply, and edits from there.
enum ChapterThree {
    static let conversationID = UUID(uuidString: "00000000-0000-0000-0000-0000000000C3")!
    static let conversationTitle = "第三章：房东登场"
    static let t0 = Date(timeIntervalSinceReferenceDate: 818_000_000)  // 2026-12-03, roughly

    /// The author's opening, typed into the empty chapter.
    static let opening = """
    第三章　房东

    汽笛声又响了一次，这回是两长一短。
    """

    /// 「渔民口音」 (Opus, starred): collected whole.
    static let opusReply = """
    雨把灯塔街泡软了。林砚秋拖着箱子走到十七号门口，杂货铺的灯还亮着，玻璃上全是水汽。

    他敲了两下。里面先是咂嘴的声音，然后门开了。

    “林家的。”祁老三说。他的口音比三年前更重，尾音往下沉，像船底刮过礁石，“雨大，进来。”

    铺子里有一股鱼腥和煤油混在一起的味道。祁老三弯腰去够柜台下面的钥匙，林砚秋看见他后颈上有一道新结的疤。

    “你娘那屋，”祁老三把钥匙放在柜台上，没有递过来，“还是你娘那屋。”

    林砚秋拿起钥匙。钥匙上缠着一根红线，是他母亲的习惯。

    “谁缠的？”

    祁老三咂了一下嘴。“一直就缠着。”

    楼梯第七级响了。林砚秋在第八级上停下来，回头看。祁老三还站在柜台后面，手按在钥匙原来放的地方，像是按着一只随时会跑掉的东西。
    """
    static let opusNode = UUID(uuidString: "00000000-0000-0000-0000-00000000A003")!
    static var opusSource: ParagraphSource {
        ParagraphSource(nodeID: opusNode, conversationID: conversationID, conversationTitle: conversationTitle,
                        model: "claude-opus-5-5", collectedAt: t0.addingTimeInterval(60), originalText: "")
    }

    /// One sentence selected from the DeepSeek 克制版 reply.
    static let deepseekSelection = "柜台上摆着两只茶杯。林砚秋看了一眼，祁老三也看了一眼，谁都没提。"
    static let deepseekNode = UUID(uuidString: "00000000-0000-0000-0000-00000000D002")!
    static var deepseekSource: ParagraphSource {
        ParagraphSource(nodeID: deepseekNode, conversationID: conversationID, conversationTitle: conversationTitle,
                        model: "deepseek-flash", collectedAt: t0.addingTimeInterval(180), originalText: "")
    }

    /// The chapter after the opening, the whole Opus reply, and the DeepSeek sentence placed after the shop paragraph.
    static func assembled() -> ManuscriptBody {
        var body = ManuscriptBody(plainText: opening)
        body.collect(opusReply, from: opusSource)
        // After 「铺子里有一股鱼腥……新结的疤。」 (index 5).
        body.collect(deepseekSelection, from: deepseekSource, at: 6)
        return body
    }
    // Indices in `assembled()`:
    //  0 第三章　房东                         author
    //  1 汽笛声又响了一次……                    author
    //  2 雨把灯塔街泡软了……                    opus
    //  3 他敲了两下……                          opus
    //  4 “林家的。”祁老三说……                 opus
    //  5 铺子里有一股鱼腥……                    opus
    //  6 柜台上摆着两只茶杯……                  deepseek
    //  7 “你娘那屋，”……                       opus
    //  8 林砚秋拿起钥匙……                      opus
    //  9 “谁缠的？”                            opus
    // 10 祁老三咂了一下嘴……                    opus
    // 11 楼梯第七级响了……                      opus
}

extension ManuscriptBody {
    /// Changes the editor's lines and reconciles, as the editor would after an edit.
    func editing(_ change: (inout [String]) -> Void) -> ManuscriptBody {
        var lines = paragraphs.map(\.text)
        change(&lines)
        return ManuscriptBody(paragraphs: ParagraphReconciler.reconcile(paragraphs, editedText: lines.joined(separator: "\n")))
    }
}
