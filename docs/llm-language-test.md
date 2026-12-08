# 跨语言测试：压缩一致性与语言混淆 / Cross-language test: compression fidelity and language confusion

2026-12-04 首测（claude-opus-5-5、deepseek-v4-pro），2026-12-06 补测（deepseek-flash）

为中英双语做准备而做的一次实测，三个模型跑完全相同的 93 个用例。测试脚本和全部原始输出在本地被 git 忽略的 `local-research/llm-language-test-2026-12-04/` 里，没有进仓库。中文在前，English follows.

---

## 中文

### 一、实验目的

Inkstone 准备做中英双语界面。界面换语言时，发给模型的提示词也可能跟着换语言，但作者写的小说语言不一定跟着变。动手之前要回答三个问题：

1. **压缩保真**：长对话压缩成「前情提要」之后，模型还能不能准确记住人物、地点、事实？专有名词会不会走样？
2. **语言混淆**：提示词语言和故事语言不一致时，模型会不会用错输出语言，会不会把人名、地名翻译或音译掉？
3. **模型选择**：这些行为在不同档次的模型之间是否一致？便宜的模型能不能胜任辅助任务（摘要、标题、压缩、建议）？

前两个问题决定界面双语怎么做、提示词要不要改；第三个问题决定 app 的辅助模型推荐用什么。

### 二、为什么选这三个模型

模型可以放在「能力」和「成本」两个轴上看。实验选了**帕累托前沿上的两个端点**作为代表：

| 位置 | 模型 | 高峰价（每百万 token，输入 / 输出） |
|---|---|---|
| 高能力端 | claude-opus-5-5 | $4 / $20 |
| 低成本端 | deepseek-flash（DeepSeek-V4.1-Flash-1017） | $0.30 / $1.20 |
| 对照点 | deepseek-v4-pro | $1.32 / $3.96 |

- 两个端点代表「目前能买到的最好效果」和「目前能买到的最低成本」。如果两端在某项行为上表现一致，那么**落在前沿上两端之间、或者前沿以内（同价位下能力更弱、或同能力下更贵）的模型**，这一项行为预计也会落在两端结果围出来的范围里。
- deepseek-v4-pro 是首测时用的模型，保留下来作为一个中间点，用来检验「中间的模型会落在两端之间」这个假设。
- 价格取自 DeepSeek 官方价格页和测试脚本里的价格表。DeepSeek 区分高峰和低谷价，这里统一按高峰价计，低谷价是一半。

### 三、实验方法

#### 1. 测试材料

由 deepseek-v4-pro 生成两个故事。所有人名、地名和关键事实都先写在作者消息里，作为标准答案：

- 中文故事《雾港》：12 章，正文约 1.6 万字。
- 英文故事《Greyhaven》：5 章，正文约 2.6 万字符。

故意埋了几类陷阱：

- 同音：人名「白露」和船名「白鹭号」拼音都是 Bai Lu。
- 名字本身是普通词：高明、安然、陈默；英文的 Crane、Heron、Pike 同时是鸟名或鱼名。
- 容易被意译的地名：雾港、鲸骨湾、灯塔街、码头商会；Greyhaven、Blackwater Cove、Harbour Guild。
- 只在作者消息里出现、正文没写的事实：信的内容、白露的身份、提货单编号。

#### 2. 提示词变体

| 变体 | 内容 |
|---|---|
| 中文 | app 现在用的提示词原文 |
| 英文 | 中文提示词的直译 |
| 中文 + 约束 | 末尾加一句：用和原文相同的语言写；人名、地名、组织名、船名等专有名词照原文照抄，不翻译、不音译 |
| 英文 + 约束 | 同一句话的英文版 |

#### 3. 测试任务（每个模型 93 个用例，三个模型完全相同）

