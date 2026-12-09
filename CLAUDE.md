# Inkstone：给后续 session 的交接说明

Inkstone 是一个 macOS 写作客户端，让作者和大模型一起写小说。对话会分支，不会被覆盖。README.md 是对外介绍，TODO.md 是工作清单。动手前先读 TODO.md。

## 和作者合作的方式

- 作者用中文提需求，回复也用中文。app 界面全部是中文。
- 产品方向由作者决定。TODO.md 的「待讨论」里还没定的事，要先拿出来讨论，不要自己定了直接做。
- 「已确定不做」里的条目不要再提议，理由都写在旁边。
- 每完成、新增或否决一项，在同一个提交里更新 TODO.md。否决的要写上理由，最后更新日期也要改。
- 改完要在真实的 app 里看过效果再说完成。用 computer-use 的 `app_*` 工具操作 app（bundle ID 是 `app.inkstone.mac`），截图核对，不能只跑测试。
- 「历史对话放着就行，不用动」：app 里作者已有的项目和对话不要删、不要改，测试数据也别动。TODO.md 里列出的可清理内容，要作者同意后才清。
- 遇到 API Key 或登录，交给作者自己处理。

## Git 与 GitHub

- 仓库是公开的：https://github.com/nostalgia077fc/inkstone ，默认分支 `main`，版本标签 `v0.1.0`、`v0.2.0`（主稿和使用指南）、`v0.2.1`（「主稿」改名、指南补全、雾港扩写）、`v0.3.0`（界面双语、素材库）、`v0.4.0`（@ 对话、导出与导入）、`v0.4.1`（指南重写、英文版指南和示例）、`v0.4.2`（第一个预览版，GitHub Pre-release 带 app 下载）、`v0.4.3`（引用标签、导出附上思考过程、教程里的 @ 对话例子）。
- **只提交，不推送。** 作者没有明确要求时，不要 `git push`，也不要推标签、发 Release。
- 提交信息用英文，最后一行写 `Co-Authored-By: Claude <noreply@anthropic.com>`（模型名按当时实际的写）。
- 大功能在 `feature/...` 分支上做，`main` 要始终能编译。
- 仓库是公开的，不要提交个人信息、团队 ID 或 Key。签名团队写在被 git 忽略的 `Config/Local.xcconfig` 里，`project.yml` 里不放签名设置。
- `local-backups/` 被 git 忽略，里面有旧的 42 个提交的历史备份（bundle）和一份旧数据库备份，不要删。
- `local-research/` 也被 git 忽略，放测试的原始内容（比如跨语言测试的脚本和全部模型输出，结论在 `docs/llm-language-test.md`），不要删。

## 构建、测试、运行

```bash
xcodebuild -scheme Inkstone -derivedDataPath build build
xcodebuild test -scheme Inkstone -derivedDataPath build
cd Packages/InkstoneKit && swift test
```

- 改了 `project.yml`，或增删了文件，都要先跑 `xcodegen generate`。
- 现在有 98 个 app 测试和 84 个 InkstoneKit 测试，全部通过，编译没有警告。
- 构建产物在 `build/Build/Products/Debug/Inkstone.app`。
- 示例内容由 `Tools/make_seed.py` 生成：教程在 `Inkstone/Tutorial/SampleContent.json`，测试数据在 `SampleTestData.json`（只进 Debug 构建，Release 由 `project.yml` 的 `EXCLUDED_SOURCE_FILE_NAMES` 排除），加载代码在 `SampleContent.swift`。种子消息里的 `@{key}` 引用素材；项目的 `snapshots` 是对话快照（「前情：…」），`@{key}` 也能引用它，用来演示 @ 对话。英文版（User Guide、Sample: Fog Harbor）在 `Tools/seed_en.py`，由 make_seed.py 按路径加载；两版话题和编号一一对应，改一版要同步改另一版。教程项目带 `language`（zh / en），只加入和界面语言一致的那一版。标了 `tutorial` 的项目（使用指南、示例：雾港）随所有构建发布，帮助 ▸ 添加使用指南 只追加、不删东西；Debug 构建的 开发 ▸ 载入测试数据 会先备份数据库再替换全部内容，必须先问作者。
- **使用指南必须是最新、全量的**：每次提交新功能（包括字体、快捷键、设置项这类小功能），都要在同一个提交里把它写进使用指南，中英两版都要写（`Tools/make_seed.py` 里的「使用指南」和 `Tools/seed_en.py` 里的 User Guide，改完用 `python3 -I Tools/make_seed.py` 重新生成 JSON）。指南对话的标题要直接说清讲什么，互相指引写完整标题（用 `ref()`）。改了界面文字或行为，也要同步改指南里的说明。
- 在 app 里试改动又不想动作者的数据：Debug 构建加启动参数 `-InkstoneTestStore <名字>`，app 会把真实数据库复制一份（只在第一次）再打开副本。先退出正在运行的 app，再用下面的命令启动：

  ```bash
  open -n build/Build/Products/Debug/Inkstone.app --args -InkstoneTestStore manuscript-2
  ```

  - 名字以 `fresh` 开头的测试库是空的，不复制真实数据，用来看第一次打开的样子；再加 `-firstLaunchTutorialAdded NO` 才会自动加入使用指南（这个标记和真实 app 共用）。
  - `-InkstoneSimulateStoreFailure YES`：假装数据库打不开，看兜底页面（`StoreFailureView`）。

