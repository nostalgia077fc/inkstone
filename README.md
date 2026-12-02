# Inkstone

English | [中文](README.zh-CN.md)

A macOS writing client for working on fiction with large language models. Conversations branch instead of being overwritten. Every regeneration, edit and rollback is kept as a branch you can return to.

Status: early (0.1.0), personal use. The data format may still change between versions. The app backs up its store automatically before each schema upgrade.

## Features

- **Branching conversations**
  - Regenerate a reply, possibly with another model; edit any message; roll back to any point. Each one opens a branch.
  - A map (结构) and a branch list show the whole tree. Click a node to jump there.
- **Providers**
  - Anthropic, OpenAI-compatible endpoints (OpenAI, DeepSeek, OpenRouter, Ollama, LM Studio…) and Google Gemini.
  - API keys are stored in the macOS Keychain only.
- **Writing prompt layers**: base writing guidelines, model-family notes, project style and conversation instructions. Each reply records the prompt it was generated with.
- **Reading**: replies render as Markdown, including tables and LaTeX math. Book fonts, separate sizes for reply and interface text, and a review mode for reading straight through.
- **Context compression**: when a conversation nears its budget, earlier messages are condensed into an editable "story so far" written by the conversation's own model.
- **Auxiliary model** (optional): node and path summaries, automatic titles, and suggestions for what to say next.
- **Cost estimates** from [LiteLLM's public price table](https://github.com/BerriAI/litellm), refreshed weekly, with manual overrides.

Planned work and decisions are listed in [TODO.md](TODO.md). It is written in Chinese, like the app's interface.

## Requirements

- macOS 26 or later
- Xcode 26 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), only if you change `project.yml`

## Build and run

```bash
git clone <this repository>
cd inkstone
open Inkstone.xcodeproj
```

Run the `Inkstone` scheme. Swift Package Manager fetches the only dependency, [SwiftMath](https://github.com/mgriebling/SwiftMath).

Then open Settings (⌘,) ▸ Provider, add a provider and enter its API key.

### Signing

By default the app is signed ad hoc, which is enough to build and run it. To keep a stable signature, so that macOS stops asking for Keychain access after every rebuild, use your own Apple Developer team:

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Then set `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`. Git ignores that file.

### Project file

`Inkstone.xcodeproj` is generated from `project.yml`. After changing targets, settings or the file layout, regenerate it:

```bash
xcodegen generate
```

## Tests

```bash
xcodebuild test -scheme Inkstone
```

This runs the app tests: the chat engine against an in-memory store and a scripted fake model, with no network.

```bash
cd Packages/InkstoneKit && swift test
```

This runs the tests for the platform-independent core: providers, tree layout, Markdown, prices and prompts.

## Layout

| Path | Contents |
| --- | --- |
| `Inkstone/` | The macOS app: SwiftUI views, SwiftData models, the chat engine |
| `Packages/InkstoneKit/` | Core library with no UI: LLM providers and streaming, tree index and layout, Markdown and math parsing, prompts, prices |
| `InkstoneTests/` | App tests (chat engine, compression) |
| `Tools/make_seed.py` | Generates the test content for the Debug ▸ 载入测试数据 menu |
| `TestData/` | Sample manuscript used by the seed generator |

Data lives in the app sandbox. iCloud sync is not enabled yet.