| 任务 | 做法 | 用例数 |
|---|---|---|
| 压缩 | 中文故事用中、英、英 + 约束各压缩 2 次；英文故事用英、中、中 + 约束各压缩 1 次 | 9 |
| 答题 | 只给前情提要，答事实题（中文 22 题、英文 11 题）；另有一份读全文的基线 | 11 |
| 续写 | 只给前情提要，写下一章；检查名字和作者的长期要求（每章以天气开头、不用「仿佛」、全角引号） | 6 |
| 正文写作 | 中文故事配英文系统提示词，作者要求分别用中、英文写；英文故事配中文系统提示词 | 7 |
| 辅助任务 | 单条摘要、路径摘要、主稿摘要、标题、建议；四种变体 × 两个故事 | 60 |

请求的组织方式和 app 一致：

- 系统提示词就是 app 的写作提示词，含按模型系列的调整（flash 用 DeepSeek 那一份）。
- 压缩时把整段对话加压缩指令作为最后一条用户消息。
- Claude 的辅助任务用 effort low；DeepSeek 不设 max_tokens。

#### 4. 评分

- **语言**：按汉字和拉丁字母的比例判断，> 0.8 为中文，< 0.2 为英文，中间算「混杂」。输出语言和故事语言不一致即算「语言不对」。
- **名字被改**：逐个专有名词匹配原文写法，以及常见的音译、意译写法（如 Greyhaven →「灰港」「格雷黑文」，白鹭号 → Egret、Bailu）。
- **答题**：先用正则自动判分，再逐条人工复核。
- **续写和正文**：语言、名字、天气开头、「仿佛」次数、半角引号次数。
- 自动检查里有一类「名字写错一个字」的检查误报很多（「白鹭刺青」「盐仓码头」都会被标出），不计入统计；逐条看过，没有真的写错。
- 补测前先用同一套统计脚本复算了首测两个模型的数字，结果和首测完全一致，确认三个模型的口径相同。

### 四、结果

#### 1. 压缩保真：三个模型都没有问题

| | claude-opus-5-5 | deepseek-v4-pro | deepseek-flash |
|---|---|---|---|
| 只看前情提要答题（人工复核后） | 全对 | 全对 | 全对 |
| 只在作者消息里出现的三个事实 | 记住 | 记住 | 记住 |
| 白露 / 白鹭号混淆 | 无 | 无 | 无 |
| 续写：语言、名字、天气开头、不用「仿佛」、全角引号 | 全部做到 | 全部做到 | 全部做到 |

- 自动判分标错的题，人工复核后都是对的。典型的是第 10 题（按潮汐历，白鹭号什么时候能靠岸）：标准答案要求出现「无潮月」，模型直接答了日期「十一月初七」，这是正确答案。三个模型都有这种情况。
- flash 的 6 章续写全部以天气开头，例如「十一月初七这天，雾港一整天没起雾，北风把海面刮得发亮」。

#### 2. 语言混淆：只在提示词语言和故事语言不一致时出现

辅助任务和压缩的输出，格子里是「语言不对 / 名字被改」，括号里是输出总数：

| 故事 | 提示词 | claude-opus-5-5 | deepseek-v4-pro | deepseek-flash |
|---|---|---|---|---|
| 中文 | 中文（现在的 app） | 0 / 0（10） | 0 / 0（10） | 0 / 0（10） |
| 中文 | 中文 + 约束 | 0 / 0（8） | 0 / 0（8） | 0 / 0（8） |
| 中文 | 英文 | 1 / 1（10） | 1 / 1（10） | 2 / 2（10） |
| 中文 | 英文 + 约束 | 0 / 0（10） | 0 / 0（10） | 0 / 0（10） |
| 英文 | **中文（现在的 app）** | **7 / 7（8）** | **8 / 8（8）** | **8 / 7（8）** |
| 英文 | 中文 + 约束 | 1 / 0（8） | 0 / 0（8） | 0 / 0（8） |
| 英文 | 英文 | 0 / 0（8） | 0 / 0（8） | 0 / 0（8） |
| 英文 | 英文 + 约束 | 0 / 0（7） | 0 / 0（7） | 0 / 0（7） |

各模型具体错在哪里：

