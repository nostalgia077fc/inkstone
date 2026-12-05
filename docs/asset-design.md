# 素材库设计 / Asset library design

中文在前，English follows.

---

## 中文

2026-12-03 和作者讨论定下了素材怎么进入写作流程，2026-12-04 定了界面。还没定的见文末「待定」。代码里的类型叫 `Asset`。

### 出发点

- 添加素材很简单：上传文件（比如 `.md`），或者在素材库里手动输入。一份素材就是一份文档，长短不限，不拆成表单字段。
- 难的是素材怎么进入写作流程，这和上下文、压缩、对话树的数据结构都有关系，下面是定下来的规则。

### 引用

- **只在对话里用 @ 引用，不做项目层面的引用。** 没有「项目素材常驻」这回事。要在一个对话里用，就在这个对话里 @。
  - 推荐的写法：开头 @ 世界观、场景，人物和细节在需要的时候再 @。
  - 例：对话 1「在 @世界观1 下，让 @人物1 在 @场景1 自然地出场……」；对话 2「在 @世界观1 下，让 @人物2 和已经在 @对话1 出场的 @人物1 在 @场景6 偶遇……」。
- **引用挂在对话树上。** 引用记在消息上（哪条消息、哪份素材、哪一版），生效范围就是这条消息之后的整条分支。另开的分支没有引用过，就不带。
- **引用的是快照。** 素材有版本，@ 记下的是当时的那一版。之后改素材，只影响之后新的 @。
- **知道得太早不用担心。** 作者在合适的时间点引用就行：作者自己清楚素材的内容，什么时候引用是作者的判断，这样模型拿到的信息反而更少、更准。

### 素材在上下文里的位置

- **不压缩时，素材挂在引用处。** 素材原文展开在 @ 的那条消息里，带标签（例如「【素材：人物2 · 第 3 版】」）。
  - 时间线是真的：素材在哪里被引入，模型就在哪里看到它。
  - 只往后追加，前面的内容不变，提示缓存一直有效。
  - 同一份素材后来更新了版本、又被 @，新版本出现在新的引用处，旧版本留在原处，前文和当时的设定始终对得上。
- **不把素材统一放在系统提示词后面。** 放在前面，每加一份素材，后面整段对话的缓存都会失效；时间线也会被打乱。
- **压缩时，素材一并提前，原样保留。**
  - 检查点之前引用过的素材，不交给辅助模型去压缩，由代码按原来的顺序原样放到前情提要前面，标出每份是在哪里引入的。
  - 哪些素材在检查点之前被引用过，由代码从路径上算出来，不靠辅助模型在摘要里保留标记。
  - 组装后的顺序：系统提示词 → 检查点之前引用的素材（按顺序，标注引入位置）→ 前情提要 → 检查点之后的原文（素材在 @ 处原位展开）。
  - 压缩本来就会改写前缀，缓存反正要断一次，提前素材不带来额外损失。

### 引用对话

- @ 一个对话，引用的是那个对话**压缩后的样子**的快照：开头是它引用过的素材，后面是前情提要。引用时会自动把这份压缩后的对话存进素材库（标题如「前情：对话标题」），之后可以直接 @ 它复用，不用重新压缩；源对话后来写了新内容，要更新就重新引用一次对话。
- 这取代了原先「先把源对话压缩、导入素材库，再引用」的两步做法，合成一步。
- 新对话再压缩时，被引用的对话快照作为一个整体原样提前，它开头里的素材不会被破坏。
- 嵌套和 JSON 一样：快照里还可以有快照，要处理的只是正文里的引用标记，其余都由代码按结构组装。

### 数据结构（SchemaV8，草案）

- `Asset` 加版本：新增 `AssetVersion`（不可变的正文），像主稿的 `BlockVersion`。
- 新增引用：消息 → 素材的某一版。正文里的 @ 用稳定的标记保存，界面上显示成小标签。
- 种类不做限定（见下文），作者自己起标题归类。
- 重新生成、编辑消息开分支、压缩，都按路径重新组装，不需要特殊处理；编辑消息时保留原来引用的版本，除非作者重新选。
- 每条回复本来就记录了当时用的提示词（`systemPromptUsed`），组装出的素材也一起记下。

### 已定的细节（2026-12-03）

