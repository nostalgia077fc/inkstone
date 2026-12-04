# 素材库设计 / Asset library design

中文在前，English follows.

---

## 中文

2026-12-03 和作者讨论定下了素材怎么进入写作流程。界面还没定，见文末「待定」。代码里的类型叫 `Asset`。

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

### 待定

- 素材库的界面：在哪里打开、怎么浏览、怎么编辑。
- 素材多了以后，除了在概览里看见，还要不要做：新对话沿用某个对话的素材、素材组、输入框上方提示「要 @ 某某吗」。
- 上下文用量里，素材单独算一块。

---

## English

Settled with the author on 2026-12-03: how assets enter the writing flow. The interface is not decided yet; see "Open questions" at the end. In code the type is called `Asset`.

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

### Open questions

- The asset library interface: where it opens, how to browse it, how to edit.
- Once there are many assets, besides seeing them in the Overview, should there also be: a new conversation reusing another conversation's assets, asset groups, a hint above the message field such as "@ X?"
- Counting assets as their own slice of context usage.
