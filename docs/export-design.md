# 导出与导入设计 / Export and import design

中文在前，English follows.

---

## 中文

2026-12-05 和作者讨论定下。还没定的见文末「待定」。

### 粒度：以项目为单位

- **项目是可操作的最小单位。** 导出主稿、导出项目、导入项目，都以一个项目为单位。
  - 再小没有意义：单条对话、单条分支离开项目就失去了上下文。
  - 再大也用不上：项目不会很多，一个个导出、导入就够了。
- 「导出全部数据」（所有项目加全局设置一次打包）以后有条件再加，格式沿用本文的项目格式。
- 导入只能按项目导入，不支持更细的粒度。

### 入口

- **文件菜单**：文件 ▸ 导出… 和 文件 ▸ 导入项目…，放在一起。
- **主稿页右上角**：一个「导出」按钮。
- 点「导出」后再选「导出主稿」或「导出项目」。导出的是当前选中的项目（选中对话时就是它所在的项目）。
- 导入只放在文件菜单。

### 导出主稿

- 格式：**Markdown** 或 **纯文本**。
- 导出时可以勾选附带的内容：
  - 主稿摘要（辅助模型写的那段，放在正文前面）；
  - 每块的来源（来自哪个对话、哪个模型、什么时间；作者自己写的块没有来源）。
  - 都不勾就只有正文，最像一份书稿。
- 正文：
  - 每块用当前显示的那一版；已移除的块不导出。
  - 块与块之间空一行。
- Markdown：
  - 项目名作一级标题（`#`）。
  - 标星的结构块，第一行作二级标题（`##`），其余行照常输出。
  - 粗体、斜体照原样（`**…**`、`*…*`）；下划线写成 `<u>…</u>`。消息正文本来就是这样存的，基本是原样输出。
- 纯文本：
  - 去掉所有标记，只留文字。
  - 标题行单独成行，前后多空一行。

### 导出项目

导出成**一个文件夹**，打开就能读，也能导回：

```
<项目名>/
  project.json        完整数据，导入时读它
  主稿.md             和「导出主稿」的 Markdown 一样，附摘要
  对话/
    <对话标题>/
      分支 1.md       从开头到一个末端，能从头读到尾
      分支 2.md
  素材/
    <素材名>.md        当前版本；所有版本都在 project.json 里
```

- **project.json** 是完整数据，导入只读它；Markdown 文件只是给人读的副本，导入时不看。
  - 带格式标记和版本号（`"format": "inkstone-project"`、`"version": 1`），还记下导出时的数据结构版本和 app 版本。
  - 包含项目和其中所有对话的全部字段：消息树（每条消息的全部记录：思考过程、模型、用量、生成时用的提示词、摘要、标签、星标、压缩检查点……）、主稿的块和全部版本、主稿操作记录、项目文风。
  - 所有 UUID 原样保留，文本原样保留（UTF-8 字符串，不做任何转换）。
- **对话的 Markdown**：每条分支一个文件，从对话开头到每一个末端各写一份，所以共用的开头会重复。分支按创建时间编号，当前分支在文件开头注明。导出面板上可以勾选附上思考过程（默认不附），每条回复前面以引用的样式写出；project.json 里始终有完整的思考过程。
- **素材**：项目里的消息引用过的素材，**连同它们的全部版本**一起导出。没被引用的素材不带。
- **服务商配置**：项目里对话用到的服务商，导出名称、类型、接口地址和模型列表。**API 密钥在任何情况下都不导出。**
- **写作提示词设置**：基础写作规范（开关和自定义内容）、按模型系列的调整开关。
- **不导出**：回收站里的对话；已移除的主稿块。被引用的素材即使在回收站里，它的版本也照样带上，否则引用会断。

### 导入项目

