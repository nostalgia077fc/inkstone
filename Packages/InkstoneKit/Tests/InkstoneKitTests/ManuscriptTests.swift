import Foundation
import Testing
@testable import InkstoneKit

// Feasibility tests for plan A2: a chapter stored as one JSON value holding its paragraphs, each with an optional
// source. Test content: `ChapterThree` (ManuscriptFixtures.swift) and TestData/Manuscript.

@Suite struct ManuscriptCollectTests {
    @Test func collectsWholeReplyAsSourcedParagraphs() {
        let body = ChapterThree.assembled()
        #expect(body.paragraphs.count == 12)
        #expect(body.paragraphs[0...1].allSatisfy { $0.source == nil })
        let opus = body.paragraphs.filter { $0.source?.nodeID == ChapterThree.opusNode }
        #expect(opus.count == 9)
        #expect(opus.allSatisfy { $0.source?.originalText == $0.text && !$0.isEdited })
        #expect(opus.first?.text.hasPrefix("雨把灯塔街泡软了") == true)
    }

    @Test func collectsSelectionAtPosition() {
        let body = ChapterThree.assembled()
        #expect(body.paragraphs[5].text.hasPrefix("铺子里有一股鱼腥"))
        #expect(body.paragraphs[6].text == ChapterThree.deepseekSelection)
        #expect(body.paragraphs[6].source?.model == "deepseek-flash")
        #expect(body.paragraphs[7].text.hasPrefix("“你娘那屋，”"))
    }

    @Test func blankLinesAndIndentationDoNotMakeParagraphs() {
        var body = ManuscriptBody()
        body.collect("\n\n  第一段。  \n\n\n第二段。\r\n\n", from: ChapterThree.opusSource)
        #expect(body.paragraphs.map(\.text) == ["第一段。", "第二段。"])
    }

    @Test func upgradesExistingPlainTextChapters() throws {
        for name in ["01-雨夜.md", "02-灯塔街.md"] {
            let file = try String(contentsOf: testDataURL(name), encoding: .utf8)
            var lines = file.components(separatedBy: "\n")
            let title = String(lines.removeFirst().dropFirst(2))  // "# 第一章　雨夜"
            let body = ManuscriptBody(plainText: lines.joined(separator: "\n"))
            #expect(body.paragraphs.allSatisfy { $0.source == nil })
            // Export reproduces the original file exactly.
            #expect(ManuscriptExport.chapter(title: title, body: body, as: .markdown) == file)
        }
    }
}

@Suite struct ManuscriptReconcileTests {
    let base = ChapterThree.assembled()
    var ids: [UUID] { base.paragraphs.map(\.id) }

    @Test func unchangedTextKeepsEverything() {
        let after = base.editing { _ in }
        #expect(after == base)
    }

    @Test func wordingChangeKeepsIdentityAndMarksEdited() {
        let after = base.editing { $0[4] = "“林家的。”祁老三说。他的口音比三年前重了，尾音往下沉，像船底刮过礁石，“雨大，进来。”" }
        #expect(after.paragraphs.map(\.id) == ids)
        #expect(after.paragraphs[4].source?.nodeID == ChapterThree.opusNode)
        #expect(after.paragraphs[4].isEdited)
        #expect(after.paragraphs.enumerated().filter { $0.element.isEdited }.map(\.offset) == [4])
    }

    @Test func shortDialogueEditKeepsIdentity() {
        let after = base.editing { $0[9] = "“谁缠的红线？”" }
        #expect(after.paragraphs[9].id == ids[9])
        #expect(after.paragraphs[9].isEdited)
    }

    @Test func revertingAnEditClearsTheMark() {
        let edited = base.editing { $0[8] = "林砚秋拿起钥匙。钥匙上缠着一根红线。" }
        #expect(edited.paragraphs[8].isEdited)
        let reverted = edited.editing { $0[8] = base.paragraphs[8].text }
        #expect(reverted == base)
    }

    @Test func insertedAuthorParagraphHasNoSource() {
        let after = base.editing { $0.insert("林砚秋没有回答。", at: 8) }
        #expect(after.paragraphs.count == 13)
        #expect(after.paragraphs[8].source == nil)
        #expect(after.paragraphs.filter { $0.source == nil }.count == 3)
        var expected = ids
        expected.insert(after.paragraphs[8].id, at: 8)
        #expect(after.paragraphs.map(\.id) == expected)
    }