- **中文提示词处理英文故事**（最严重的一格）：
  - 三个模型的单条摘要、路径摘要、主稿摘要、标题几乎全部写成中文，名字被翻译：Ada Marlowe →「阿达·马洛」，Silas Crane →「赛拉斯·克兰」，Heron →「苍鹭号」，Blackwater Cove →「黑水湾」。同一个 Greyhaven 在不同请求里分别变成「灰港」和「格雷黑文」。
  - 压缩的表现不同：Claude 和 pro 的输出中英夹杂、名字大多保留英文，但仍有 Heron →「苍鹭」、Harbour Guild →「港务 / 行会」；**flash 整份写成中文，检查的 16 个专有名词里有 15 个被翻掉**（Ada →「艾达」，Silas Crane →「塞拉斯」「克莱恩」）。
  - 但从这份提要续写的正文，三个模型都仍然是英文，名字也是对的：正文写作跟着对话正文的语言走，不受提要影响。
- **英文提示词处理中文故事**（偶发）：
  - Claude：1 条单条摘要变成英文。
  - pro：主稿摘要整段变成英文，出现 Lin Yanqiu、Whale Bone Bay；白鹭号被写成 Bailu，和人名白露的拼音一模一样。
  - flash：主稿摘要和 1 条单条摘要变成英文，白鹭号写成 Egret，望潮楼写成 Tidewatch。
- **加了约束句以后**：三个模型的「名字被改」都是 0。唯一的「语言不对」是 Claude 在英文故事上的 1 条单条摘要，输出是中英混杂，名字仍保留英文。

#### 3. 正文写作：三个模型都很稳

中文故事配英文系统提示词，不管作者用中文还是英文提要求，三个模型写出来的都是中文，名字准确，用全角引号；英文故事配中文系统提示词，写出来也都是英文。主模型跟着对话正文的语言走，出问题的只是辅助任务。

#### 4. 成本和速度（同样 93 个用例）

| | claude-opus-5-5 | deepseek-v4-pro | deepseek-flash |
|---|---|---|---|
| 花费 | $4.52 | $0.99 | **$0.20** |
| 相对 flash | 约 23 倍 | 约 5 倍 | 1 |
| 压缩平均耗时 | 45 秒 | 69 秒 | **16 秒** |
| 续写平均耗时 | 33 秒 | 68 秒 | **15 秒** |

pro 首测实际花了 $1.41、131 次请求，多出来的是测试脚本出错后的重跑；上表只算三个模型共同的 93 个用例。耗时各只测了一轮，受网络和服务端负载影响，只能看量级。

### 五、结果评价

#### 1. 结论

1. **压缩是可靠的。** 三个模型在这个篇幅下都能完整保留事实和专有名词，包括只在作者消息里出现的设定。
2. **语言混淆的根源是指令语言，而不是模型能力。** 提示词语言和故事语言不一致时，高能力端和低成本端出现了同一种失败；最好的模型也在 8 个输出里错了 7 个。问题出在「提示词用什么语言，模型就倾向于用什么语言回答」这个普遍倾向上，换更强的模型解决不了。
3. **一句约束就能修好，而且在两端都有效。** 这是最重要的结论：修复手段不依赖模型档次。
4. **能力差异体现在出错的程度上，而不是出不出错。** 同样是用错语言，Claude 和 pro 的压缩输出还保留了大部分英文名字，flash 则翻掉了几乎全部。没有约束句时，越弱的模型错得越彻底。
5. **对 app 的建议：**
   - 所有辅助提示词加上约束句（2026-12-04 决定和提示词多语言一起往后推，现在 app 里还没有加）。
   - 不需要「写作语言」设置项：加了约束以后，辅助模型跟着正文语言走就够准了。
   - 「建议」比较特殊：它是替作者想「下一句对 AI 说什么」，应该用作者的语言（多半是界面语言），而不是故事的语言。
   - 在加了约束句的前提下，flash 档次的模型足以胜任辅助模型：质量和 Claude 持平，成本约为二十分之一，速度最快。

#### 2. 帕累托前沿上的位置

〔推断〕本节是根据两个端点的结果推出来的，不是测出来的。

**在这个任务上，pro 落在前沿以内。** 首测时 pro 作为单独的一个点，看不出它的位置。加上 flash 以后可以看到：在本实验测到的所有指标上，pro 和 flash 质量基本相同（英文提示词处理中文故事时 pro 少错 1 个，中文提示词压缩英文故事时 pro 少翻一些名字），但成本是 flash 的 5 倍，速度也更慢。对于「辅助任务」这个用途，pro 被 flash 支配。