- **种类不做限定**：作者自己起标题归类，不提供固定种类。模型里现有的 `kindRaw` 留着不用（或在 SchemaV8 里换成自由文本）。
- **同一版只展开一次**：同一份素材的同一版在一条路径上出现多次（包括嵌套在被引用的对话里），只在第一次出现处展开，后面写「（某某 第 N 版，见前）」。第一次出现的位置就是它进入故事的时间点。
- **在概览里看见素材**：当前分支带了哪些素材（版本、token 数、在哪条消息引入），显示在对话页的概览里；主稿页右侧的汇总里也显示，内容是这个项目里引用过的素材。

### 界面（2026-12-04 定）

- **全局一份素材库，跨项目共用。** 任何项目的对话都能 @ 任何素材。
- **侧栏列出素材，点开在主界面显示**，像主稿页：正文在中间，右侧概览显示版本历史和引用过它的对话。
- **点「编辑」、改完点「保存」才产生新版本。** 平时只读；旧版本都留着，可以切换查看。每次 @ 钉住的是当时的那一版：两次 @ 之间素材改过，前一次仍用旧版，后一次用新版。
- 第一版只做素材本身和 @ 素材；@ 对话放到下一轮。

### 实现（第一版，2026-12-04，随 v0.3.0 发布）

- 数据：SchemaV8 新增 `AssetVersion`（版本号、标题、正文，保存后不再改），`Asset` 加了 `deletedAt`（回收站）。V7 里素材的 `body` 在启动时搬进第一版。`kindRaw` 和 `projects` 不再使用。
- 引用不单独建表：消息正文里存 `⟦@版本 ID⟧`，需要时从路径上解析。草案里的「新增引用：消息 → 素材的某一版」就是这个标记。
- 作者输入 `@名称`，发送时换成当时最新一版的标记；按最长的名字匹配，所以后面不用加空格。编辑消息时，编辑器里显示 `@名称`，保存时同一份素材沿用原来的版本。
- 界面上：对话里的 `@名称` 用强调色显示；输入框里仍是普通文字，上方会提示匹配的素材，写好后显示「将引用」哪些素材、第几版。没有做成输入框里的小标签，因为那要把输入框换成自己写的编辑器，第一版先不做。
- 代码：解析和展开在 InkstoneKit 的 `AssetMarkers`、`AssetExpansion`；引擎在 `Inkstone/Chat/AssetLibrary.swift`；界面是 `AssetView.swift`、侧栏、输入框和概览。

### 实现（@ 对话，2026-12-05）

2026-12-05 和作者定下的细节：

- **发送时才压缩。** 输入框里写 `@对话标题`；点发送时，先给被 @ 的对话做快照，成功后才发出消息。压缩失败就不发送，草稿留着。
- **只能 @ 同一个项目里的对话**（当前对话除外，空对话不列）。别的项目的对话，只要做过快照，快照在全局素材库里照样能 @。
- **用源对话自己的模型压缩**，花费记在源对话的压缩花费里。
- **快照只读**，不能手动编辑；要更新就再 @ 一次那个对话。

实现：

- 数据：SchemaV9。`Asset.sourceConversationID` 记快照来自哪个对话；`AssetVersion.sourceNodeID` 记这一版压缩到哪一条消息。V8 冻结在 `SchemaV8.swift`。
- 快照取源对话的**当前分支**，压缩到最新一条。源对话本身不变（不在它里面加压缩点）。如果最新一条本来就是压缩点，直接用它的前情提要，不再请求模型。
- 再 @ 同一个对话时，最新一条还是上次快照的那一条，就沿用上一版，不压缩；否则存成新的一版。快照的标题是「前情：对话标题」，对话改名后，新的一版跟着改名。
- 快照正文：先是源对话当前分支上引用过的素材（只存引用标记，不复制原文），空一行，再是「前情提要：」和提要。
- 展开：素材正文里的引用标记在素材里原位展开，同一版在一条路径上仍然只展开一次（嵌套在快照里的也算）。压缩时，快照连同它里面展开的素材作为一整块提到前情提要前面。
- `@名称` 和对话标题撞名时，按素材算；直接 @「前情：…」就是普通的素材引用，用它现在的那一版。
- 编辑一条已发送的消息时，只认素材（快照显示为 `@前情：…`），不会触发新的压缩。
- 代码：`Inkstone/Chat/ConversationReferences.swift`（`ChatEngine` 的扩展）；嵌套展开在 InkstoneKit 的 `AssetExpansion`。

