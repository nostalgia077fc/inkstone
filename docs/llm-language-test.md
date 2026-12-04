# 跨语言测试：压缩一致性与语言混淆 / Cross-language test: compression fidelity and language confusion

2026-12-04 · claude-opus-5-5、deepseek-v4-pro

为中英双语做准备而做的一次实测。测试脚本和全部原始输出在本地被 git 忽略的 `local-research/llm-language-test-2026-12-04/` 里，没有进仓库。中文在前，English follows.

---

## 中文

### 要回答的问题

1. 压缩成前情提要以后，模型还能不能准确记住人物、地点和事实，名字会不会走样？
2. 提示词的语言和故事的语言不一致时（比如界面换成英文、提示词也跟着变成英文，而作者写的是中文小说），模型会不会用错语言，会不会把人名、地名翻译或音译掉？

### 怎么测的

- **测试材料**：用 deepseek-v4-pro 生成了两个故事，人名、地名和事实都写在作者消息里，作为标准答案。
  - 中文故事《雾港》，12 章，正文约 1.6 万字。
  - 英文故事《Greyhaven》，5 章，正文约 2.6 万字符。
- **故意设的陷阱**：
  - 人名「白露」和船名「白鹭号」拼音相同，都是 Bai Lu。
  - 「高明」「安然」「陈默」本身就是有意义的词。
  - 「雾港」「鲸骨湾」「灯塔街」「码头商会」很容易被意译。
  - 英文这边，Crane、Heron、Pike 本身也是鸟名、鱼名。
- **提示词的四种变体**：
  - 中文：app 现在用的原文。
  - 英文：中文提示词的直译。
  - 中文 + 约束：末尾加一句「用和原文相同的语言来写。人名、地名、组织名、船名等专有名词一律照原文照抄，不要翻译，也不要音译」。
  - 英文 + 约束：同一句话的英文版。
- **请求的组织方式和 app 保持一致**：
  - 系统提示词就是 app 的写作提示词。
  - 压缩时，把整段对话加上压缩指令作为最后一条用户消息发出；压缩和其他辅助任务用 effort low。
  - DeepSeek 请求不设 max_tokens。
- **测了哪些内容**：
  - **压缩**：
    - 中文故事用中文、英文、英文 + 约束三种提示词各压缩两次。
    - 英文故事用英文、中文、中文 + 约束三种提示词各压缩一次。
  - **答题**：只给模型前情提要，让它回答事实题（中文 22 题，英文 11 题），再和给全文时的答题结果对比。
  - **续写**：只给前情提要，接着写下一章。检查名字，以及作者的长期要求有没有保住：每章开头写天气、不用「仿佛」。
  - **辅助任务**：单条摘要、进度概要、主稿摘要、标题、建议，四种变体在两个故事上都跑一遍。
  - **正文写作**：
    - 中文故事配英文系统提示词，作者的要求分别用中文和英文写。
    - 英文故事配中文系统提示词。
- 判定方法：语言按汉字和拉丁字母的比例判断；名字逐条匹配原文写法和常见的音译、意译写法；答题先自动判分，再逐条人工复核。

### 结果

**压缩后的一致性：没发现问题。**

- 12 份中文前情提要（两个模型、三种提示词、各压缩两次），答题全部正确，和看全文时一样。自动判分判错了 4 题，人工复核后答案都对。
- 有三个事实只在作者消息里出现、正文没写：信的内容、白露的身份、提货单编号。这三题也都答对了。说明压缩会把作者消息里定下的设定一起整理进去。
- 所有专有名词都照原文保留。白露和白鹭号没有混淆，「高明」「安然」也没有被当成普通词。
- 从前情提要续写的 12 章（两个故事各 6 章）：
  - 语言都正确，名字准确；
  - 都以天气开头；
  - 中文续写都没有用「仿佛」，都用全角引号。

**语言混淆：出在提示词和故事语言不一致的时候。**

辅助任务和压缩的输出（每格大约 8–10 个）：

| 故事 | 提示词 | 语言不对 | 名字被改 |
|---|---|---|---|
| 中文 | 中文（现在的 app） | 0 | 0 |
| 中文 | 英文 | Claude 1 / DeepSeek 1 | Claude 1 / DeepSeek 1 |
| 中文 | 英文 + 约束 | 0 | 0 |
| 英文 | **中文（现在的 app）** | **Claude 7/8，DeepSeek 8/8** | **Claude 7/8，DeepSeek 8/8** |
| 英文 | 中文 + 约束 | Claude 1（中文句子，但名字保留英文） | 0 |
| 英文 | 英文 | 0 | 0 |

典型的错误：