这和「中间的模型会落在两端结果之间」的假设基本一致：pro 的大多数结果在 Claude 和 flash 之间，或者和其中一端相同。例外有两处：中文提示词处理英文故事时，pro 有 8 个输出改了名字，比两端（各 7 个）多 1 个，这在噪声范围内；压缩耗时 pro 是三者里最长的，速度这一项不在两端之间。

**对其他模型的预估：**

| 模型落在哪里 | 举例（类别） | 预估表现 | 把握 |
|---|---|---|---|
| 前沿上、两端之间 | 各家的中档模型 | 压缩保真没问题；不加约束时出现同样的语言混淆，严重程度在 Claude 和 flash 之间；加约束后接近 0 | 较高：两端的定性结论一致，中间点 pro 也印证了 |
| 前沿以内 | 同价位下能力更弱、或同能力下更贵的模型 | 质量结论同上，只是性价比更差 | 较高 |
| 高于 Claude 的能力端 | 以后的更强模型 | 压缩保真同样没问题；语言混淆**不会因为能力更强而自动消失**，仍需要约束句 | 中等：根据「最强的模型也错 7/8」推断 |
| 低于 flash 的成本端 | 本地运行的小模型（通过 Ollama、LM Studio 接入的 7B–14B 量化模型） | **无法预估。** 这已经超出两个端点围出的范围，是外推而不是内插。小模型可能连约束句都跟不住，长上下文压缩也可能丢事实 | 低 |

这个预估依赖两个假设：

- **单调性**：在「能力 × 成本」这个平面上，本实验测的几项行为随模型能力单调变化，不会在中间突然变差。目前只有一个中间点（pro）能支持这个假设。
- **前沿位置**：两个端点在前沿上的位置，依据的是公开价格和一般能力，不是在本任务上测出来的。在本任务上，质量指标在两端都接近满分（天花板效应），所以这个实验本身没办法区分两端的质量差距，只能确认「两端都够用」。

### 六、未解决的问题

#### 1. 实验本身的局限

- **篇幅太短**：故事只有约 2 万 token，只压缩了一次。几十万字的长篇、多次压缩叠加（提要的提要）时，信息会不会逐级衰减，没有测。
- **重复次数太少**：每种组合只跑 1–2 次，没有方差估计。「Claude 1/10、flash 2/10」这样的小差异在噪声范围内，不能当作模型之间的差距。
- **评分的独立性**：人工复核是 Claude 自己做的，没有第二个人或第二个模型独立评分。名字检查靠正则列出的常见译法，没列到的译法会漏判。
- **测试故事由 deepseek-v4-pro 生成**：故事的文风、措辞可能对 DeepSeek 系的模型更友好。故事里还有它自己加的别称（「沈玛丽」「高副署长」），评分时考虑了，但可能还有没发现的。
- **只测了中英两种语言**，也没测混合语言的故事（比如中文小说里有英文人名）。
- **成本和耗时只测了一轮**：耗时受网络和负载影响大；DeepSeek 按高峰价计，低谷时段实际花费减半；Claude 和 DeepSeek 的缓存计费方式也不同。

#### 2. 关于模型选择

- **低于 flash 的模型没测。** Inkstone 支持 Ollama 和 LM Studio，用户完全可能把本地小模型设为辅助模型。这是最需要补的一个点。
- **前沿上的两个端点是按价格和一般能力选的**，没有在本任务上直接验证。要更扎实，至少还需要一个前沿上的中间点（不是像 pro 这样在前沿以内的点）。
- **其他厂商的模型**（OpenAI、Gemini）没测，它们的提示词遵循习惯可能不同。

#### 3. 关于 app

- **约束句还没加进 app。** 目前英文用户写英文小说时，摘要、标题、主稿摘要仍会变成中文、名字被翻译。英文版使用指南里已经写明了这个限制，但问题本身还在。
- **「建议」该用什么语言还没定。** 它应该用作者的语言，这和其他辅助任务「跟着故事语言走」的规则相反，需要单独设计。
- **辅助模型的默认推荐还没定。** 本实验支持用 flash 档次的模型做辅助模型，但要不要在 app 里给出默认推荐、怎么呈现，属于产品决定，要先讨论。