- **只追加，不替换。** 导入的项目加在项目列表里，现有内容一样都不删、不改，和「帮助 ▸ 添加使用指南」一样。
- **项目是一份副本。** 项目、对话、消息、主稿块和版本、操作记录，导入时都换新的 UUID，内部的互相引用跟着改（父消息、当前分支、压缩检查点、主稿块的来源消息、操作记录指向的块）。所以在同一台 Mac 上「导出再导回」也不会和原项目冲突。
- **素材按 UUID 复用，不按名字。** 引用存的是版本 UUID（`⟦@版本UUID⟧`），版本保存后就不再改动，所以同一个版本 UUID 在哪台 Mac 上内容都一样：
  1. **本机已有这一版**（同一个版本 UUID）：逐字节比对标题和正文，一致就直接用本机这一版，不另存。
  2. **本机落后**：本机有这个素材（同一个素材 UUID），已有的版本正好是导入那份的前几版：把缺的版本按原 UUID、原版本号接上。
  3. **两边分叉**：两边在同一版之后各自改过：不合并，导入的那份作为一份新素材，自动改名（「陈默 2」），新名字另存成最新的一版（正文不变），这样之后的 @ 显示新名字。数据库里一个版本只能属于一个素材，所以它的版本要换新 UUID 另存一份，引用跟着改。
  4. **只是同名**：名字相同但 UUID 不同，就是两份不相干的素材：作为新素材导入，自动改名（同样另存一版），不合并。
  5. 本机没有：原样导入，保留 UUID。
  - 不论哪种情况，导入时都要检查：项目里每一处引用，导入后指向的文本都和导出时逐字节相同。
- **服务商：只补缺的，不覆盖。** 本机已有同一个 UUID 的服务商就用本机的。没有就按原 UUID 加进来，不带密钥，导入后提示作者去 设置 ▸ 服务商 填密钥。
- **写作提示词：只补缺的，不覆盖。** 本机某一项还是默认值、导入的是改过的，就用导入的；本机改过的不动。每条回复生成时用的提示词本来就跟着消息保存，不会因此丢失。
- **要么全部导入，要么什么都不导。** 中途出错就整体放弃，现有内容不受影响。
- 导入前检查格式标记和版本号。比当前 app 新的格式不导入，提示先升级 app。
- 导入完成后选中新项目，并说明结果：导入了几个对话、几份素材（复用了几份、新建了几份、改了名的是哪些）、新加了哪些服务商、要补哪些密钥。

### 实现

2026-12-05 第一版。

- **主稿渲染**：InkstoneKit 的 `ManuscriptText`，纯函数，输入已经可以给人读的块（引用显示成 `@名称`）。纯文本用 `InlineMarkup` 解析后只留文字。
- **导出**：`Inkstone/Chat/ProjectExport.swift`（`ChatEngine` 的扩展）。
  - `projectArchive(of:)` 生成 `ProjectArchive`（`Inkstone/Model/ProjectArchive.swift`），就是 project.json 的结构，逐字段对应数据库。
  - 时间写成自 2001-01-01 起的秒数（Foundation 的参考日期），导回来分毫不差；分支和版本的顺序靠它。
  - 素材是闭包：消息和主稿块引用到的素材，加上这些素材的各版本又引用到的素材（对话快照引用它的素材）。
  - 文件夹和文件名去掉 `/`、`:`，重名加「 2」。
- **导入**：`Inkstone/Chat/ProjectImport.swift`。
  - 先读 `format`、`version` 两个字段，不认识或更新的格式直接拒绝，不往下解析。
  - 开始前先保存一次（作者没保存的改动不算导入的一部分），出错就 `rollback()`；写作提示词在保存成功后才改。
  - 项目里的 ID 统一用一张表换新：同一个旧 ID 处处换成同一个新 ID；归档里没有定义的 ID（例如操作记录指向已移除的块）也换新，不会指回原项目。
  - 素材逐字节比对用 UTF-8（Swift 的 `String ==` 按 Unicode 等价比较，不够严）。
  - 版本只有在文字逐字节不变时才保留原 UUID。所以一份素材换了 UUID，引用它的素材（比如快照）也要跟着换 UUID 另存一份，反复检查直到不再变化。
  - 导入的最后逐个检查归档里每个素材版本：本机找得到、版本号相同、标题和正文（引用换号之后）逐字节相同，否则整体放弃。
  - 快照素材作为新素材导入时，来源对话和来源消息指向导入的副本。
- **界面**：`Inkstone/Views/ExportViews.swift`。导出是一个面板，上面切换导出主稿 / 导出项目；导出主稿用存储面板，导出项目先选位置。导入后显示结果面板。

### 已确定不做