- **中文提示词处理英文故事**：
  - 主稿摘要里的名字被翻得面目全非：Ada Marlowe →「阿达·马洛」，Greyhaven →「格雷黑文」，Silas Crane →「赛拉斯·克兰」，Heron →「苍鹭号」，Blackwater Cove →「黑水湾」。
  - 同一个 Greyhaven，在不同请求里有时写「灰港」，有时写「格雷黑文」，前后不一致。
- **英文提示词处理中文故事**（偶发）：
  - DeepSeek 写的主稿摘要整段变成了英文，出现 Lin Yanqiu、Whale Bone Bay；「白鹭号」被写成 Bailu，和人名「白露」的拼音完全一样。
  - Claude 有一次单条摘要也变成了英文。
- **压缩稍好一些**：用中文提示词压缩英文故事，输出是中英夹杂。名字大多保留英文，但仍有 Heron →「苍鹭」、Harbour Guild →「港务 / 行会」这样的改动。之后从这份提要续写，正文仍然是英文，名字也正确。

**正文写作很稳。** 中文故事配英文系统提示词，不管作者用中文还是英文提要求，两个模型写出来的都是中文，名字准确，用全角引号。英文故事配中文系统提示词，写出来也是英文。主模型跟着对话正文的语言走，出问题的只是辅助任务。

### 对设计的启示

1. **现在的 app 已经有这个问题**：英文用户用 Inkstone 写英文小说时，摘要、标题、主稿摘要会变成中文，名字也会被翻译。不管做不做界面双语，这个都要修。
2. **一句约束就很有效**：加上「用和原文相同的语言写；专有名词照原文照抄，不翻译、不音译」以后，名字被改是 0 次，语言不对只剩 1 次（而且那次名字也是保留的）。所有辅助提示词都应该加上这句。
3. **不需要「写作语言」设置项**：加了约束以后，辅助模型跟着正文语言走就够准了，不用让作者在每个项目里选写作语言。
4. **「建议」比较特殊**：它是替作者想「下一句对 AI 说什么」，应该用作者的语言（多半就是界面语言），而不是故事的语言。

### 局限

- 故事只有约 2 万 token，只压缩了一次。几十万字的长篇、多次压缩叠加的情况没有测。
- 每种组合只跑了 1–2 次，偶发错误出现的频率只能大致估计。
- 测的是两个模型。辅助模型如果换成更小的模型，表现可能不同。
- 测试用的故事由 deepseek-v4-pro 生成，故事里有它自己加的别称（「沈玛丽」「高副署长」），判定时已经考虑进去。

### 花费

claude-opus-5-5 共 94 次请求，约 $4.52；deepseek-v4-pro 共 131 次，约 $1.41（其中有一部分是因测试脚本出错而重跑的请求）。

---

## English

### Questions

1. After a conversation is compressed into a story-so-far, does the model still recall characters, places and facts accurately, and do names survive intact?
2. When the prompts are in a different language from the story (e.g. the UI and its prompts switch to English while the author writes a Chinese novel), does the model answer in the wrong language, or translate / transliterate proper nouns?

### Method

- **Test material**: two stories generated with deepseek-v4-pro. Every name and fact was stated in the author's messages, so those messages serve as ground truth.
  - A Chinese story, 雾港: 12 chapters, about 16,000 characters of prose.
  - An English story, Greyhaven: 5 chapters, about 26,000 characters.
- **Deliberate traps**:
  - The person 白露 and the ship 白鹭号 share the same pinyin, Bai Lu.
  - The names 高明 (clever), 安然 (safe) and 陈默 (silent) are ordinary words.
  - Place names such as 雾港, 鲸骨湾, 灯塔街 and 码头商会 invite literal translation.
  - On the English side, Crane, Heron and Pike are also birds and fish.
- **Four prompt variants**:
  - Chinese: the app's current prompts, verbatim.
  - English: a direct translation of those prompts.
  - Chinese + guard, with this sentence appended: "Write in the same language as the original text. Copy every proper noun (people, places, organizations, ships, objects) exactly as written; do not translate or transliterate it."
  - English + guard: the same guard sentence, in English.
- **Requests were built the way the app builds them**:
  - The system prompt is the app's writing prompt.
  - For compression, the whole conversation is sent with the compression instruction as the last user turn. Compression and the other auxiliary tasks use effort low.
  - DeepSeek requests carry no max_tokens.