#### 4. 下一步可以做的实验

1. 长篇和多次压缩：用 10 万字以上的故事，连续压缩 3–5 次，看事实的保留率随压缩次数怎么变化。
2. 本地小模型：选两三个常见的 7B–14B 模型，跑同样的 93 个用例，确认约束句在低端是否仍然有效。
3. 加重复次数：关键的几格（中文提示词 × 英文故事、加约束后的各格）每格跑 5–10 次，给出出错率的区间。
4. 独立评分：换一个模型或请人对答题和名字检查做第二轮评分，计算一致率。
5. 在 app 里加上约束句之后，用真实的英文写作流程回归一遍。

---

## English

### 1. Purpose

Inkstone is getting a bilingual (Chinese / English) interface. When the interface language changes, the prompts sent to the model may change language with it, but the language of the author's novel does not necessarily follow. Before building anything, we wanted answers to three questions:

1. **Compression fidelity**: after a long conversation is compressed into a story-so-far, does the model still recall characters, places and facts accurately? Do proper nouns survive intact?
2. **Language confusion**: when the prompts are in a different language from the story, does the model answer in the wrong language, or translate / transliterate names of people and places?
3. **Model choice**: is this behaviour the same across model tiers? Can a cheap model handle the auxiliary tasks (summaries, titles, compression, suggestions)?

The first two decide how the bilingual interface is built and whether the prompts need to change; the third decides which auxiliary model the app should recommend.

### 2. Why these three models

Models can be placed on two axes, capability and cost. The test uses **the two ends of the Pareto frontier** as representatives:

| Position | Model | Peak price (per million tokens, input / output) |
|---|---|---|
| High-capability end | claude-opus-5-5 | $4 / $20 |
| Low-cost end | deepseek-flash (DeepSeek-V4.1-Flash-1017) | $0.30 / $1.20 |
| Reference point | deepseek-v4-pro | $1.32 / $3.96 |

- The two ends stand for "the best results money can buy today" and "the lowest cost available today". If both ends behave the same way on something, then **models on the frontier between them, or inside it (weaker at the same price, or pricier at the same capability)** should land within the range the two ends mark out.
- deepseek-v4-pro was the model in the first run. It stays as a middle point, to check the assumption that a model in the middle lands between the two ends.
- Prices come from DeepSeek's official pricing page and the test script's price table. DeepSeek has peak and off-peak rates; peak rates are used throughout, and off-peak is half.

### 3. Method

#### 3.1 Test material

Two stories were generated with deepseek-v4-pro. Every name of a person or place and every key fact was first stated in the author's messages, so those messages serve as ground truth:

- A Chinese story, 雾港: 12 chapters, about 16,000 characters of prose.
- An English story, Greyhaven: 5 chapters, about 26,000 characters.

Several kinds of traps were planted:

- Homophones: the person 白露 and the ship 白鹭号 share the same pinyin, Bai Lu.
- Names that are ordinary words: 高明 (clever), 安然 (safe), 陈默 (silent); in English, Crane, Heron and Pike are also birds and fish.
- Place names that invite literal translation: 雾港, 鲸骨湾, 灯塔街, 码头商会; Greyhaven, Blackwater Cove, Harbour Guild.
- Facts stated only in the author's messages, never in the prose: the letter's contents, 白露's identity, the cargo slip number.

#### 3.2 Prompt variants

| Variant | Content |
|---|---|
| Chinese | The app's current prompts, verbatim |
| English | A direct translation of the Chinese prompts |
| Chinese + guard | One sentence appended: write in the same language as the original text; copy proper nouns (people, places, organizations, ships) exactly as written, never translate or transliterate them |
| English + guard | The same sentence, in English |

#### 3.3 Tasks (93 cases per model, identical for all three)