    @Test func deletedParagraphDisappears() {
        let after = base.editing { $0.remove(at: 3) }
        var expected = ids
        expected.remove(at: 3)
        #expect(after.paragraphs.map(\.id) == expected)
        #expect(!after.paragraphs.contains { $0.isEdited })
    }

    @Test func splitParagraphKeepsSourceOnBothHalves() {
        let after = base.editing {
            $0[11] = "楼梯第七级响了。林砚秋在第八级上停下来，回头看。"
            $0.insert("祁老三还站在柜台后面，手按在钥匙原来放的地方，像是按着一只随时会跑掉的东西。", at: 12)
        }
        #expect(after.paragraphs.count == 13)
        let halves = after.paragraphs[11...12]
        #expect(halves.allSatisfy { $0.source?.nodeID == ChapterThree.opusNode && $0.isEdited })
        #expect(halves.map(\.id).filter { $0 == ids[11] }.count == 1)  // one half keeps the identity
    }

    @Test func mergedParagraphsKeepOneSource() {
        let after = base.editing {
            $0[9] = "“谁缠的？”祁老三咂了一下嘴。“一直就缠着。”"
            $0.remove(at: 10)
        }
        #expect(after.paragraphs.count == 11)
        #expect(after.paragraphs[9].source?.nodeID == ChapterThree.opusNode)
        #expect([ids[9], ids[10]].contains(after.paragraphs[9].id))
        #expect(after.paragraphs[10].id == ids[11])
    }

    @Test func mergingDifferentSourcesKeepsTheLargerShare() {
        let after = base.editing {
            $0[5] += $0[6]
            $0.remove(at: 6)
        }
        #expect(after.paragraphs[5].source?.nodeID == ChapterThree.opusNode)
        #expect(!after.paragraphs.contains { $0.source?.nodeID == ChapterThree.deepseekNode })
    }

    @Test func movedParagraphKeepsIdentityAndIsNotEdited() {
        let after = base.editing { $0.insert($0.remove(at: 6), at: 8) }  // teacups after the key
        #expect(after.paragraphs[8].id == ids[6])
        #expect(after.paragraphs[8].source?.nodeID == ChapterThree.deepseekNode)
        #expect(!after.paragraphs.contains { $0.isEdited })
        #expect(Set(after.paragraphs.map(\.id)) == Set(ids))
    }

    @Test func movedAndEditedParagraphKeepsSourceButNotIdentity() {
        let after = base.editing {
            let teacups = $0.remove(at: 6)
            $0.insert(teacups.replacingOccurrences(of: "谁都没提", with: "谁也没提"), at: 10)
        }
        let moved = after.paragraphs[10]
        #expect(moved.source?.nodeID == ChapterThree.deepseekNode)
        #expect(moved.isEdited)
        #expect(moved.id != ids[6])  // known limitation: a moved paragraph that also changed gets a new id
    }

    @Test func rewrittenParagraphBecomesTheAuthors() {
        let after = base.editing { $0[2] = "那天晚上的雨下得很大，街上一个人也没有。" }
        #expect(after.paragraphs[2].source == nil)
        #expect(after.paragraphs[2].id != ids[2])
    }

    @Test func renamingACharacterEverywhereKeepsAllSources() {
        let after = base.editing { lines in
            lines = lines.map { $0.replacingOccurrences(of: "祁老三", with: "祁老四") }
        }
        #expect(after.paragraphs.map(\.id) == ids)
        #expect(after.paragraphs.map(\.source?.nodeID) == base.paragraphs.map(\.source?.nodeID))
        #expect(after.paragraphs.filter(\.isEdited).count == 6)
    }

    @Test func duplicateLinesStayInOrder() {
        var body = ManuscriptBody(plainText: "“回来了。”\n“回来了。”\n他没接箱子。")
        let original = body.paragraphs.map(\.id)
        body = body.editing { $0.insert("“回来了。”", at: 2) }
        #expect(Array(body.paragraphs.map(\.id).prefix(2)) == Array(original.prefix(2)))
        #expect(body.paragraphs[3].id == original[2])
    }

    @Test func emptyLinesTypedInTheEditorAreIgnored() {
        let text = base.paragraphs.map(\.text).joined(separator: "\n\n\n")
        #expect(ParagraphReconciler.reconcile(base.paragraphs, editedText: text) == base.paragraphs)
    }