## 界面双语

- 界面文字的源语言是简体中文：代码里直接写中文，中文就是 key；英文译文在 `Inkstone/Localizable.xcstrings`。
- 新增或改了界面文字后：先 `xcodebuild -exportLocalizations -project Inkstone.xcodeproj -scheme Inkstone -localizationPath <临时目录> -exportLanguage en -derivedDataPath build` 同步 key，再在 `Tools/l10n_en.py` 里补译文，跑 `python3 Tools/l10n_en.py`；`--check` 列出缺译和多余的 key。`#if DEBUG` 里的文字导出时提取不到，写在脚本的 `DEBUG_ONLY` 里。导出本身也会构建，产出的 `build/Build/Products/Debug/Inkstone.app` 没签名、没有图标，打不开，导出后要再正常 `xcodebuild … build` 一次。
- 自定义视图的文字参数用 `LocalizedStringKey`，计算出来的字符串用 `String(localized:)`，不需要翻译的用 `Text(verbatim:)`。
- InkstoneKit 不带资源，里面面向用户的中文由 app 里的 `KitStrings` 翻译。
- 数据库里存的「新对话」「手动编辑」保持中文，只在显示时翻译（`displayTitle`、`displaySource`），不要改存储的值。
- 仓库文档中英双语：README.md 和 README.zh-CN.md 要同步改；`docs/` 里的文档中文在前、英文在后，改了中文也要改英文。TODO.md 和 CLAUDE.md 只用中文。
- 中文界面不要夹英文术语：用服务商、API 密钥、接口地址；产品名、token、模型 ID 保留原文。
- 测试固定用中文跑（scheme 的 test language 是 zh-Hans）。作者系统语言是英文优先，app 默认会是英文界面。

## 代码结构要点

- `Inkstone/Model/Models.swift`：当前的数据结构是 SchemaV9（对话快照的来源：`Asset.sourceConversationID`、`AssetVersion.sourceNodeID`），迁移计划是 `InkstoneMigrationPlan`。
  - 改模型就新增一个 SchemaV10，加进迁移计划，旧版本冻结在 `SchemaVn.swift` 里。
  - V7 已随 v0.2.0 发布，冻结在 `SchemaV7.swift`。V8 已随 v0.3.0 发布，冻结在 `SchemaV8.swift`。V9 已随 v0.4.0 发布：下次改模型时先把它冻结到 `SchemaV9.swift`，再新增 SchemaV10。
  - 不要随手改模型属性的默认值，那会改变数据结构。
  - 每次升级前 app 会自动备份数据库（StoreBackup）。
- `Inkstone/Chat/ChatEngine.swift`：发送、分支、重新生成、压缩、删除消息都在这里。路径工具用 `path(to:in:)` 和 `isHead(_:)`。
  - 输入框的草稿、发送前的等待和错误按对话存在引擎里（`drafts`、`preparingSends`、`sendErrors`），不要放回视图的 `@State`：进编辑、审阅模式、切对话时输入框会被移走。
  - 读消息的一句话摘要用 `node.validSummary`，不要直接用 `node.summary`：旧版本会把「（摘要失败：…）」存成摘要。摘要失败只记在 `summaryErrors` 里。
