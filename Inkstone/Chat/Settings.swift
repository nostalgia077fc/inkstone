import Foundation
import InkstoneKit

// Settings stored in UserDefaults, one type per area. Views bind to the keys with @AppStorage;
// the engine reads through these types so tests can pass a throwaway suite.

/// Settings ▸ 通用 ▸ 新对话默认使用.
enum NewConversationSettings {
    static let providerKey = "defaultProviderID"
    static let modelKey = "defaultModel"
}

/// Settings ▸ 通用 ▸ 语言. The choice is stored as `AppleLanguages` in the app's own defaults, the
/// standard per-app language override; macOS reads it at launch, so a change applies after a restart.
enum LanguageSettings {
    enum Choice: String, CaseIterable, Identifiable {
        case system
        case simplifiedChinese = "zh-Hans"
        case english = "en"
        var id: String { rawValue }
    }

    static let key = "AppleLanguages"

    /// What the author picked (not a launch argument such as `-AppleLanguages (en)`).
    static func choice(_ defaults: UserDefaults = .standard) -> Choice {
        let domain = Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) }
        guard let first = (domain?[key] as? [String])?.first else { return .system }
        if first.hasPrefix("zh") { return .simplifiedChinese }
        if first.hasPrefix("en") { return .english }
        return .system
    }

    static func setChoice(_ choice: Choice, _ defaults: UserDefaults = .standard) {
        if choice == .system {
            defaults.removeObject(forKey: key)
        } else {
            defaults.set([choice.rawValue], forKey: key)
        }
    }

    /// The choice in effect for this run of the app.
    static let atLaunch = choice()
}

/// Settings ▸ 通用 ▸ 文字 (sizes and ranges are in `TextSizes`).
enum TextSettings {
    static let uiSizeKey = "uiFontSize"
    static let replySizeKey = "replyFontSize"
    static let serifRepliesKey = "serifReplies"
}

/// Conversations that open at their first message instead of their last. The tutorial's guide
/// conversations are read from the top; SampleContent marks them when it adds them.
enum ReadingSettings {
    static let fromTopKey = "conversationsReadFromTop"

    static func opensAtTop(_ id: UUID, _ defaults: UserDefaults = .standard) -> Bool {
        defaults.stringArray(forKey: fromTopKey)?.contains(id.uuidString) == true
    }

    static func markOpensAtTop(_ ids: [UUID], _ defaults: UserDefaults = .standard) {
        guard !ids.isEmpty else { return }
        defaults.set((defaults.stringArray(forKey: fromTopKey) ?? []) + ids.map(\.uuidString), forKey: fromTopKey)
    }
}

/// User settings for the writing prompt (stored in UserDefaults; edited in Settings ▸ 通用).
enum PromptSettings {
    static let enabledKey = "writingBaseEnabled"
    static let textKey = "writingBaseText"
    static let familyNotesKey = "writingFamilyNotes"

    /// The base guidelines, or nil when turned off. An empty custom text means "use the default".
    static func base(_ defaults: UserDefaults = .standard) -> String? {
        guard defaults.object(forKey: enabledKey) as? Bool ?? true else { return nil }
        let custom = defaults.string(forKey: textKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? WritingPrompt.defaultBase : custom
    }

    static func familyNotes(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: familyNotesKey) as? Bool ?? true
    }
}

/// The auxiliary model (Settings ▸ 通用 ▸ 辅助模型): a cheap, fast model for summaries, titles and
/// input suggestions. When none is set, nothing runs automatically.
struct AuxSettings {
    static let providerKey = "auxProviderID"
    static let modelKey = "auxModel"
    static let autoSummariesKey = "auxAutoSummaries"
    static let autoTitlesKey = "auxAutoTitles"
    static let suggestionsKey = "auxSuggestions"

    var defaults: UserDefaults = .standard

    var providerID: UUID? {
        defaults.string(forKey: Self.providerKey).flatMap(UUID.init(uuidString:))
    }

    var model: String { defaults.string(forKey: Self.modelKey) ?? "" }

    private func flag(_ key: String) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }

    var autoSummaries: Bool { flag(Self.autoSummariesKey) }
    var autoTitles: Bool { flag(Self.autoTitlesKey) }
    var suggestions: Bool { flag(Self.suggestionsKey) }
}

/// Context compression (概览 ▸ 汇总 ▸ 上下文): automatic or not, and the token budget.
struct CompressionSettings {
    static let autoKey = "compressionAuto"
    static let budgetKey = "compressionBudget"
    static let defaultBudget = 100_000
    static let budgetChoices = [32_000, 64_000, 100_000, 200_000, 400_000, 1_000_000]
    /// Compress once a reply's context passes this share of the limit…
    static let triggerRatio = 0.8
    /// …keeping about this share of the limit as original text.
    static let keepRatio = 0.3

    var defaults: UserDefaults = .standard

    var auto: Bool { defaults.object(forKey: Self.autoKey) as? Bool ?? true }
    var budget: Int {
        let value = defaults.integer(forKey: Self.budgetKey)
        return value > 0 ? value : Self.defaultBudget
    }
}

enum FirstLaunch {
    /// Set once the first launch has added the guide (or found existing projects), so it never happens again.
    static let tutorialAddedKey = "firstLaunchTutorialAdded"
}