### 待定

- 素材多了以后，除了在概览里看见，还要不要做：新对话沿用某个对话的素材、素材组、输入框上方提示「要 @ 某某吗」。
- 上下文用量里，素材单独算一块。

---

## English

Settled with the author on 2026-12-03: how assets enter the writing flow; the interface was settled on 2026-12-04. What is still open is under "Open questions" at the end. In code the type is called `Asset`.

### Starting point

- Adding an asset is simple: upload a file (such as `.md`) or type it into the asset library. An asset is one document of any length, not split into form fields.
- The hard part is how assets enter the writing flow. That touches the context, compression and the data structure of the conversation tree. The rules below are settled.

### References

- **Assets are referenced only with @ inside a conversation; there are no project-level references.** There is no "always-on project asset". To use an asset in a conversation, @ it in that conversation.
  - Suggested practice: @ the world and the setting at the start, and @ characters and details when they are needed.
  - Example: conversation 1, "In @World1, let @Character1 enter @Scene1 naturally…"; conversation 2, "In @World1, let @Character2 run into @Character1, who already appeared in @Conversation1, at @Scene6…".
- **References hang on the conversation tree.** A reference is recorded on a message (which message, which asset, which version), and it applies to the whole branch after that message. A branch that never made the reference does not carry it.
- **A reference is a snapshot.** Assets have versions, and an @ records the version at that moment. Later edits to the asset only affect later @s.
- **Knowing too early is not a concern.** The author references an asset at the right moment. The author knows what the asset contains, and when to reference it is the author's call, so the model gets less information, and more precise information.

### Where assets sit in the context

- **Without compression, an asset sits where it is referenced.** Its full text is expanded in the message containing the @, with a label (for example "[Asset: Character2 · version 3]").
  - The timeline is real: the model sees an asset where it was introduced.
  - Content is only appended; what came before never changes, so the prompt cache stays valid.
  - If the asset later gets a new version and is @'d again, the new version appears at the new reference and the old one stays where it was, so earlier text always matches the setting of its time.
- **Assets are not gathered after the system prompt.** Placed up front, every new asset would invalidate the cache for the whole conversation after it, and the timeline would be scrambled.
- **On compression, assets are moved to the front, unchanged.**
  - Assets referenced before the checkpoint are not given to the utility model to compress. Code places them, verbatim and in their original order, before the story so far, marking where each one was introduced.
  - Code works out from the path which assets were referenced before the checkpoint; it does not rely on the utility model keeping markers in its summary.
  - Assembled order: system prompt → assets referenced before the checkpoint (in order, with where they were introduced) → story so far → original text after the checkpoint (assets expanded in place at each @).
  - Compression rewrites the prefix anyway, so the cache breaks once regardless; moving assets forward costs nothing extra.

### Referencing a conversation

- @ a conversation and you reference a snapshot of **its compressed form**: the assets it referenced first, then its story so far. Referencing it also saves this compressed conversation to the asset library automatically (titled like "Story so far: conversation title"), so it can be @'d again later without compressing again. If the source conversation gets new content, reference it again to update.
- This replaces the earlier two steps ("compress the source conversation and import it into the asset library, then reference it") with one.
- When the new conversation is compressed in turn, the referenced conversation's snapshot is moved forward whole and unchanged, so the assets at its start stay intact.
- Nesting works like JSON: a snapshot can contain snapshots. Only the reference markers in the text need handling; code assembles the rest by structure.

### Data structure (SchemaV8, draft)

- Versions for `Asset`: add `AssetVersion` (immutable text), like the manuscript's `BlockVersion`.
- Add references: message → a version of an asset. An @ in the text is stored as a stable marker and shown as a small tag in the interface.
- No fixed kinds (see below); authors title and group assets themselves.
- Regenerating, editing a message into a new branch and compressing all reassemble along the path and need no special handling. Editing a message keeps the versions it originally referenced unless the author picks again.
- Each reply already records the prompt it used (`systemPromptUsed`); the assembled assets are recorded with it.

### Settled details (2026-12-03)