- 导出、导入单条对话或单条分支：粒度太小，离开项目就失去上下文。
- 导入时替换现有内容：只追加。要换一台 Mac，就在新 Mac 上一个个导入项目。
- 导出回收站里的内容。
- 主稿导出 Word（.docx）、PDF、EPUB：维持 Markdown 和纯文本两种，需要别的格式可以从 Markdown 转。（2026-12-08）

### 待定

- 「导出全部数据」什么时候做，要不要同时带上其他偏好（字体、字号、默认模型、辅助模型、价格覆盖）。

---

## English

Settled with the author on 2026-12-05. Open questions are listed at the end.

### Granularity: one project at a time

- **The project is the smallest unit worth operating on.** Exporting the manuscript, exporting a project and importing a project all work on one project.
  - Anything smaller is meaningless: a single conversation or branch loses its context outside the project.
  - Anything larger isn't needed: there are never many projects, so exporting or importing them one by one is enough.
- "Export all data" (every project plus the global settings in one bundle) may come later, reusing the project format described here.
- Import works only on whole projects, never anything smaller.

### Entry points

- **File menu**: File ▸ Export… and File ▸ Import Project…, next to each other.
- **Top right of the manuscript page**: an Export button.
- Export then asks whether to export the manuscript or the project. It exports the selected project (or, with a conversation selected, the project that holds it).
- Import is only in the File menu.

### Exporting the manuscript

- Formats: **Markdown** or **plain text**.
- Options chosen at export time:
  - the manuscript summary (written by the auxiliary model, placed before the text);
  - each block's source (conversation, model, time; blocks the author wrote have none).
  - With neither, the export is the text alone, like a book manuscript.
- Text:
  - Each block exports the version it currently shows; removed blocks are left out.
  - Blocks are separated by a blank line.
- Markdown:
  - The project name is the level-1 heading (`#`).
  - A starred structure block's first line becomes a level-2 heading (`##`); its other lines follow as usual.
  - Bold and italic stay as they are (`**…**`, `*…*`); underline is written as `<u>…</u>`. Message text is already stored this way, so the output is nearly verbatim.
- Plain text:
  - All markup is removed; only the words remain.
  - A heading is a line of its own with an extra blank line around it.

### Exporting a project

The export is **a folder**, readable as is and importable again:

```
<project name>/
  project.json        the complete data; import reads this
  主稿.md             the same as the manuscript's Markdown export, with the summary
  对话/
    <conversation title>/
      分支 1.md       from the start to one end, readable top to bottom
      分支 2.md
  素材/
    <asset name>.md    the current version; every version is in project.json
```

- **project.json** holds the complete data, and import reads only this file. The Markdown files are copies for people to read; import ignores them.
  - It carries a format marker and version (`"format": "inkstone-project"`, `"version": 1`), and records the schema version and app version at export.
  - It holds every field of the project and its conversations: the message tree (every record of each message: thinking, model, usage, the prompts used, summaries, labels, stars, compression checkpoints…), the manuscript's blocks with all their versions, the manuscript's operation log, and the project style.
  - Every UUID and every text is kept exactly (UTF-8 strings, with no conversion).
- **Conversation Markdown**: one file per branch, from the start of the conversation to each end, so a shared beginning repeats. Branches are numbered by creation time, and the current branch says so at the top of its file. The export sheet can include thinking (off by default), written as a quote before each reply; project.json always has the full thinking.
- **Assets**: every asset that the project's messages reference, **with all its versions**. Assets that aren't referenced are left out.
- **Provider settings**: for the providers its conversations use, the name, type, endpoint and model list. **API keys are never exported.**
- **Writing prompt settings**: the base writing guidelines (on/off and custom text) and the per-model-family adjustments switch.
- **Not exported**: conversations in the trash, and removed manuscript blocks. A referenced asset's versions are exported even if the asset is in the trash; otherwise the references would break.

### Importing a project