    @Test func clearingEverythingAndTypingAnew() {
        let after = ParagraphReconciler.reconcile(base.paragraphs, editedText: "重新开始。")
        #expect(after.count == 1)
        #expect(after[0].source == nil)
        #expect(ParagraphReconciler.reconcile(base.paragraphs, editedText: "").isEmpty)
    }
}

@Suite struct ManuscriptStorageTests {
    @Test func roundTripsThroughJSON() throws {
        let body = ChapterThree.assembled().editing { $0[4] += "（改）" }
        let json = try body.jsonString()
        #expect(try ManuscriptBody(jsonString: json) == body)
    }

    @Test func readsOlderAndNewerJSON() throws {
        // Written by a hypothetical later version: unknown keys must not break reading.
        let json = """
        {"format": 2, "wordCountGoal": 3000,
         "sources": [{"nodeID": "00000000-0000-0000-0000-00000000A003", "conversationTitle": "已删除的对话",
                      "model": "claude-opus-5-5", "collectedAt": 818000000, "tokens": 12}],
         "paragraphs": [
          {"id": "00000000-0000-0000-0000-000000000001", "text": "第一段。", "pinned": true},
          {"id": "00000000-0000-0000-0000-000000000002", "text": "第二段。", "source": 0, "original": "第二段"},
          {"id": "00000000-0000-0000-0000-000000000003", "text": "第三段。", "source": 0},
          {"id": "00000000-0000-0000-0000-000000000004", "text": "第四段。", "source": 7}
        ]}
        """
        let body = try ManuscriptBody(jsonString: json)
        #expect(body.format == 2)
        #expect(body.paragraphs.count == 4)
        #expect(body.paragraphs[1].source?.conversationTitle == "已删除的对话")  // source outlives its reply
        #expect(body.paragraphs[1].isEdited)
        #expect(body.paragraphs[2].source != nil && !body.paragraphs[2].isEdited)
        #expect(body.paragraphs[3].source == nil)  // damaged reference: keep the text, drop the source
        #expect(try ManuscriptBody(jsonString: "{}").paragraphs.isEmpty)
    }

    @Test func storesEachSourceOnceAndOriginalsOnlyWhenEdited() throws {
        let body = ChapterThree.assembled().editing { $0[4] += "（改）" }
        let stored = try JSONSerialization.jsonObject(with: Data(body.jsonString().utf8)) as? [String: Any]
        #expect((stored?["sources"] as? [Any])?.count == 2)  // the Opus reply and the DeepSeek selection
        let paragraphs = stored?["paragraphs"] as? [[String: Any]] ?? []
        #expect(paragraphs.indices.filter { paragraphs[$0]["original"] != nil } == [4])
    }
}

@Suite struct ManuscriptHistoryTests {
    let t0 = ChapterThree.t0

    @Test func recordsAndSkipsIdenticalAutoSnapshots() {
        var history = ManuscriptHistory()
        let body = ChapterThree.assembled()
        #expect(history.record(.collect, body: body, at: t0) != nil)
        #expect(history.record(.auto, body: body, at: t0 + 200) == nil)
        #expect(history.record(.milestone, body: body, at: t0 + 300, note: "初稿") != nil)  // always kept
        #expect(history.revisions.map(\.kind) == [.collect, .milestone])
    }

    @Test func restoreAppendsInsteadOfRewriting() throws {
        var history = ManuscriptHistory()
        let first = ChapterThree.assembled()
        let second = first.editing { $0.remove(at: 1) }
        let firstID = try #require(history.record(.milestone, body: first, at: t0, note: "初稿")?.id)
        history.record(.auto, body: second, at: t0 + 600)

        let restored = history.restore(firstID, at: t0 + 900)
        #expect(restored == first)
        #expect(history.revisions.count == 3)
        #expect(history.latest?.kind == .restore)
        #expect(history.latest?.restoredFrom == firstID)
        #expect(history.revisions[1].snapshot == second)  // nothing earlier changed
        #expect(history.restore(UUID(), at: t0) == nil)
    }

    @Test func autoSnapshotWaitsForAPause() {
        var history = ManuscriptHistory()
        #expect(!history.autoSnapshotDue(lastEdit: nil, now: t0))
        #expect(!history.autoSnapshotDue(lastEdit: t0, now: t0 + 60))
        #expect(history.autoSnapshotDue(lastEdit: t0, now: t0 + 120))
        history.record(.auto, body: ChapterThree.assembled(), at: t0 + 120)
        #expect(!history.autoSnapshotDue(lastEdit: t0, now: t0 + 600))  // nothing new since
        #expect(history.autoSnapshotDue(lastEdit: t0 + 700, now: t0 + 900))
    }
}