- **No fixed kinds**: authors title and group assets themselves; there are no preset kinds. The model's existing `kindRaw` stays unused (or becomes free text in SchemaV8).
- **Each version expands once**: if the same version of the same asset appears several times on one path (including nested inside a referenced conversation), it is expanded only at its first appearance, and later ones read "(X version N, see above)". The first appearance is when it enters the story.
- **Assets visible in the Overview**: the assets the current branch carries (version, token count, which message introduced them) appear in the conversation's Overview. The Info pane on the manuscript page shows them too, covering every asset referenced in the project.

### Interface (settled 2026-12-04)

- **One global asset library, shared across projects.** A conversation in any project can @ any asset.
- **Assets are listed in the sidebar and open in the main area**, like the manuscript page: the text in the middle, and the Overview on the right shows the version history and the conversations that referenced it.
- **A new version is made only by clicking Edit and then Save.** Otherwise the asset is read-only; old versions are kept and can be viewed. Each @ pins the version current at that moment: if the asset changes between two @s, the earlier one keeps the old version and the later one uses the new one.
- The first version covers assets and @ assets only; @ conversations come in the next round.

### Implementation (first version, 2026-12-04, shipped in v0.3.0)

- Data: SchemaV8 adds `AssetVersion` (number, title, text; never changed once saved), and `Asset` gains `deletedAt` (trash). A V7 asset's `body` moves into its first version at launch. `kindRaw` and `projects` are no longer used.
- References have no table of their own: message text stores `⟦@version id⟧`, parsed from the path when needed. This marker is the draft's "reference: message → a version of an asset".
- The author types `@name`; on send it becomes a marker for the newest version at that moment. The longest name wins, so no space is needed after it. When a message is edited, the editor shows `@name`, and saving keeps the version the same asset had before.
- Interface: `@name` is shown in the accent colour in conversations. In the message field it stays plain text; matching assets are suggested above it, and once written it shows which assets and versions the message "will reference". It is not an inline tag inside the field, which would need a custom editor in place of the current one; that is left out of the first version.
- Code: parsing and expansion are `AssetMarkers` and `AssetExpansion` in InkstoneKit; the engine is `Inkstone/Chat/AssetLibrary.swift`; the interface is `AssetView.swift`, the sidebar, the message field and the Overview.

### Implementation (@ a conversation, 2026-12-05)

Details settled with the author on 2026-12-05:

- **Compressed when the message is sent.** The author types `@conversation title`; on send, the referenced conversation is snapshotted first, and the message goes out only once that worked. If compression fails, nothing is sent and the draft stays.
- **Only conversations in the same project** can be @'d (not the current one, and not empty ones). A conversation from another project can still be @'d through its snapshot, once it has one, since the asset library is global.
- **The source conversation's own model compresses it**, and the cost is added to that conversation's compression spend.
- **Snapshots are read-only**: they can't be edited by hand; @ the conversation again to update.

Implementation:

- Data: SchemaV9. `Asset.sourceConversationID` records the conversation a snapshot came from; `AssetVersion.sourceNodeID` records the message a version was compressed up to. V8 is frozen in `SchemaV8.swift`.
- A snapshot takes the source conversation's **current branch**, compressed up to its newest message. The source conversation is not changed (no checkpoint is added to it). If the newest message already is a checkpoint, its story so far is used and no model is asked.
- When the same conversation is @'d again and its newest message is still the one of the last snapshot, the last version is reused without compressing; otherwise a new version is saved. A snapshot is titled "前情：conversation title" (Story so far: …); if the conversation was renamed, the new version takes the new name.
- Snapshot text: the assets referenced on the source's current branch (as reference markers, not copies), a blank line, then "前情提要：" and the summary.
- Expansion: reference markers inside an asset's text are expanded in place, and each version is still expanded only once per path (inside snapshots too). On compression, a snapshot moves ahead of the story so far as one piece, together with the assets expanded inside it.
- When `@name` matches both an asset and a conversation title, the asset is meant. @'ing "前情：…" directly is an ordinary asset reference to its current version.
- Editing a sent message only recognises assets (a snapshot shows as `@前情：…`) and never starts a new compression.
- Code: `Inkstone/Chat/ConversationReferences.swift` (a `ChatEngine` extension); nested expansion is in `AssetExpansion` in InkstoneKit.

### Open questions

- Once there are many assets, besides seeing them in the Overview, should there also be: a new conversation reusing another conversation's assets, asset groups, a hint above the message field such as "@ X?"
- Counting assets as their own slice of context usage.
