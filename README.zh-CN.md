# Inkstone

[English](README.md) | 中文

一个用大语言模型写小说的 macOS 客户端。对话会分出分支，而不是被覆盖：每一次重新生成、编辑和回滚都保留为一条分支，随时可以回去。

状态：早期（0.4.1），个人使用。数据格式在版本之间仍可能变化。每次升级数据结构前，app 会自动备份数据库；万一数据库打不开，app 不会崩溃，而是说明原因，并让你把数据和备份复制出来。

## 功能

- **分支对话**
  - 重新生成回复（可以换一个模型）、编辑任意一条消息、回滚到任意位置，每一种操作都会开出一条分支。
  - 结构图和分支列表展示整棵树，点击节点即可跳转。
- **主稿**：每个项目一份，点项目名打开。对话是草稿纸，主稿只放已经想定的内容：在任意对话、任意分支里把一段写到满意，点「添加到主稿末尾」定稿，在中间写自己的衔接段落，给某一块标上星就成为目录里的标题。编辑保存为版本，来源回复始终不变。每次改动都有记录，⌘S 存里程碑，顶部的摘要由辅助模型自动更新。
- **使用指南**：第一次打开时自动加入一个指南项目和一个示例故事；之后也可以从 帮助 ▸ 添加使用指南 再次加入，不会动你自己的内容。有中英两版，跟界面语言一致。英文支持还不完善：发给模型的提示词目前只有中文，摘要等辅助输出可能会是中文。
- **服务商**
  - Anthropic、OpenAI 兼容接口（OpenAI、DeepSeek、OpenRouter、Ollama、LM Studio……）和 Google Gemini。
  - API 密钥只存放在 macOS 钥匙串里。
- **写作提示词分层**：基础写作规范、按模型系列的调整、项目文风、本对话说明。每条回复都会记录生成时使用的提示词。
- **阅读**：回复以 Markdown 渲染，支持表格和 LaTeX 公式。书卷字体，回复字号和界面字号分开设置，还有可以一路读下去的审阅模式。
- **上下文压缩**：对话接近预算时，较早的消息由对话自己的模型压缩成一份可编辑的「前情提要」。
- **素材库**：人物、地点、设定和笔记，所有项目共用。可以新建，也可以导入 .md、.txt 文件；每次编辑保存为新的一版。在对话里输入 @ 加名字引用：模型在引用的位置看到素材原文，钉住当时的那一版，压缩时原样保留。也可以 @ 同一个项目里的另一个对话，引用它压缩后的样子：发送时把那个对话（连同它引用过的素材）压缩成一份只读的快照，存进素材库，那个对话没有新内容时直接复用。
- **导出与导入**：以项目为单位。主稿可以导出成 Markdown 或纯文本；整个项目可以导出成一个文件夹（完整数据加给人读的 Markdown，不含 API 密钥），在另一台 Mac 上导入成一份副本，素材按身份复用，引用的内容逐字节不变。
- **辅助模型**（可选）：节点摘要和路径摘要、自动标题、下一句该说什么的建议。
- **中英双语界面**：默认跟随系统语言，可以在 设置 ▸ 通用 ▸ 语言 里切换。
- **费用估算**：基于 [LiteLLM 的公开价格表](https://github.com/BerriAI/litellm)，每周更新，可以手动覆盖。

计划中的工作和已做的决定列在 [TODO.md](TODO.md) 里（中文）。[docs/](docs/) 里的设计文档都是中英双语。

## 环境要求

- macOS 26 或更高版本
- Xcode 26 或更高版本
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`），仅在修改 `project.yml` 时需要

## 构建与运行

```bash
git clone <本仓库地址>
cd inkstone
open Inkstone.xcodeproj
```

运行 `Inkstone` scheme。Swift Package Manager 会拉取唯一的依赖 [SwiftMath](https://github.com/mgriebling/SwiftMath)。

然后打开 设置（⌘,）▸ 服务商，添加一个服务商并填入 API 密钥。

### 签名

默认使用临时（ad hoc）签名，足以构建和运行。若想要稳定的签名，让 macOS 不再在每次重新构建后询问钥匙串访问权限，请使用你自己的 Apple Developer 团队：

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

然后在 `Config/Local.xcconfig` 中设置 `DEVELOPMENT_TEAM`。这个文件已被 git 忽略。

### 项目文件

`Inkstone.xcodeproj` 由 `project.yml` 生成。修改 target、设置或文件结构之后，需要重新生成：

```bash
xcodegen generate
```

## 测试

```bash
xcodebuild test -scheme Inkstone
```

运行 app 测试：用内存数据库和一个按脚本回复的假模型测试对话引擎，不需要联网。

```bash
cd Packages/InkstoneKit && swift test
```

运行平台无关核心库的测试：服务商接入、树布局、Markdown、价格和提示词。

## 目录结构

| 路径 | 内容 |
| --- | --- |
| `Inkstone/` | macOS app：SwiftUI 视图、SwiftData 模型、对话引擎 |
| `Packages/InkstoneKit/` | 不含界面的核心库：各服务商的接入与流式输出、树索引与布局、Markdown 和公式解析、提示词、价格 |
| `InkstoneTests/` | app 测试（对话引擎、压缩） |
| `Inkstone/Localizable.xcstrings` | 界面文字：源语言是简体中文，附英文译文 |
| `Tools/l10n_en.py` | 把英文译文写进文字目录；`--check` 列出缺译和多余的 key |
| `Tools/make_seed.py` | 生成使用指南（帮助 ▸ 添加使用指南）和 Debug 测试数据（开发 ▸ 载入测试数据） |
| `docs/` | 设计文档和测试报告，中英双语 |

数据保存在 app 沙盒中，暂未启用 iCloud 同步。
