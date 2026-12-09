import SwiftData
import SwiftUI

@main
struct InkstoneApp: App {
    let container: ModelContainer
    @State private var engine: ChatEngine
    /// Set when the store couldn't be opened: the app then shows how to get the data out instead of
    /// crashing, and works on an empty in-memory store so the real one is never touched.
    let storeFailure: StoreFailure?

    init() {
        let schema = Schema(versionedSchema: SchemaLatest.self)
        // Local store for now; iCloud stays off until the design is settled.
        // Under the test runner the app is only a host: never open (or back up) the real store.
        let underTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        var configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: underTests, cloudKitDatabase: .none)
        var testStore = false
        #if DEBUG
        // `-InkstoneTestStore <name>`: work on a copy of the store (made once, from the real one), so a
        // development build can be tried on real data without changing it. No backup, no version stamp.
        if !underTests, let name = UserDefaults.standard.string(forKey: "InkstoneTestStore"), !name.isEmpty {
            configuration = ModelConfiguration(schema: schema, url: StoreBackup.testCopy(of: configuration.url, named: name),
                                               cloudKitDatabase: .none)
            testStore = true
        }
        #endif
        if !underTests, !testStore {
            StoreBackup.backUpIfSchemaChanged(storeURL: configuration.url, version: SchemaLatest.versionIdentifier)
            PriceBook.shared.refreshIfStale()
        }
        do {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "InkstoneSimulateStoreFailure") {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: configuration.url.path])
            }
            #endif
            container = try ModelContainer(for: schema, migrationPlan: InkstoneMigrationPlan.self,
                                           configurations: configuration)
            if !underTests, !testStore { StoreBackup.markOpened(version: SchemaLatest.versionIdentifier) }
            storeFailure = nil
        } catch {
            NSLog("Inkstone: could not open the store: \(error)")
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            do {
                container = try ModelContainer(for: schema, configurations: memory)
            } catch {
                fatalError("无法创建内存数据库：\(error)")
            }
            storeFailure = StoreFailure(storeURL: configuration.url, message: String(describing: error))
        }
        _engine = State(initialValue: ChatEngine(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup("Inkstone", id: "main") {
            if let storeFailure {
                StoreFailureView(failure: storeFailure)
            } else {
                RootView()
            }
        }
        .modelContainer(container)
        .environment(engine)
        .defaultSize(width: 1280, height: 820)
        .commands { InkstoneCommands() }

        WindowGroup("结构", id: "branch-map", for: UUID.self) { $conversationID in
            BranchMapWindow(conversationID: conversationID)
        }
        .modelContainer(container)
        .environment(engine)
        .defaultSize(width: 1000, height: 760)

        Settings {
            if storeFailure == nil { SettingsView() }
        }
        .modelContainer(container)
        .environment(engine)
    }
}

// MARK: - Menu commands

struct WindowActions {
    var newConversation: () -> Void
    var newProject: () -> Void
    var newAsset: () -> Void = {}
    var importAssets: () -> Void = {}
    /// Export the selected project (nil when none is selected).
    var export: (() -> Void)?
    /// nil while an export or import sheet is open.
    var importProject: (() -> Void)?
    var toggleBranchMap: () -> Void
    var openBranchMapWindow: (() -> Void)?
    var regenerate: (() -> Void)?
    var stop: (() -> Void)?
    var toggleReviewMode: (() -> Void)?
    var addTutorial: () -> Void = {}
    #if DEBUG
    var loadTestData: () -> Void = {}
    var clearContent: () -> Void = {}
    var copySummaries: (() -> Void)?
    #endif
}

extension FocusedValues {
    @Entry var windowActions: WindowActions?
}

struct InkstoneCommands: Commands {
    @FocusedValue(\.windowActions) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("新对话") { actions?.newConversation() }
                .keyboardShortcut("n")
                .disabled(actions == nil)
            Button("新项目") { actions?.newProject() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(actions == nil)
            Divider()
            Button("新建素材") { actions?.newAsset() }
                .disabled(actions == nil)
            Button("导入素材…") { actions?.importAssets() }
                .disabled(actions == nil)
            Divider()
            Button("导出…") { actions?.export?() }
                .disabled(actions?.export == nil)
            Button("导入项目…") { actions?.importProject?() }
                .disabled(actions?.importProject == nil)
        }
        CommandMenu("对话") {
            Button("重新生成最后回复") { actions?.regenerate?() }
                .keyboardShortcut("r")
                .disabled(actions?.regenerate == nil)
            Button("停止生成") { actions?.stop?() }
                .keyboardShortcut(".")
                .disabled(actions?.stop == nil)
            Divider()
            Button("审阅模式") { actions?.toggleReviewMode?() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(actions?.toggleReviewMode == nil)
            Button("显示/隐藏概览") { actions?.toggleBranchMap() }
                .keyboardShortcut("m", modifiers: [.command, .option])
                .disabled(actions == nil)
            Button("在新窗口中打开结构") { actions?.openBranchMapWindow?() }
                .keyboardShortcut("m", modifiers: [.command, .option, .shift])
                .disabled(actions?.openBranchMapWindow == nil)
        }
        CommandGroup(replacing: .help) {
            Button("添加使用指南") { actions?.addTutorial() }
                .disabled(actions == nil)
        }
        #if DEBUG
        CommandMenu("开发") {
            Button("载入测试数据（替换现有内容）…") { actions?.loadTestData() }
                .disabled(actions == nil)
            Button("清空所有内容…") { actions?.clearContent() }
                .disabled(actions == nil)
            Divider()
            Button("复制当前对话的摘要") { actions?.copySummaries?() }
                .disabled(actions?.copySummaries == nil)
        }
        #endif
    }
}
