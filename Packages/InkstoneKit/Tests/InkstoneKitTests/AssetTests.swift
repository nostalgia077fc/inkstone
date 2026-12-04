import Foundation
import Testing
@testable import InkstoneKit

@Suite struct AssetTests {
    let chen1 = UUID()
    let chen2 = UUID()
    let sister = UUID()
    let port = UUID()

    var snapshots: [UUID: AssetSnapshot] {
        [chen1: AssetSnapshot(title: "陈默", version: 1, text: "码头搬运工，不爱说话。"),
         chen2: AssetSnapshot(title: "陈默", version: 2, text: "码头搬运工，左手有旧伤。"),
         sister: AssetSnapshot(title: "陈默的妹妹", version: 1, text: "陈静，十六岁。"),
         port: AssetSnapshot(title: "雾港", version: 3, text: "终年起雾的港口城市。")]
    }

    func lookup(_ id: UUID) -> AssetSnapshot? { snapshots[id] }

    @Test func resolveLongestNameWithoutSeparators() {
        let candidates = [AssetMarkers.Candidate(name: "陈默", versionID: chen1),
                          AssetMarkers.Candidate(name: "陈默的妹妹", versionID: sister)]
        let text = AssetMarkers.resolve("让@陈默的妹妹和@陈默在码头见面，邮件 a@b 不动", candidates: candidates)
        #expect(AssetMarkers.references(in: text) == [sister, chen1])
        #expect(text.hasSuffix("在码头见面，邮件 a@b 不动"))
        #expect(AssetExpansion.display(text, lookup: lookup) == "让@陈默的妹妹和@陈默在码头见面，邮件 a@b 不动")
    }

    @Test func resolveKeepsExistingMarkers() {
        let text = "旧的 " + AssetMarkers.marker(chen1) + "，新的 @陈默"
        let resolved = AssetMarkers.resolve(text, candidates: [.init(name: "陈默", versionID: chen2)])
        #expect(AssetMarkers.references(in: resolved) == [chen1, chen2])
    }

    @Test func malformedMarkersStayText() {
        let text = "⟦@不是编号⟧ 和 ⟦@"
        #expect(AssetMarkers.pieces(text) == [.text(text)])
    }

    @Test func partialName() {
        #expect(AssetMarkers.partialName(in: "让@陈", cursor: 3)! == (1, "陈"))
        #expect(AssetMarkers.partialName(in: "让@", cursor: 2)! == (1, ""))
        #expect(AssetMarkers.partialName(in: "@陈 默", cursor: 4) == nil)
        #expect(AssetMarkers.partialName(in: "没有", cursor: 2) == nil)
    }

    @Test func expandsOnceInPlace() {
        let after = [
            ChatMessage(role: .user, text: "在" + AssetMarkers.marker(port) + "，让" + AssetMarkers.marker(chen1) + "出场"),
            ChatMessage(role: .assistant, text: "好的。"),
            ChatMessage(role: .user, text: AssetMarkers.marker(chen1) + "再说一句"),
            ChatMessage(role: .user, text: AssetMarkers.marker(chen2) + "受了伤"),
        ]
        let result = AssetExpansion.expand(before: [], after: after, lookup: lookup)
        #expect(result.preamble == nil)
        #expect(result.messages[0].text.hasPrefix("在@雾港，让@陈默出场\n\n【素材：雾港 · 第 3 版】"))
        #expect(result.messages[0].text.contains("【素材：陈默 · 第 1 版】\n码头搬运工，不爱说话。\n【素材结束】"))
        #expect(result.messages[1].text == "好的。")
        #expect(result.messages[2].text == "@陈默再说一句\n\n（素材「陈默」第 1 版，见前文）")
        // A new version of the same asset is new text: expanded where it is referenced.
        #expect(result.messages[3].text.contains("【素材：陈默 · 第 2 版】"))
        #expect(result.introduced.map(\.versionID) == [port, chen1, chen2])
        #expect(result.introduced.map(\.messageIndex) == [0, 0, 3])
    }

    @Test func assetsBeforeCheckpointMoveAhead() {
        let before = [ChatMessage(role: .user, text: "让" + AssetMarkers.marker(chen1) + "出场"),
                      ChatMessage(role: .assistant, text: "陈默来了。")]
        let after = [ChatMessage(role: .user, text: AssetMarkers.marker(chen1) + "和" + AssetMarkers.marker(port))]
        let result = AssetExpansion.expand(before: before, after: after, lookup: lookup)
        let preamble = try! #require(result.preamble)
        #expect(preamble.contains("（引入于作者的消息「让@陈默出场」）\n【素材：陈默 · 第 1 版】"))
        #expect(result.messages[0].text.contains("（素材「陈默」第 1 版，见前文）"))
        #expect(result.messages[0].text.contains("【素材：雾港 · 第 3 版】"))
        #expect(result.introduced.map(\.beforeCheckpoint) == [true, false])
    }

    @Test func missingAssetsAreNamed() {
        let gone = UUID()
        let result = AssetExpansion.expand(before: [], after: [ChatMessage(role: .user, text: AssetMarkers.marker(gone))],
                                           lookup: lookup)
        #expect(result.messages[0].text == "@（已删除的素材）")
        #expect(result.introduced.isEmpty)
    }

    @Test func compressionMentionsAssetsOnlyWhenPresent() {
        #expect(!Prompts.compression(keepFrom: nil).contains("【素材："))
        #expect(Prompts.compression(keepFrom: nil, hasAssets: true).contains("【素材："))
    }
}
