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

- 仓库是公开的：https://github.com/nostalgia077fc/inkstone ，默认分支 `main`，首个版本标签 `v0.1.0`。
- **只提交，不推送。** 作者没有明确要求时，不要 `git push`，也不要推标签、发 Release。
- 提交信息用英文，最后一行写 `Co-Authored-By: Claude <noreply@anthropic.com>`（模型名按当时实际的写）。
- 大功能在 `feature/...` 分支上做，`main` 要始终能编译。
- 仓库是公开的，不要提交个人信息、团队 ID 或 Key。签名团队写在被 git 忽略的 `Config/Local.xcconfig` 里，`project.yml` 里不放签名设置。
- `local-backups/` 被 git 忽略，里面有旧的 42 个提交的历史备份（bundle）和一份旧数据库备份，不要删。

## 构建、测试、运行

```bash
xcodebuild -scheme Inkstone -derivedDataPath build build
xcodebuild test -scheme Inkstone -derivedDataPath build
cd Packages/InkstoneKit && swift test
```

- 改了 `project.yml`，或增删了文件，都要先跑 `xcodegen generate`。
- v0.1.0 时有 41 个 app 测试和 64 个 InkstoneKit 测试，全部通过，编译没有警告。
- 构建产物在 `build/Build/Products/Debug/Inkstone.app`。
- 测试数据从 Debug ▸ 载入测试数据 载入，这会替换现有内容，必须先问作者。这些数据由 `Tools/make_seed.py` 生成。

## 代码结构要点

- `Inkstone/Model/Models.swift`：当前的数据结构是 SchemaV6，迁移计划是 `InkstoneMigrationPlan`。
  - 改模型就新增一个 SchemaV7，加进迁移计划，旧版本冻结在 `SchemaVn.swift` 里。
  - 不要随手改模型属性的默认值，那会改变数据结构。
  - 每次升级前 app 会自动备份数据库（StoreBackup）。
- `Inkstone/Chat/ChatEngine.swift`：发送、分支、重新生成、压缩、删除消息都在这里。路径工具用 `path(to:in:)` 和 `isHead(_:)`。
- `Inkstone/Chat/Settings.swift`：所有 UserDefaults 的 key 和设置类型集中在这里。
- `Inkstone/Views/SharedViews.swift`：几处共用的视图，写新视图前先看这里有没有现成的：
  - 换模型菜单 `ModelMenuItems`
  - 删除确认 `confirmDeleteMessage`
  - 悬浮卡片样式 `floatingCard`
- 右侧栏叫「概览」，分三栏：结构、分支 · N、汇总。
  - 结构：`InspectorView.swift`、`BranchMapView.swift`
  - 分支：`BranchListView.swift`
  - 汇总：`InfoPanel.swift`
- `Packages/InkstoneKit`：不含 UI 的核心库，放 Provider 和流式输出、树的布局、Markdown 和公式、提示词、价格。这些代码以后要给 iOS 版复用，不要在里面引入 AppKit 或 SwiftUI。
- `Inkstone/Editor/`：消息编辑器，只支持粗体、斜体、下划线。以后的稿件编辑器也复用它。

## 下一步

- TODO.md 的「下一步」是**稿件**和**素材库**，两项都要先讨论再开工。
- 素材库在上个 session 讨论过，还有三个问题没有答复：
  1. 引用素材时，是在发送那一刻存一份快照，还是始终用最新版本？
  2. 素材种类是固定四类（人物、地点、设定、笔记），还是用自定义标签？
  3. 项目的「常用素材」是自动记录，还是手动添加？
- 模型里已经有 `Chapter` 和 `Asset` 两个实体（V3 起），但界面还没有用到它们。