- **Import only adds; it never replaces.** The imported project joins the project list and nothing existing is deleted or changed, just like Help ▸ Add User Guide.
- **The project is a copy.** The project, conversations, messages, manuscript blocks and versions, and the operation log all get new UUIDs. References between them are updated too: parent messages, the current branch, compression checkpoints, a block's source message, and the block an event points to. Exporting and importing back on the same Mac therefore never clashes with the original.
- **Assets are reused by UUID, not by name.** A reference stores a version UUID (`⟦@versionUUID⟧`), and a version never changes once saved, so a given version UUID has the same content on every Mac:
  1. **This Mac has the version** (same version UUID): compare title and text byte for byte; if they match, use the local version and store no copy.
  2. **This Mac is behind**: it has the asset (same asset UUID) and its versions are exactly the first versions of the imported one: append the missing versions with their original UUIDs and numbers.
  3. **The two diverged**: both sides changed the asset after a shared version: no merge. The imported asset becomes a new asset with an automatic new name ("陈默 2"); the new name is saved as a newest version (same text), so later @s show it. A version can belong to only one asset in the store, so its versions are stored again under new UUIDs, and the references are updated.
  4. **Only the name matches**: same name but different UUIDs means two unrelated assets: import as a new asset with a new name (also saved as a new version); no merge.
  5. Not on this Mac: imported as is, keeping its UUIDs.
  - In every case, import checks that each reference in the project still points to text that is byte-for-byte what it was at export.
- **Providers: fill gaps, never overwrite.** If this Mac has a provider with the same UUID, it is used. Otherwise the provider is added with its original UUID and no key, and the author is told to enter the key in Settings ▸ Providers.
- **Writing prompts: fill gaps, never overwrite.** If a setting here is still the default and the imported one was customized, the imported value is used; settings the author changed here stay. The prompts used for each reply are stored with the message anyway, so nothing is lost.
- **All or nothing.** If anything fails midway, the import is abandoned and existing content is untouched.
- Import checks the format marker and version first. A format newer than this app is refused, with a prompt to update the app.
- Afterwards the new project is selected, along with a summary: how many conversations and assets were imported, how many assets were reused or created, which ones were renamed, which providers were added, and which keys are still needed.

### Implementation

First version, 2026-12-05.

- **Rendering the manuscript**: `ManuscriptText` in InkstoneKit, a pure function over blocks that are already readable (references shown as `@name`). Plain text keeps only the words that `InlineMarkup` parses out.
- **Export**: `Inkstone/Chat/ProjectExport.swift` (an extension of `ChatEngine`).
  - `projectArchive(of:)` builds a `ProjectArchive` (`Inkstone/Model/ProjectArchive.swift`): the structure of project.json, field for field with the store.
  - Dates are written as seconds since 2001-01-01 (Foundation's reference date) so they come back exactly; branch and version order depend on them.
  - Assets form a closure: the assets referenced by messages and manuscript blocks, plus those that their versions reference in turn (a conversation snapshot references its assets).
  - Folder and file names lose `/` and `:`; clashes get " 2".
- **Import**: `Inkstone/Chat/ProjectImport.swift`.
  - The `format` and `version` fields are read first; an unknown or newer format is refused before anything else is parsed.
  - The store is saved before starting (the author's unsaved changes are not part of the import), and any failure calls `rollback()`. Writing prompt settings change only once the save succeeds.
  - The project's IDs are replaced through one table, so an old ID becomes the same new ID everywhere. IDs that the archive doesn't define (an event pointing at a removed block, say) are replaced too, so nothing points back at the original project.
  - Assets are compared byte for byte on their UTF-8 (Swift's `String ==` compares by Unicode equivalence, which isn't strict enough).
  - A version keeps its UUID only if its text is byte-for-byte unchanged. So when an asset gets new UUIDs, every asset that references it (a snapshot, say) is stored again under new UUIDs too, repeated until nothing changes.
  - Finally every asset version in the archive is checked: it exists here with the same number, and its title and text (after renumbering references) are byte-identical. Otherwise the whole import is abandoned.
  - A snapshot asset imported as a new asset points its source conversation and message at the imported copy.
- **Interface**: `Inkstone/Views/ExportViews.swift`. Export is one sheet that switches between Export Manuscript and Export Project; the manuscript uses a save panel, the project asks for a location first. Import ends with a result sheet.

### Decided against

- Exporting or importing a single conversation or branch: too small a unit, as it loses its context outside the project.
- Replacing existing content on import: import only adds. To move to a new Mac, import the projects there one by one.
- Exporting what's in the trash.
- Exporting the manuscript to Word (.docx), PDF or EPUB: it stays Markdown and plain text; other formats can be converted from the Markdown. (2026-12-08)

### Open questions

- When to add "export all data", and whether it should also carry the other preferences (fonts, sizes, default model, auxiliary model, price overrides).