- `Inkstone/Chat/Manuscript.swift`：主稿的操作（定稿、撰写、编辑、结构标识、移除、里程碑、摘要），是 `ChatEngine` 的扩展。设计见 `docs/manuscript-design.md`。
- `Inkstone/Chat/Settings.swift`：所有 UserDefaults 的 key 和设置类型集中在这里。
- `Inkstone/Views/SharedViews.swift`：几处共用的视图，写新视图前先看这里有没有现成的：
  - 换模型菜单 `ModelMenuItems`
  - 删除确认 `confirmDeleteMessage`
  - 悬浮卡片样式 `floatingCard`
- 右侧栏叫「概览」，分三栏：结构、分支 · N、汇总。
  - 结构：`InspectorView.swift`、`BranchMapView.swift`
  - 分支：`BranchListView.swift`
  - 汇总：`InfoPanel.swift`
  - 主稿页的概览是另一组：目录、历史 · N、汇总（`ManuscriptPanel.swift`、`InfoPanel.swift` 里的 `ManuscriptInfoPanel`）。
- `Packages/InkstoneKit`：不含 UI 的核心库，放 Provider 和流式输出、树的布局、Markdown 和公式、提示词、价格。这些代码以后要给 iOS 版复用，不要在里面引入 AppKit 或 SwiftUI。
- `Inkstone/Editor/`：消息编辑器，只支持粗体、斜体、下划线。主稿的 `BlockEditorView` 复用它。

## 下一步

- **主稿**（代码里叫 `Manuscript`，v0.2.0 时界面上叫「稿件」）第一版已随 v0.2.0 合并进 `main`。主稿只放作者想定了的内容，不是草稿箱，界面和使用指南的措辞要保持这个分量。导出和从操作记录恢复暂不做。
- **素材库**：设计在 `docs/asset-design.md`。第一版（素材、版本、@ 素材）已随 v0.3.0 合并进 `main`：
  - 引擎在 `Inkstone/Chat/AssetLibrary.swift`（`ChatEngine` 的扩展）；标记的解析和上下文展开在 InkstoneKit 的 `AssetMarkers`、`AssetExpansion`。
  - 消息正文里的引用存成 `⟦@版本 ID⟧`，界面上显示成 `@名称`。凡是把消息正文给人看或给辅助模型的地方，都要用 `engine.displayText(_:)`，不要直接用 `node.text`。
  - 引用显示成圆角底色的标签（`ReferenceChip`）：输入框是 `Inkstone/Editor/ComposerTextView.swift` 里的 `NSTextView`，历史对话用 `InlineMarkup.referenceChips` 配 `ReferenceChipBackground`（底色画在后面一份副本上，前景要保持一整段 `Text(AttributedString)`，拼接出来的 `Text` 不能选中）。
  - 素材库全局一份，`Asset.projects`、`kindRaw`、`body` 不再使用（`body` 在启动时搬进第一版）。
  - @ 对话（v0.4.0）：引擎在 `Inkstone/Chat/ConversationReferences.swift`。发送时给被 @ 的对话做快照（素材「前情：…」，只读），源对话没有新内容就沿用上一版；快照正文里的引用由 `AssetExpansion` 嵌套展开。注意 `ChatEngine.snapshot(of:)` 是树的快照，对话快照叫 `conversationSnapshot(of:)`。
- **导出与导入**：设计在 `docs/export-design.md`，以项目为单位，第一版已随 v0.4.0 发布。
  - 导出在 `Inkstone/Chat/ProjectExport.swift`，导入在 `ProjectImport.swift`，project.json 的结构是 `Inkstone/Model/ProjectArchive.swift`；主稿渲染是 InkstoneKit 的 `ManuscriptText`。
  - **改了数据模型（加字段）要同步改 `ProjectArchive`**，否则导出会丢这个字段。格式不兼容地变了，就把 `ProjectArchive.currentVersion` 加一。
- `Chapter` 已不再使用，保留只是为了旧数据库能打开。