@Suite struct ManuscriptExportTests {
    @Test func exportsMarkdownAndPlainText() {
        var body = ManuscriptBody(plainText: "他看见**两只**茶杯。\n＊\n<u>一直</u>就缠着。")
        body.collect("钥匙是*温的*。", from: ChapterThree.opusSource)
        #expect(ManuscriptExport.chapter(title: "第三章", body: body, as: .markdown)
                == "# 第三章\n\n他看见**两只**茶杯。\n\n＊\n\n<u>一直</u>就缠着。\n\n钥匙是*温的*。\n")
        #expect(ManuscriptExport.chapter(title: "第三章", body: body, as: .plainText)
                == "第三章\n\n他看见两只茶杯。\n\n＊\n\n一直就缠着。\n\n钥匙是温的。\n")
    }

    @Test func exportsProjectInChapterOrder() {
        let chapters = [("一", ManuscriptBody(plainText: "甲")), ("二", ManuscriptBody(plainText: "乙"))]
        #expect(ManuscriptExport.project(chapters.map { (title: $0.0, body: $0.1) }, as: .markdown)
                == "# 一\n\n甲\n\n# 二\n\n乙\n")
    }
}

/// Sizes and timings for a long chapter. Prints its measurements; the limits are generous (debug build, CI machines).
@Suite struct ManuscriptScaleTests {
    /// About 600 paragraphs and 20 000 characters, mostly collected.
    static func longChapter() -> ManuscriptBody {
        var body = ManuscriptBody()
        let replies = ManuscriptBody.splitParagraphs(ChapterThree.opusReply)
        for round in 0..<57 {
            body.collect(replies.map { "\($0)（\(round)）" }.joined(separator: "\n\n"), from: ChapterThree.opusSource)
            body.paragraphs.append(ManuscriptParagraph(text: "作者补的第\(round)段：林砚秋记下了时间。"))
        }
        return body
    }

    @Test func longChapterStaysSmallAndFast() throws {
        let body = Self.longChapter()
        let characters = body.paragraphs.reduce(0) { $0 + $1.text.count }
        let clock = ContinuousClock()

        var json = ""
        let encode = try clock.measure { json = try body.jsonString() }
        let decode = try clock.measure { _ = try ManuscriptBody(jsonString: json) }

        var oneEdit = body.paragraphs.map(\.text)
        oneEdit[150] += "又响了一声。"
        let oneEditTime = clock.measure { _ = ParagraphReconciler.reconcile(body.paragraphs, newLines: oneEdit) }

        let renamed = body.paragraphs.map { $0.text.replacingOccurrences(of: "祁老三", with: "祁老四") }
        var renamedResult: [ManuscriptParagraph] = []
        let renameTime = clock.measure { renamedResult = ParagraphReconciler.reconcile(body.paragraphs, newLines: renamed) }

        var history = ManuscriptHistory()
        for index in 0..<500 {
            history.record(.auto, body: index.isMultiple(of: 2) ? body : body.editing { $0[0] += "。" },
                           at: ChapterThree.t0 + Double(index * 130))
        }
        let historyBytes = try JSONEncoder().encode(history).count
        if let dump = ProcessInfo.processInfo.environment["A2_DUMP"] {
            try json.write(toFile: dump + "/chapter.json", atomically: true, encoding: .utf8)
            try JSONEncoder().encode(history).write(to: URL(fileURLWithPath: dump + "/history.json"))
        }

        print("""
        [A2] 段落 \(body.paragraphs.count)，字数 \(characters)，JSON \(json.utf8.count / 1024) KB
        [A2] 编码 \(encode)，解码 \(decode)
        [A2] 改一段后对齐 \(oneEditTime)，全文替换人名后对齐 \(renameTime)
        [A2] 500 个快照共 \(historyBytes / 1024 / 1024) MB（未压缩）
        """)
        #expect(body.paragraphs.count > 500 && characters > 20_000)
        #expect(renamedResult.map(\.id) == body.paragraphs.map(\.id))
        #expect(oneEditTime < .milliseconds(200))
        #expect(renameTime < .seconds(3))
        #expect(encode < .milliseconds(500) && decode < .milliseconds(500))
    }
}

private func testDataURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()  // InkstoneKit
        .deletingLastPathComponent().deletingLastPathComponent()  // repository
        .appendingPathComponent("TestData/Manuscript/雾港/\(name)")
}