- **What was tested**:
  - **Compression**:
    - The Chinese story, twice each with the Chinese, English and English + guard prompts.
    - The English story, once each with the English, Chinese and Chinese + guard prompts.
  - **Recall**: with only the story-so-far, the model answers factual questions (22 Chinese, 11 English). The answers are compared with a full-text baseline.
  - **Continuation**: the next chapter is written from the story-so-far alone. It is checked for names and for the author's standing rules: open each chapter with the weather, and never use 仿佛 ("as if").
  - **Auxiliary tasks**: node summary, path summary, manuscript summary, title and suggestions, run with all four variants on both stories.
  - **Main writing**:
    - The Chinese story with an English system prompt, and the author's request written once in Chinese and once in English.
    - The English story with the Chinese system prompt.
- Language was judged by the ratio of CJK characters to Latin letters. Names were matched against their original form and common transliterations or translations. Recall answers were auto-scored, then every answer was reviewed by hand.

### Results

**Compression fidelity: no problems found.**

- 12 Chinese summaries (two models, three prompts, two runs each) answered every question correctly, the same as the full-text baseline. The auto-scorer marked 4 answers wrong; all of them were correct on manual review.
- Three facts appeared only in the author's messages, never in the prose: the letter's contents, 白露's identity and the cargo slip number. All three were also recalled. Compression folds the author's stated settings into the summary.
- Every proper noun was kept verbatim. 白露 and 白鹭号 were never confused, and 高明 and 安然 were never read as ordinary words.
- In the 12 continuation chapters written from summaries (6 per story):
  - the language and names were correct;
  - every chapter opened with the weather;
  - the Chinese chapters never used 仿佛 and always used full-width quotation marks.

**Language confusion: it happens when the prompt language differs from the story's.**

Outputs of the auxiliary tasks and compression, roughly 8–10 per cell:

| Story | Prompt | Wrong language | Names altered |
|---|---|---|---|
| Chinese | Chinese (current app) | 0 | 0 |
| Chinese | English | Claude 1 / DeepSeek 1 | Claude 1 / DeepSeek 1 |
| Chinese | English + guard | 0 | 0 |
| English | **Chinese (current app)** | **Claude 7/8, DeepSeek 8/8** | **Claude 7/8, DeepSeek 8/8** |
| English | Chinese + guard | Claude 1 (a Chinese sentence, but names kept in English) | 0 |
| English | English | 0 | 0 |

Typical failures:

- **Chinese prompts on the English story**:
  - In the manuscript summary, names were rewritten beyond recognition: Ada Marlowe → 阿达·马洛, Greyhaven → 格雷黑文, Silas Crane → 赛拉斯·克兰, Heron → 苍鹭号, Blackwater Cove → 黑水湾.
  - Greyhaven became 灰港 in one request and 格雷黑文 in another, so the same name was rendered inconsistently.
- **English prompts on the Chinese story** (occasional):
  - DeepSeek wrote the whole manuscript summary in English, with Lin Yanqiu and Whale Bone Bay. The ship 白鹭号 became Bailu, which is exactly the pinyin of the character 白露.
  - Claude once wrote a node summary in English.
- **Compression fared somewhat better**: with the Chinese prompt on the English story it produced mixed Chinese and English. Most names stayed in English, but some were still altered: Heron → 苍鹭, Harbour Guild → 港务 / 行会. Continuing from that summary still produced English prose with correct names.

**Main writing is robust.** With an English system prompt on the Chinese story, both models wrote Chinese prose with correct names and full-width quotation marks, whether the author's request was in Chinese or English. With the Chinese system prompt on the English story, they wrote English. The main model follows the language of the conversation; only the auxiliary tasks drift.

### Implications for the design

1. **The current app already has this bug**: an English-speaking author writing an English novel gets summaries, titles and manuscript summaries in Chinese, with translated names. This needs fixing whether or not the UI becomes bilingual.
2. **One guard sentence is enough**: "write in the language of the original text; copy proper nouns exactly, never translate or transliterate". With it, altered names dropped to zero and wrong-language outputs to one, and that one still kept the names. Every auxiliary prompt should include it.
3. **No per-project "writing language" setting is needed**: with the guard, the auxiliary model reliably follows the language of the prose.
4. **Suggestions are the exception**: they are what the author might say next to the AI, so they belong in the author's language (usually the UI language), not the story's.

### Limitations

- The stories are about 20k tokens and were compressed only once. Novel-length text and repeated compression were not tested.
- Each combination ran only once or twice, so the rate of occasional errors is a rough estimate.
- Only two models were tested; a smaller auxiliary model may behave differently.
- The test stories were written by deepseek-v4-pro, which added its own aliases (沈玛丽, 高副署长). The scoring took these into account.

### Cost

claude-opus-5-5: 94 requests, about $4.52. deepseek-v4-pro: 131 requests, about $1.41; some of these were reruns caused by bugs in the test script.