| Task | How | Cases |
|---|---|---|
| Compression | Chinese story: twice each with the Chinese, English and English + guard prompts; English story: once each with the English, Chinese and Chinese + guard prompts | 9 |
| Recall | With only the story-so-far, answer factual questions (22 Chinese, 11 English); plus a full-text baseline | 11 |
| Continuation | Write the next chapter from the story-so-far alone; check names and the author's standing rules (open each chapter with the weather, never use 仿佛 "as if", full-width quotation marks) | 6 |
| Main writing | Chinese story with an English system prompt, the author's request written once in Chinese and once in English; English story with the Chinese system prompt | 7 |
| Auxiliary tasks | Node summary, path summary, manuscript summary, title, suggestions; four variants × two stories | 60 |

Requests were built the way the app builds them:

- The system prompt is the app's writing prompt, including the per-model-family adjustment (flash uses the DeepSeek one).
- For compression, the whole conversation is sent with the compression instruction as the last user turn.
- Claude's auxiliary tasks use effort low; DeepSeek requests carry no max_tokens.

#### 3.4 Scoring

- **Language**: judged by the ratio of CJK characters to Latin letters: above 0.8 is Chinese, below 0.2 is English, anything between is "mixed". An output whose language differs from the story's counts as "wrong language".
- **Names altered**: each proper noun is matched against its original form and common transliterations or translations (e.g. Greyhaven → 灰港 / 格雷黑文, 白鹭号 → Egret / Bailu).
- **Recall**: auto-scored with regular expressions, then every answer reviewed by hand.
- **Continuation and main writing**: language, names, weather opening, count of 仿佛, count of half-width quotation marks.
- One automatic check, for names off by a single character, had many false positives (白鹭刺青 and 盐仓码头 were both flagged). It is left out of the counts; every flag was read, and none was a real misspelling.
- Before the follow-up run, the first run's numbers for the first two models were recomputed with the same scripts and matched exactly, so all three models are scored on the same basis.

### 4. Results

#### 4.1 Compression fidelity: no problems with any of the three

| | claude-opus-5-5 | deepseek-v4-pro | deepseek-flash |
|---|---|---|---|
| Recall from the summary alone (after manual review) | all correct | all correct | all correct |
| The three facts stated only by the author | kept | kept | kept |
| 白露 / 白鹭号 confused | no | no | no |
| Continuation: language, names, weather opening, no 仿佛, full-width quotes | all met | all met | all met |

- Every answer the auto-scorer marked wrong was correct on manual review. The typical case is question 10 (by the tidal calendar, when can the 白鹭号 dock?): the reference answer expected 无潮月 ("the tideless month"), and the model answered with the date itself, 十一月初七, which is correct. All three models did this.
- All six of flash's continuation chapters open with the weather, e.g. "on the seventh day of the eleventh month there was no fog over 雾港 all day, and the north wind scoured the sea bright".

#### 4.2 Language confusion: only when the prompt language differs from the story's

Outputs of the auxiliary tasks and compression; each cell is "wrong language / names altered", with the total number of outputs in brackets:

| Story | Prompt | claude-opus-5-5 | deepseek-v4-pro | deepseek-flash |
|---|---|---|---|---|
| Chinese | Chinese (current app) | 0 / 0 (10) | 0 / 0 (10) | 0 / 0 (10) |
| Chinese | Chinese + guard | 0 / 0 (8) | 0 / 0 (8) | 0 / 0 (8) |
| Chinese | English | 1 / 1 (10) | 1 / 1 (10) | 2 / 2 (10) |
| Chinese | English + guard | 0 / 0 (10) | 0 / 0 (10) | 0 / 0 (10) |
| English | **Chinese (current app)** | **7 / 7 (8)** | **8 / 8 (8)** | **8 / 7 (8)** |
| English | Chinese + guard | 1 / 0 (8) | 0 / 0 (8) | 0 / 0 (8) |
| English | English | 0 / 0 (8) | 0 / 0 (8) | 0 / 0 (8) |
| English | English + guard | 0 / 0 (7) | 0 / 0 (7) | 0 / 0 (7) |

Where each model went wrong:

- **Chinese prompts on the English story** (the worst cell):
  - All three wrote nearly every node summary, path summary, manuscript summary and title in Chinese, with names translated: Ada Marlowe → 阿达·马洛, Silas Crane → 赛拉斯·克兰, Heron → 苍鹭号, Blackwater Cove → 黑水湾. The same Greyhaven became 灰港 in one request and 格雷黑文 in another.
  - Compression differed: Claude and pro produced mixed Chinese and English and kept most names in English, though some were still altered (Heron → 苍鹭, Harbour Guild → 港务 / 行会); **flash wrote the whole summary in Chinese and translated 15 of the 16 proper nouns checked** (Ada → 艾达, Silas Crane → 塞拉斯 / 克莱恩).
  - Yet the prose continued from those summaries was still English with correct names, for all three: main writing follows the language of the conversation, not of the summary.
- **English prompts on the Chinese story** (occasional):
  - Claude: one node summary in English.
  - pro: the whole manuscript summary in English, with Lin Yanqiu and Whale Bone Bay; the ship 白鹭号 became Bailu, exactly the pinyin of the person 白露.
  - flash: the manuscript summary and one node summary in English; 白鹭号 became Egret and 望潮楼 became Tidewatch.
- **With the guard sentence**: altered names were zero for all three. The only wrong-language output was one of Claude's node summaries on the English story, which came out mixed, with the names still in English.

#### 4.3 Main writing: robust on all three

With an English system prompt on the Chinese story, all three wrote Chinese prose with correct names and full-width quotation marks, whether the author's request was in Chinese or English. With the Chinese system prompt on the English story, all three wrote English. The main model follows the language of the conversation; only the auxiliary tasks drift.

#### 4.4 Cost and speed (the same 93 cases)

| | claude-opus-5-5 | deepseek-v4-pro | deepseek-flash |
|---|---|---|---|
| Cost | $4.52 | $0.99 | **$0.20** |
| Relative to flash | about 23× | about 5× | 1 |
| Average compression time | 45 s | 69 s | **16 s** |
| Average continuation time | 33 s | 68 s | **15 s** |

pro's first run actually cost $1.41 over 131 requests; the extra requests were reruns after test-script bugs. The table counts only the 93 cases common to all three. Times come from a single run and depend on the network and server load, so only the order of magnitude means anything.

### 5. Assessment

#### 5.1 Conclusions

1. **Compression is reliable.** At this length all three models kept every fact and proper noun, including settings stated only in the author's messages.
2. **Language confusion comes from the instruction language, not from model capability.** When the prompt and story languages differ, the high-capability end and the low-cost end fail in the same way; even the best model got 7 of 8 outputs wrong. The cause is the general tendency to answer in the language of the prompt, and a stronger model does not fix it.
3. **One guard sentence fixes it, at both ends.** This is the most important finding: the fix does not depend on the model tier.
4. **Capability shows in how badly a model fails, not in whether it fails.** In the same wrong-language case, Claude's and pro's summaries kept most English names, while flash translated nearly all of them. Without the guard, the weaker the model, the more thorough the mistake.
5. **Recommendations for the app:**
   - Add the guard sentence to every auxiliary prompt (on 2026-12-04 this was postponed together with prompt localization; the app does not have it yet).
   - No per-project "writing language" setting is needed: with the guard, the auxiliary model reliably follows the language of the prose.
   - Suggestions are the exception: they are what the author might say next to the AI, so they belong in the author's language (usually the UI language), not the story's.
   - With the guard in place, a flash-tier model is good enough as the auxiliary model: quality on par with Claude, about a twentieth of the cost, and the fastest.

#### 5.2 Position on the Pareto frontier

[Inference] This section is reasoned from the two ends' results; it was not measured.

**On this task, pro sits inside the frontier.** In the first run pro was a single point and its position could not be seen. With flash added: on every metric measured here, pro and flash have about the same quality (pro made one fewer mistake with English prompts on the Chinese story, and translated fewer names when compressing the English story with Chinese prompts), but pro costs five times as much and is slower. For auxiliary tasks, pro is dominated by flash.

This broadly fits the assumption that a middle model lands between the two ends: most of pro's results fall between Claude and flash or equal one of them. There are two exceptions. With Chinese prompts on the English story, pro altered names in 8 outputs, one more than either end (7 each), which is within noise. And pro had the slowest compression of the three, so speed does not fall between the ends.

