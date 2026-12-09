# Inkstone

English | [中文](README.zh-CN.md)

A macOS writing client for working on fiction with large language models. Conversations branch instead of being overwritten. Every regeneration, edit and rollback is kept as a branch you can return to.

Status: early (0.4.3), personal use. The data format may still change between versions. The app backs up its store automatically before each schema upgrade. If the store ever fails to open, the app does not crash: it explains what happened and lets you copy the store and its backups out.

## Features

- **Branching conversations**
  - Regenerate a reply, possibly with another model; edit any message; roll back to any point. Each one opens a branch.
  - A structure map and a branch list show the whole tree. Click a node to jump there.
- **Manuscript**: one per project; click the project name to open it. Conversations are scratch paper; the manuscript holds only what you have settled on. When a reply in any conversation or branch is right, add it to the end of the manuscript, write your own passages between replies, and star a block to make it a heading in the table of contents. Edits are kept as versions; the source reply is never changed. Every change is logged, ⌘S saves a milestone, and the utility model keeps a summary on top.
- **Tutorial**: the first launch adds a guide project and a sample story; Help ▸ Add User Guide adds them again later without touching your own work. They come in English and Chinese, matching the interface language. English support is not complete yet: the prompts Inkstone sends to models are still in Chinese, so summaries and other helper output may come back in Chinese.
- **Providers**
  - Anthropic, OpenAI-compatible endpoints (OpenAI, DeepSeek, OpenRouter, Ollama, LM Studio…) and Google Gemini.
  - API keys are stored in the macOS Keychain only.
- **Writing prompt layers**: base writing guidelines, model-family notes, project style and conversation instructions. Each reply records the prompt it was generated with.
- **Reading**: replies render as Markdown, including tables and LaTeX math. Book fonts, separate sizes for reply and interface text, and a review mode for reading straight through.
- **Context compression**: when a conversation nears its budget, earlier messages are condensed into an editable "story so far" written by the conversation's own model.
- **Asset library**: characters, places, world-building and notes, shared by every project. Create assets or import .md and .txt files; each edit is saved as a new version. Type @ and a name in a conversation to reference one: the model gets its text where it was referenced, pinned to the version current at that moment, kept verbatim through compression. @ another conversation of the same project to reference it as compressed: when the message is sent, that conversation is summarised (with the assets it referenced) into a read-only snapshot in the library, reused until the conversation has something new.
- **Export and import**: one project at a time. The manuscript exports as Markdown or plain text; a whole project exports as a folder (the complete data plus readable Markdown, never API keys) that imports on another Mac as a copy, reusing assets by identity so every reference reads byte for byte the same.
- **Utility model** (optional): node and path summaries, automatic titles, and suggestions for what to say next.
- **Interface in Simplified Chinese or English**: follows the system language by default; change it in Settings ▸ General ▸ Language.
- **Cost estimates** from [LiteLLM's public price table](https://github.com/BerriAI/litellm), refreshed weekly, with manual overrides.

Planned work and decisions are listed in [TODO.md](TODO.md), which is in Chinese. Design notes in [docs/](docs/) are in both Chinese and English.

## Download

Preview builds are on the [Releases](https://github.com/nostalgia077fc/inkstone/releases) page. They need macOS 26 or later.

1. Download `Inkstone-<version>.zip`, unzip it and drag Inkstone into your Applications folder.
2. The first time you open it, macOS blocks it and says it cannot verify the app. Click Done, not Move to Trash.
3. Open System Settings ▸ Privacy & Security and scroll down to Security. It mentions that Inkstone was just blocked; click Open Anyway next to it and enter your login password.
4. Open Inkstone again and click Open Anyway in the confirmation that appears. From then on it opens like any other app.

**Why it is blocked.** macOS only opens apps straight away when Apple has notarized them. Notarization needs a Developer ID certificate, which comes with a paid Apple Developer Program membership, and the author doesn't have one. So the released app is signed ad hoc: the contents are intact and unmodified, but macOS cannot tell who the developer is, so you have to approve it yourself the first time. You will need to repeat these steps for each new version you download.

If you are comfortable with Terminal, you can remove the download flag instead and skip steps 2 to 4:

```bash
xattr -dr com.apple.quarantine /Applications/Inkstone.app
```

**After an update.** An ad hoc signature differs from one version to the next, so the Keychain doesn't recognise the new version as the same app. The first time the new version uses an API key (sending a message, or opening the provider in Settings), macOS may ask whether Inkstone may read its API keys from the Keychain: enter your login password and click Always Allow. Your data is not affected.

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

Then open Settings (⌘,) ▸ Providers, add a provider and enter its API key.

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
| `Inkstone/Localizable.xcstrings` | Interface strings: Simplified Chinese is the source language, with English translations |
| `Tools/l10n_en.py` | Writes the English translations into the string catalog; `--check` lists missing and unused keys |
| `Tools/make_seed.py` | Generates the tutorial (Help ▸ Add User Guide) and the debug test data (Develop ▸ Load Test Data) |
| `docs/` | Design notes and test reports, in Chinese and English |

Data lives in the app sandbox. iCloud sync is not enabled yet.

## License

This project does not use an open-source license yet; the author reserves all rights. You are welcome to read the source and to download and use the released app, but you may not copy, modify or redistribute the code without permission.
