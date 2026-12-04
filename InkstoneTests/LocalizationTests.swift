import Foundation
import InkstoneKit
import Testing
@testable import Inkstone

/// The interface is localized with Localizable.xcstrings: Chinese is the source language, English
/// the translation. Tests run in zh-Hans (see the scheme), so the English table is checked directly.
struct LocalizationTests {
    private var english: Bundle? {
        Bundle.main.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:))
    }

    @Test func englishTableShipsWithTheApp() throws {
        let english = try #require(english)
        #expect(english.localizedString(forKey: "主稿", value: nil, table: nil) == "Manuscript")
        #expect(english.localizedString(forKey: "服务商", value: nil, table: nil) == "Providers")
        #expect(english.localizedString(forKey: "跟随系统", value: nil, table: nil) == "System Default")
    }

    @Test func chineseIsTheSourceLanguage() {
        #expect(String(localized: "主稿") == "主稿")
        #expect(Bundle.main.developmentLocalization == "zh-Hans")
    }

    @Test func storedMarkersStayChineseAndDisplayTranslated() {
        // Stored values are data: they must not change with the interface language.
        #expect(Conversation.untitled == "新对话")
        #expect(MessageNode.manualEdit == "手动编辑")
        #expect(MessageNode.displaySource("claude-opus-5-5") == "claude-opus-5-5")
        #expect(MessageNode.displaySource(MessageNode.manualEdit) == String(localized: "手动编辑"))
    }

    @Test func kitMessagesAreTranslatedOnTheAppSide() {
        #expect(KitStrings.describe(ProviderError.missingModel) == String(localized: "还没有选择模型"))
        #expect(KitStrings.describe(ProviderError.api("价格表是空的")) == String(localized: "价格表是空的"))
        // A server's own message passes through unchanged.
        #expect(KitStrings.describe(ProviderError.api("overloaded_error")) == "overloaded_error")
        #expect(ReasoningEffort.displayName("high") == String(localized: "高"))
        #expect(ReasoningEffort.displayName("unknown") == "unknown")
    }
}