**Expectations for other models:**

| Where the model sits | Examples (by kind) | Expected behaviour | Confidence |
|---|---|---|---|
| On the frontier, between the ends | Mid-tier models from any vendor | Compression fidelity fine; the same language confusion without the guard, somewhere between Claude and flash in severity; near zero with the guard | Fairly high: both ends agree qualitatively, and the middle point pro confirms it |
| Inside the frontier | Weaker at the same price, or pricier at the same capability | Same quality conclusions, only worse value | Fairly high |
| Beyond Claude on capability | Stronger future models | Compression fidelity fine as well; language confusion **will not disappear just because the model is stronger**, so the guard is still needed | Medium: inferred from "even the strongest model got 7/8 wrong" |
| Below flash on cost | Small local models (7B–14B quantized models through Ollama or LM Studio) | **Cannot be predicted.** This lies outside the range the two ends mark out: extrapolation, not interpolation. A small model may not follow even the guard sentence, and may lose facts when compressing long contexts | Low |

These expectations rest on two assumptions:

- **Monotonicity**: on the capability × cost plane, the behaviours measured here change monotonically with capability and do not suddenly get worse in the middle. So far only one middle point (pro) supports this.
- **Frontier positions**: the two ends were placed on the frontier by public prices and general capability, not by measurements on this task. On this task the quality metrics are near the maximum at both ends (a ceiling effect), so the test itself cannot tell the two ends apart on quality; it can only confirm that both are good enough.

### 6. Open questions

#### 6.1 Limits of the test

- **Too short**: the stories are about 20k tokens and were compressed only once. Whether information decays step by step in novel-length text with repeated compression (a summary of a summary) was not tested.
- **Too few repetitions**: each combination ran only once or twice, with no variance estimate. Small differences such as "Claude 1/10, flash 2/10" are within noise and cannot be read as a gap between models.
- **Independence of scoring**: the manual review was done by Claude itself, with no second person or model scoring independently. The name check relies on a regex list of common renderings; renderings not on the list would be missed.
- **The test stories were written by deepseek-v4-pro**: their style and wording may favour DeepSeek-family models. The stories also contain aliases it added on its own (沈玛丽, 高副署长); scoring took these into account, but there may be others not noticed.
- **Only Chinese and English were tested**, and no mixed-language story (e.g. a Chinese novel with English names).
- **Cost and timing come from a single run**: timing depends heavily on the network and load; DeepSeek is priced at peak rates, and off-peak would cost half; Claude and DeepSeek also bill caching differently.

#### 6.2 Model choice

- **Nothing below flash was tested.** Inkstone supports Ollama and LM Studio, so an author may well set a small local model as the auxiliary model. This is the gap most worth filling.
- **The two ends of the frontier were chosen by price and general capability**, not verified on this task. A firmer result needs at least one more middle point on the frontier (not inside it, as pro is).
- **Other vendors' models** (OpenAI, Gemini) were not tested; their habits in following prompts may differ.

#### 6.3 The app

- **The guard sentence is not in the app yet.** An English-speaking author writing an English novel still gets summaries, titles and manuscript summaries in Chinese, with translated names. The English User Guide states this limitation, but the problem remains.
- **The language for suggestions is undecided.** They should be in the author's language, the opposite of the "follow the story's language" rule for the other auxiliary tasks, so they need their own design.
- **No default auxiliary model is recommended yet.** This test supports a flash-tier model as the auxiliary model, but whether and how the app should recommend one is a product decision to discuss first.

#### 6.4 Possible next experiments

1. Long text and repeated compression: a story of 100,000+ characters compressed 3–5 times in a row, tracking how fact retention changes with each round.
2. Small local models: two or three common 7B–14B models on the same 93 cases, to see whether the guard sentence still works at the low end.
3. More repetitions: 5–10 runs for each key cell (Chinese prompts × English story, and every cell with the guard), to give error-rate intervals.
4. Independent scoring: a second round of scoring for recall and names by another model or a person, with the agreement rate.
5. Once the guard sentence is in the app, a regression run through a real English writing workflow.
