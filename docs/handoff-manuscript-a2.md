# 交接：稿件存储方案 A2 原型

写于 2026-12-03。分支 `claude/determined-clarke-4gz1qh`，原型提交 `7d93061`。

上一个会话在云端容器（Linux）里写了原型和测试，没有 Mac，所以这份文档列出还需要在本地验证的部分。

## 背景

TODO.md 里「稿件」开工前要先定「稿件和章节的具体形态」。讨论中比较了四种存储方案：

| 方案 | 做法 |
| --- | --- |
| A1 | 段落作为单独的 SwiftData 记录 |
| **A2** | 段落作为章节上的一个 JSON 字段（推荐，本次原型） |
| B | 整章一段文字，加按字符区间记录的来源 |
| C | 沙盒里的 Markdown 文件加元数据文件（TODO 原方案） |

推荐 A2 的理由：一章一条记录，保存是整体写入；历史快照就是复制同一份 JSON；现有的升级前自动备份和以后的 iCloud 都能直接用。导出 Markdown 不依赖用文件存储。

**作者还没有正式拍板。** 以下几点只是讨论中的建议，作者没有逐条确认：

1. 项目里只有一层章节，可排序；场景切换用单独一行「＊」表示，不做结构。
2. 章节和对话不绑定；对话记住「上次收入到哪一章」作为默认目标。
3. 可以收入整条回复或选中的一段；默认追加到章节末尾，章节开着时插到光标处。
4. 来源按段落记录；收入时存一份来源快照（模型、对话标题、时间），原回复删了也能显示。
5. 稿件存 SwiftData，Markdown 只用于导出。
6. 历史：收入时自动记一条；停止输入 2 分钟自动快照；⌘S 存里程碑可写备注。恢复也算一次新提交。第一版只做列表加预览，不做 diff。
7. 界面：侧边栏项目下列出章节；章节可以在对话右侧分栏打开，也可以占满窗口。
8. 导出：Markdown 和纯文本，单章或整个项目；不导出来源。

续写模式（稿件是否进入对话上下文）明确不在这次范围内。

## 原型内容

全部在 InkstoneKit 里，app 还没有接上。

| 文件 | 内容 |
| --- | --- |
| `Packages/InkstoneKit/Sources/InkstoneKit/Manuscript/ManuscriptBody.swift` | `ManuscriptBody`、`ManuscriptParagraph`、`ParagraphSource`；收入；从纯文本升级；JSON 存法 |
| `Packages/InkstoneKit/Sources/InkstoneKit/Manuscript/ParagraphReconciler.swift` | 编辑器文字改动后，把段落编号和来源对回去 |
| `Packages/InkstoneKit/Sources/InkstoneKit/Manuscript/ManuscriptHistory.swift` | 只增不改的历史、自动快照时机、导出 |
| `Packages/InkstoneKit/Tests/InkstoneKitTests/ManuscriptFixtures.swift` | 测试稿件「第三章　房东」，用的是 `Tools/make_seed.py` 里「第三章：房东登场」的回复 |
| `Packages/InkstoneKit/Tests/InkstoneKitTests/ManuscriptTests.swift` | 37 个用例 |

要点：

- **段落**：编辑器里一行是一段，空行忽略。每段有固定的 `id`，来源可选。`isEdited` 是算出来的：正文和收入时的原文不同就是已改动，所以改回原文后标记自动消失。
- **存法**：来源放在章节级的一张表里，段落只存表中位置；原文只在段落改过时才存。2 万字、570 段的章节约 94 KB（第一版每段都存完整来源时是 258 KB）。
- **对应来源**的顺序：没变的段落按最长公共子序列对应 → 原样挪走的段落按全文匹配 → 原位改动的段落按字符二元组相似度（≥ 0.5）对应 → 从带来源段落里拆出来的部分（≥ 60% 来自原段）继承来源。
- **已知限制**：既挪了位置又改了字的段落，来源保留但 `id` 会变；两段来源不同的段落合并后只留一个来源。

## 在 Linux 上的测试结果

37 个用例全部通过，场景包括收入、改字、改回、插入、删除、拆段、合段、挪动、全章替换人名、重写、升级现有示例稿件、读取以后版本的数据、历史和导出。

2 万字的章节：存取各约 3 毫秒，改一段后对应来源约 20 毫秒，全章替换人名后约 0.16 秒（都是 debug 构建）。

当时为了在 Linux 上跑，用了一个临时包，只放了稿件代码、`Text/InlineMarkup.swift` 和对应的测试。原因是现有的 LLM 代码用了 macOS 专有的 `URLSession` 接口，InkstoneKit 整体在 Linux 上编译不过。**所以这些测试从没在 macOS 上、和整个 InkstoneKit 一起编译过。**

## 本地要做的事

1. 拉取分支：

   ```bash
   git fetch origin claude/determined-clarke-4gz1qh
   ```

   ```bash
   git checkout claude/determined-clarke-4gz1qh
   ```

2. 跑 InkstoneKit 的全部测试，确认新文件和现有代码一起能编译、原有测试不受影响：

   ```bash
   cd Packages/InkstoneKit && swift test
   ```

   `ManuscriptScaleTests` 会打印以 `[A2]` 开头的体积和耗时，可以和上面的 Linux 数字对比。

3. 跑 app 测试，确认 Xcode 项目能拿到新文件（InkstoneKit 是本地包，不需要重新生成项目）：

   ```bash
   xcodebuild test -scheme Inkstone
   ```

## 待决定

**历史快照怎么存。** 每个快照存整章：一章 500 个快照，不压缩 46 MB。

- A. 每个快照单独压缩（推荐先这样，macOS 自带的 lzfse 就够）：500 个约 8 MB。
- B. 只存改了哪些段落，定期存一个完整快照：每个估计几 KB，实现复杂些。段落有固定 `id`，以后可以从 A 升级到 B。
- C. 旧的自动快照逐渐稀疏化：违反「历史只增不改」，不推荐。

另外，上面「背景」里的 1–8 点也需要作者确认。

## 接进 app 的大致步骤（定下来之后）

1. 新增 `SchemaV7`（照 `Inkstone/Model/Models.swift` 里 `SchemaV6` 上面的注释做）：
   - `Chapter` 增加 `paragraphsJSON`，保存 `ManuscriptBody` 的 JSON；
   - 新增 `ChapterRevision`（日期、类型、备注、`restoredFrom`、快照数据），和 `Chapter` 一对多、级联删除；
   - `Conversation` 增加 `lastChapterID`。
   - 旧的 `Chapter.body` 用 `ManuscriptBody(plainText:)` 升级。这需要自定义迁移阶段，不能用 `.lightweight`。目前界面没用过 `Chapter`，实际数据里大概率为空，但测试数据加载器会删除它（`Inkstone/DebugSeed/SeedLoader.swift`）。
   - 所有新属性按文件开头的 CloudKit 规则写：都有默认值，关系都是可选的。
2. 编辑器复用 `Inkstone/Editor/RichTextEditor.swift`。来源色条可以画在段落左侧；`ParagraphReconciler` 在每次保存时调用。也可以考虑在 `NSTextStorage` 里用自定义属性直接跟踪段落 `id`，`ParagraphReconciler` 作为兜底。
3. 收入：回复上的按钮和选中文字后的右键菜单，调用 `ManuscriptBody.collect`。
4. 历史、导出、侧边栏章节列表。
5. 更新 TODO.md。
