"""English translations for Inkstone/Localizable.xcstrings (source language: zh-Hans).

Run after `xcodebuild -exportLocalizations` has synced the catalog's keys with the code:

    python3 Tools/l10n_en.py            # writes the English values into the catalog
    python3 Tools/l10n_en.py --check    # only lists keys without a translation

A value is a string, or a dict of plural forms ("one" / "other") for a key with one count.
Keys that only exist in Debug builds (the 开发 menu) are listed in DEBUG_ONLY and added by hand,
because the export builds Release and doesn't see them.
"""
import json, os, sys

CATALOG = os.path.join(os.path.dirname(__file__), "..", "Inkstone", "Localizable.xcstrings")


def p(one, other):
    return {"one": one, "other": other}


EN = {
    "（出错：%@）": "(Error: %@)",
    "摘要失败：%@。点一下重试": "Summary failed: %@. Click to try again.",
    "模型没有返回任何正文。如果每次都这样，可能是这个服务不支持流式输出，或者接口地址不对。": "The model returned no text. If this keeps happening, the service may not support streaming, or the endpoint may be wrong.",
    "这个对话用的服务商已经删除了。在输入框下方的模型菜单里换一个。": "The provider this conversation used has been deleted. Pick another in the model menu below the input box.",
    "（当前分支）": "(current branch)",
    "%lld 个对话，%lld 份素材": "%lld conversations, %lld assets",
    "• project.json：完整数据，导入时读它": "• project.json: the complete data, read on import",
    "• 主稿、每条分支、用到的素材：各存一份 Markdown，方便直接阅读": "• The manuscript, every branch and the assets used: each also saved as Markdown, easy to read",
    "• 引用到的素材连同全部版本；对话用到的服务商（不含 API 密钥）；写作提示词设置": "• Referenced assets with all their versions; the providers the conversations use (without API keys); writing prompt settings",
    "API 密钥不会随项目导出，请到 设置 ▸ 服务商 里填上密钥，这些对话才能继续写。": "API keys are never exported. Enter the keys in Settings ▸ Providers to keep writing in these conversations.",
    "project.json 读不出来：%@": "Couldn't read project.json: %@",
    "分支 %lld": "Branch %lld",
    "只留文字，去掉所有格式；标星的块单独成行作标题。已移除的块不导出。": "Text only, all formatting removed; starred blocks stand on their own line as headings. Removed blocks are left out.",
    "回收站里的对话和已移除的主稿块不导出。": "Conversations in the trash and removed manuscript blocks are not exported.",
    "基础写作规范：关闭": "Base writing guidelines: off",
    "基础写作规范：自定义内容": "Base writing guidelines: custom text",
    "好": "OK",
    "完成": "Done",
    "导入": "Import",
    "导入后素材「%@」的内容和导出时不一致，已放弃导入。": "After import, the asset “%@” didn't match the export exactly, so the import was abandoned.",
    "导入项目…": "Import Project…",
    "导出": "Export",
    "导出…": "Export…",
    "导出「%@」": "Export “%@”",
    "导出主稿": "Export Manuscript",
    "导出主稿（Markdown 或纯文本），或导出整个项目": "Export the manuscript (Markdown or plain text), or the whole project",
    "导出到这里": "Export Here",
    "导出失败：%@": "Export failed: %@",
    "导出成一个文件夹，可以在另一台 Mac 上用 文件 ▸ 导入项目… 导回来：": "Exports a folder that File ▸ Import Project… can bring back in, on any Mac:",
    "导出项目": "Export Project",
    "已导入「%@」": "Imported “%@”",
    "已导出「%@」": "Exported “%@”",
    "按模型系列调整：关闭": "Per-model-family adjustments: off",
    "改了名的素材（本机已有同名或内容不同的素材）": "Renamed assets (this Mac has one with the same name or different content)",
    "新加了服务商：%@": "Providers added: %@",
    "新加入素材库的素材": "Assets added to the library",
    "本机已有、直接沿用的素材": "Assets already on this Mac, used as they are",
    "来源：%@": "Source: %@",
    "格式": "Format",
    "没能导入项目": "Couldn't Import the Project",
    "沿用了导入的写作提示词设置": "Writing prompt settings taken from the import",
    "纯文本": "Plain text",
    "补上了新版本的素材": "Assets that gained newer versions",
    "这不是 Inkstone 导出的项目。": "This isn't a project exported from Inkstone.",
    "这个文件夹里没有 project.json。请选择 Inkstone 导出的项目文件夹。": "This folder has no project.json. Choose a project folder exported from Inkstone.",
    "这个项目是用更新版本的 Inkstone 导出的（格式版本 %lld）。请先升级 Inkstone 再导入。": "This project was exported by a newer version of Inkstone (format version %lld). Update Inkstone, then import it.",
    "选一个文件夹，Inkstone 会在里面新建一个以项目命名的文件夹。": "Choose a folder. Inkstone creates a folder named after the project inside it.",
    "选择 Inkstone 导出的项目文件夹（或其中的 project.json）。项目会作为一份副本加进来，现有内容不受影响。": "Choose a project folder exported from Inkstone (or the project.json inside it). The project comes in as a copy; nothing existing changes.",
    "选择位置…": "Choose Location…",
    "附上主稿摘要（放在正文前面）": "Include the manuscript summary (before the text)",
    "附上每块的来源（对话、模型、时间）": "Include each block's source (conversation, model, time)",
    "对话的 Markdown 里附上思考过程": "Include thinking in the conversation Markdown",
    "project.json 里始终有完整的思考过程，导回来不会少；这一项只决定 Markdown 里看不看得到。": "project.json always has the full thinking, so nothing is lost on import; this only decides whether the Markdown shows it.",
    "项目名作一级标题，标星的块作二级标题；粗体、斜体、下划线保留。已移除的块不导出。": "The project name is the top heading and starred blocks are second-level headings; bold, italic and underline are kept. Removed blocks are left out.",
    "@%@ · 发送时压缩":
        "@%@ · compressed when sent",
    "@%@ · 沿用「%@」第 %lld 版":
        "@%@ · reuses “%@” version %lld",
    "前情：%@":
        "Story so far: %@",
    "在「%@」里":
        "Inside “%@”",
    "对话「%@」正在压缩，等它完成再发送。":
        "“%@” is being compressed. Send once it's done.",
    "对话「%@」还是空的，没有可以引用的内容。":
        "“%@” is empty, so there's nothing to reference.",
    "对话「%@」还没有配置服务商，没法压缩它。":
        "“%@” has no provider set up, so it can't be compressed.",
    "引用一份素材，或这个项目里的另一个对话（也可以直接输入 @）":
        "Reference an asset or another conversation in this project (or just type @)",
    "引用素材或对话":
        "Reference an Asset or Conversation",
    "引用这个对话压缩后的样子，发送时压缩":
        "Reference this conversation as compressed; it's compressed when you send",
    "引用这个对话压缩后的样子，发送时压缩（Tab）":
        "Reference this conversation as compressed; it's compressed when you send (Tab)",
    "打开对话":
        "Open Conversation",
    "正在压缩「%@」，压完就发送…":
        "Compressing “%@”; the message is sent when it's done…",
    "没有其他对话":
        "No other conversations",
    "这个项目里的对话":
        "Conversations in This Project",
    "这是一个对话压缩后的快照，只读。对话写了新内容后，在别的对话里再 @ 它，会存成新的一版。":
        "A read-only snapshot of a conversation, as compressed. Once the conversation has something new, @ it again from another conversation to save a new version.",
    "Inkstone 这次没能打开保存作品的数据库，所以没有加载任何内容。你的数据没有被删除，也没有被改动：数据库文件还在原处，每次升级数据结构前做的备份也在旁边的 Backups 文件夹里。":
        "Inkstone couldn't open the database that holds your writing this time, so nothing was loaded. Your data hasn't been deleted or changed: the database file is where it was, and the backups made before each schema upgrade are next to it in the Backups folder.",
    "到 GitHub 报告问题":
        "Report on GitHub",
    "在访达中显示":
        "Show in Finder",
    "复制到这里":
        "Copy Here",
    "复制失败：%@":
        "Couldn't copy: %@",
    "复制数据到…":
        "Copy Data To…",
    "已复制到「%@」":
        "Copied to “%@”",
    "建议先把数据复制一份到安全的地方。如果刚刚换过 Inkstone 的版本（特别是换回了旧版本），装回之前用的那一版，通常就能正常打开。":
        "Copy your data somewhere safe first. If you just switched Inkstone versions (especially back to an older one), reinstalling the version you used before will usually open it.",
    "打不开数据库":
        "Can't Open the Database",
    "拷贝错误信息":
        "Copy Error Details",
    "显示":
        "Show",
    "退出 Inkstone":
        "Quit Inkstone",
    "选一个文件夹，Inkstone 会在里面新建一个文件夹，放数据库和全部备份。":
        "Choose a folder. Inkstone will create a new folder in it with the database and all its backups.",
    "错误信息":
        "Error Details",
    "读不到钥匙串里已保存的密钥（错误 %@），原来的密钥没有动。重新填写并保存会替换它。":
        "Couldn't read the saved key from the Keychain (error %@). The saved key was left as it is; entering and saving a key here replaces it.",
    "读不到钥匙串里的 API 密钥（错误 %@），请求没有发出。如果系统弹出钥匙串授权，请点「始终允许」；也可以在 设置 ▸ 服务商 里重新填写密钥。":
        "Couldn't read the API key from the Keychain (error %@), so the request wasn't sent. If macOS asks for Keychain access, choose Always Allow; or enter the key again in Settings ▸ Providers.",
    # Units, counts, punctuation
    " / 百万 tokens": " / million tokens",
    " · %.0f tokens/秒": " · %.0f tokens/s",
    " · 估算": " · estimated",
    " 生成于 %@。": " Generated %@.",
    "%.1f 秒": "%.1f s",
    # Joining Text parts by interpolation (InlineMarkup.referenceChips).
    "%@": "%@",
    "%@ / %@": "%1$@ / %2$@",
    "%@ 字": "%@ characters",
    "%@%@": "%1$@%2$@",
    "%lld": "%lld",
    "%lld / %lld": "%1$lld / %2$lld",
    "%lld 个分支": p("%lld branch", "%lld branches"),
    "%lld 个对话": p("%lld conversation", "%lld conversations"),
    "%lld 个标题": p("%lld heading", "%lld headings"),
    "%lld 个模型 · 更新于 %@": "%1$lld models · updated %2$@",
    "%lld 块 · 来自对话 %lld · 自己写 %lld": "%1$lld blocks · %2$lld from conversations · %3$lld written by you",
    "%lld 块有多个版本": p("%lld block has several versions", "%lld blocks have several versions"),
    "%lld 字": p("%lld character", "%lld characters"),
    "%lld 条 · 当前路径 %lld 条": "%1$lld · %2$lld on the current path",
    "当前路径 %@ 字 · 全部 %@ 字": "%1$@ on the current path · %2$@ in all",
    "%lld 条分支": p("%lld branch", "%lld branches"),
    "%lld 条回复 · %@ tokens": "%1$lld replies · %2$@ tokens",
    "%lld 条回复的模型不在价格表里，没有计入。可以在设置 ▸ 价格里手动填写。":
        p("%lld reply used a model that isn't in the price table and isn't counted. You can enter its price in Settings ▸ Prices.",
          "%lld replies used models that aren't in the price table and aren't counted. You can enter their prices in Settings ▸ Prices."),
    "%lld 条消息": p("%lld message", "%lld messages"),
    "%lld%%": "%lld%%",
    "·": "·",
    "· %lld 字": p("· %lld character", "· %lld characters"),
    "：%@": ": %@",
    "（空）": "(empty)",
    "，更新于 %@": ", updated %@",
    "（首字 %.1f 秒）": " (first token %.1f s)",
    "（缓存命中 %@ · %lld%%）": " (cache hit %1$@ · %2$lld%%)",
    "（没有系统提示词）": "(no system prompt)",
    "（无响应内容）": "(empty response)",
    "（摘要失败：%@）": "(summary failed: %@)",
    "HTTP %lld：%@": "HTTP %1$lld: %2$@",
    "Inkstone": "Inkstone",

    # Providers & settings
    "服务商": "Providers",
    "添加服务商": "Add Provider",
    "添加服务商…": "Add Provider…",
    "添加一个服务商": "Add a Provider",
    "管理服务商…": "Manage Providers…",
    "删除所选服务商": "Delete the selected provider",
    "第一个服务商": "First provider",
    "服务商的默认模型": "Provider's default model",
    "从服务商获取模型列表": "Fetch Models from Provider",
    "切换这个对话使用的服务商和模型": "Switch this conversation's provider and model",
    "先添加一个服务商（Anthropic、OpenAI 兼容或 Gemini），再开始对话。":
        "Add a provider first (Anthropic, OpenAI-compatible or Gemini), then start a conversation.",
    "还没有配置服务商": "No provider configured yet",
    "还没有配置服务商。打开「设置」(⌘,) 添加一个。": "No provider configured yet. Open Settings (⌘,) to add one.",
    "请求被服务商的安全过滤拦截（%@）。": "The request was blocked by the provider's safety filter (%@).",
    "点左下角的 + 选择预设：Anthropic、OpenAI、DeepSeek、OpenRouter、Ollama、Gemini……":
        "Click + at the bottom left to pick a preset: Anthropic, OpenAI, DeepSeek, OpenRouter, Ollama, Gemini…",
    "API 密钥": "API Key",
    "API 密钥只保存在本机钥匙串中，不会写入数据库，也不会同步。":
        "API keys are stored only in this Mac's keychain — never in the database, never synced.",
    "接口地址": "Base URL",
    "无效的接口地址：%@": "Invalid base URL: %@",
    "本地模型可留空": "Optional for local models",
    "必填": "Required",
    "已保存": "Saved",
    "保存": "Save",
    "类型": "Type",
    "名称": "Name",
    "OpenAI 兼容": "OpenAI-compatible",
    "Ollama（本地）": "Ollama (local)",
    "LM Studio（本地）": "LM Studio (local)",
    "模型": "Model",
    "默认模型": "Default Model",
    "未选择": "None",
    "未设置": "Not set",
    "还没有模型": "No models yet",
    "手动添加模型 ID": "Add a model ID manually",
    "在设置中获取模型列表": "Fetch the model list in Settings",
    "测试连接": "Test Connection",
    "测试中…": "Testing…",
    "获取中…": "Fetching…",
    "获取到 %lld 个模型": p("Found %lld model", "Found %lld models"),
    "连接正常：%@": "Connected: %@",
    "通用": "General",
    "价格": "Prices",
    "语言": "Language",
    "界面语言": "Interface Language",
    "跟随系统": "System Default",
    "重新启动 Inkstone 后生效": "Takes effect after Inkstone restarts",
    "对话、主稿和提示词的内容不会改变。": "Conversations, manuscripts and prompts stay as they are.",
    "立即重新启动": "Restart Now",
    "新对话默认使用": "New Conversations Use",
    "写作提示词": "Writing Prompt",
    "基础写作规范": "Base Writing Guidelines",
    "让模型直接写正文：不寒暄、不总结、不加标题列表，中文全角标点":
        "Has the model write the prose itself: no pleasantries, no summaries, no headings or lists; full-width punctuation in Chinese",
    "按模型调整": "Adjust per Model",
    "针对 Claude、GPT、Gemini、DeepSeek 各自的习惯补充几句": "A few extra lines for the habits of Claude, GPT, Gemini and DeepSeek",
    "规范内容": "Guidelines",
    "编辑…": "Edit…",
    "恢复默认": "Restore Default",
    "对所有对话生效，位于系统提示词的最前面。项目文风和对话说明会接在它后面。":
        "Applies to every conversation and comes first in the system prompt. The project style and conversation instructions follow it.",
    "文字": "Text",
    "书卷字体": "Book Typeface",
    "回复使用衬线体：中文宋体，西文 %@，日韩文明朝体": "Replies use serif type: Song for Chinese, %@ for Latin script, Mincho for Japanese and Korean",
    "回复字号": "Reply Text Size",
    "回复正文": "Reply text",
    "界面字号": "Interface Text Size",
    "其余文字与按钮": "Everything else, including buttons",
    "辅助模型": "Utility Model",
    "每条回复后会额外发出几次很短的请求。建议选便宜、快的模型。":
        "Makes a few short extra requests after each reply. A cheap, fast model is best.",
    "回复后自动生成摘要": "Summarize Replies Automatically",
    "自动起对话标题": "Title Conversations Automatically",
    "输入框上方的建议": "Suggestions Above the Message Field",
    "未设置时以上都不会自动运行；摘要仍可在分支列表或结构图上手动生成。":
        "When not set, none of the above runs automatically; you can still create summaries from the branch list or the structure map.",

    # Prices
    "价格表": "Price Table",
    "状态": "Status",
    "正在更新…": "Updating…",
    "还没有下载": "Not downloaded yet",
    "立即更新": "Update Now",
    "更新失败：%@": "Update failed: %@",
    "LiteLLM 公开价格表，每周自动更新": "LiteLLM's public price table, updated weekly",
    "下载价格表失败": "Couldn't download the price table",
    "价格表是空的": "The price table is empty",
    "价格表格式不对": "The price table has an unexpected format",
    "单位：美元 / 百万 tokens。缓存价格留空表示和输入同价。":
        "In US dollars per million tokens. Leave the cache prices empty to charge them like input.",
    "费用都是估算：按回复记录的 token 数和这里的单价计算，可能和账单有出入（例如汇率、优惠、批量价）。":
        "All costs are estimates from the recorded token counts and these prices, and may differ from your bill (exchange rates, discounts, batch pricing).",
    "手动": "Manual",
    "未找到": "Not found",
    "填写…": "Enter…",
    "修改…": "Change…",
    "恢复为价格表": "Use Price Table",
    "输入": "Input",
    "输出": "Output",
    "缓存读取": "Cache Read",
    "缓存写入": "Cache Write",
    "输入 %@": "input %@",
    "输出 %@": "output %@",
    "缓存读 %@": "cache read %@",
    "缓存写 %@": "cache write %@",
    "单价": "Prices",
    "费用": "Cost",
    "约 %@": "about %@",
    "估算 · 手动设置的价格": "Estimate · manually set price",
    "估算 · LiteLLM 价格表（%@）": "Estimate · LiteLLM price table (%@)",
    "价格表还没下载，暂时无法估算费用": "The price table hasn't been downloaded yet, so costs can't be estimated",
    "价格表里没有这个模型，可以在设置 ▸ 价格里手动填写": "This model isn't in the price table; you can enter its price in Settings ▸ Prices",
    "较早的回复没有记录缓存写入，费用可能偏低": "Older replies didn't record cache writes, so the cost may be low",
    "输入超过 %lldK tokens 时按更高单价计费": "Input over %lldK tokens is billed at a higher rate",
    "无价格": "No price",

    # Sidebar, projects, trash
    "项目": "Projects",
    "项目库": "Library",
    "新项目": "New Project",
    "新项目（⇧⌘N）": "New Project (⇧⌘N)",
    "我的项目": "My Project",
    "对话": "Conversations",
    "新对话": "New Conversation",
    "新对话（⌘N）": "New Conversation (⌘N)",
    "新建一个对话。每次重写、编辑和回滚都会保留为分支，随时可以切回去。":
        "Start a new conversation. Every regeneration, edit and rollback is kept as a branch you can switch back to.",
    "开始写作": "Start Writing",
    "写下第一句话。之后的每次重写、编辑和回滚都会作为分支保留下来。":
        "Write the first line. Every regeneration, edit and rollback after that is kept as a branch.",
    "重命名": "Rename",
    "重命名…": "Rename…",
    "移动到": "Move To",
    "移到回收站": "Move to Trash",
    "回收站": "Trash",
    "回收站是空的": "The Trash is empty",
    "还原": "Restore",
    "彻底删除": "Delete Permanently",
    "彻底删除？": "Delete Permanently?",
    "全部彻底删除": "Delete All Permanently",
    "删除后无法恢复。": "This can't be undone.",
    "清空回收站": "Empty Trash",
    "清空回收站？": "Empty the Trash?",
    "删除于 %@": "deleted %@",
    "刚刚": "just now",
    "无项目": "No project",
    "素材库": "Asset Library",
    "打开主稿": "Open Manuscript",
    "添加使用指南": "Add User Guide",
    "添加使用指南？": "Add the User Guide?",
    "会在项目列表最上面加入使用指南和一个示例故事（和界面语言一致）。现有的项目和对话不受影响。":
        "Adds the User Guide and a sample story, in the interface language, at the top of the project list. Existing projects and conversations are not affected.",
    "添加": "Add",
    "继续": "Continue",
    "取消": "Cancel",
    "确定": "OK",

    # Conversation, composer, messages
    "作者": "Author",
    "未知模型": "Unknown model",
    "选择模型": "Choose Model",
    "默认": "Default",
    "思考强度": "Thinking Effort",
    "思考强度：越高越深入，也越慢、越贵": "Thinking effort: higher is deeper, but slower and more expensive",
    "思考：%@": "Thinking: %@",
    "低": "Low",
    "中": "Medium",
    "高": "High",
    "很高": "Very High",
    "最高": "Max",
    "思考": "Thinking",
    "思考中": "Thinking",
    "思考中…": "Thinking…",
    "思考过程": "Thinking",
    "等待回复…": "Waiting for reply…",
    "继续写…  （⌘↩ 发送）": "Keep writing…  (⌘↩ to send)",
    "发送（⌘↩）": "Send (⌘↩)",
    "停止生成": "Stop Generating",
    "停止生成（⌘.）": "Stop generating (⌘.)",
    "重新生成最后回复": "Regenerate Last Reply",
    "重新生成（新分支）；长按可换模型重写": "Regenerate (new branch); press and hold to rewrite with another model",
    "当前位置是一条还没有回复的消息。": "You're at a message that has no reply yet.",
    "生成回复": "Generate Reply",
    "你回到了一个历史节点，发送的内容会开出一条新分支。": "You're back at an earlier point; what you send will start a new branch.",
    "正在想下一步…": "Thinking of next steps…",
    "换一批": "Show different suggestions",
    "隐藏建议": "Hide Suggestions",
    "填入输入框（不会直接发送）": "Put in the message field (not sent yet)",
    "复制": "Copy",
    "编辑（保存为新分支）": "Edit (saves as a new branch)",
    "回到这里（之后的内容保留为分支）": "Go back here (later messages are kept as a branch)",
    "删除这条消息（之后的内容会接到上一条后面）": "Delete this message (later messages attach to the one before)",
    "删除这条消息…": "Delete This Message…",
    "永久删除这条消息？": "Delete this message permanently?",
    "之后的内容会接到上一条消息后面，分支不受影响。此操作无法撤销。":
        "Later messages will attach to the previous one; branches are not affected. This can't be undone.",
    "删除": "Delete",
    "已停止": "Stopped",
    "发送「接着写」": "Send “Keep Going”",
    "发一条新消息让模型从中断处继续；也可以自己写更具体的要求":
        "Sends a new message asking the model to continue where it stopped; you can also write a more specific request yourself",
    "从刚才中断的地方接着写下去，不要重复已经写过的内容。": "Continue from where you stopped, without repeating what you've already written.",
    "回复达到长度上限，被截断了。": "The reply hit the length limit and was cut off.",
    "模型拒绝了这次请求。可以改写提示后重试，或换一个模型。":
        "The model declined this request. Try rewording it, or switch to another model.",
    "还没有选择模型": "No model selected yet",
    "无法解析服务器返回的 JSON": "Couldn't parse the JSON returned by the server",
    "公式无法渲染，显示原文": "Couldn't render the formula; showing the source",
    "展开全文 · %lld 字": p("Show all · %lld character", "Show all · %lld characters"),
    "收起": "Collapse",
    "星标": "Star",
    "取消星标": "Unstar",
    "已定稿": "In Manuscript",
    "添加到主稿末尾": "Add to End of Manuscript",
    "审阅模式": "Review Mode",
    "审阅模式：中间只留下正文，连贯通读（⇧⌘R）": "Review mode: only the text stays in the middle, for reading straight through (⇧⌘R)",
    "退出审阅模式": "Exit Review Mode",
    "退出审阅模式（⇧⌘R / Esc）": "Exit review mode (⇧⌘R / Esc)",
    "对话已不存在": "The conversation no longer exists",
    "还没有消息": "No messages yet",

    # Editing
    "编辑 AI 回复": "Edit AI Reply",
    "编辑你的提示词": "Edit Your Prompt",
    "保存为新分支": "Save as New Branch",
    "保存并重新生成": "Save and Regenerate",
    "保存为新的分支并重新生成回复，原消息保留（⌘↩）": "Save as a new branch and regenerate the reply; the original message is kept (⌘↩)",
    "保存为新的分支，原回复保留（⌘↩）": "Save as a new branch; the original reply is kept (⌘↩)",
    "保存后从这里分叉，原消息和它之后的内容都保留": "Saving branches off here; the original message and everything after it are kept",
    "保存后作为新分支，原回复保留": "Saves as a new branch; the original reply is kept",
    "回复的是": "Replying to",
    "接在这条回复之后": "Follows this reply",
    "已修改": "Edited",
    "放弃修改": "Discard Changes",
    "放弃这次修改？": "Discard your changes?",
    "继续编辑": "Keep Editing",
    "粗体（⌘B）": "Bold (⌘B)",
    "斜体（⌘I）": "Italic (⌘I)",
    "下划线（⌘U）": "Underline (⌘U)",
    "⌘B 粗体　⌘I 斜体　⌘U 下划线　⌘↩ 保存　Esc 取消": "⌘B Bold   ⌘I Italic   ⌘U Underline   ⌘↩ Save   Esc Cancel",

    # Prompts
    "系统提示词": "System Prompt",
    "下一条回复将使用的系统提示词": "System prompt for the next reply",
    "本对话": "This Conversation",
    "只对这个对话的所有分支生效。": "Applies to every branch of this conversation only.",
    "项目文风 · %@": "Project Style · %@",
    "对这个项目里的所有对话生效，例如叙事视角、时态、基调。":
        "Applies to every conversation in this project, e.g. point of view, tense, tone.",
    "已开启": "On",
    "已关闭": "Off",
    "在设置中修改": "Change in Settings",
    "预览完整的系统提示词": "Preview the Full System Prompt",
    "提示词 %lld 字": p("Prompt · %lld character", "Prompt · %lld characters"),
    "提示词未记录": "Prompt not recorded",
    "无系统提示词": "No system prompt",
    "没有使用系统提示词。": "No system prompt was used.",
    "这条回复生成于记录提示词之前，没有保存当时的系统提示词。":
        "This reply was generated before prompts were recorded, so its system prompt wasn't saved.",
    "生成于": "Generated",
    "用时": "Time",
    "上下文": "Context",
    "前情提要 + 原文 %lld 条": p("Story so far + %lld message", "Story so far + %lld messages"),
    "完整对话 %lld 条": p("Full conversation, %lld message", "Full conversation, %lld messages"),
    "正文": "Text",
    "结束": "Finish",
    "来源": "Source",
    "手动编辑的版本": "Manually edited version",
    "手动编辑": "Manual edit",
    "出错": "Error",
    "正常结束": "Completed",
    "达到长度上限": "Hit the length limit",
    "模型拒绝": "Declined by the model",
    "手动停止": "Stopped manually",

    # Overview: structure, branches, info
    "概览": "Overview",
    "显示/隐藏概览": "Show/Hide Overview",
    "显示/隐藏概览：结构、分支和汇总（⌥⌘M）": "Show/hide the overview: structure, branches and info (⌥⌘M)",
    "显示/隐藏概览：目录、历史和汇总（⌥⌘M）": "Show/hide the overview: contents, history and info (⌥⌘M)",
    "结构": "Structure",
    "结构 · %@": "Structure · %@",
    "在新窗口中打开": "Open in New Window",
    "在新窗口中打开结构": "Open Structure in New Window",
    "放大": "Zoom In",
    "缩小（也可以用触控板双指捏合）": "Zoom out (or pinch on the trackpad)",
    "适应当前分支：缩放并定位到从开头到当前位置的整条分支":
        "Fit current branch: zoom to show the whole branch from the start to the current position",
    "跳到这里": "Jump Here",
    "压缩到这里": "Compress Up to Here",
    "取消压缩（重新发送原文）": "Remove Compression (Send the Original Text Again)",
    "重新折叠": "Collapse Again",
    "把展开的直线段重新折叠起来": "Fold the expanded straight runs back up",
    "到这里为止": "Up to here",
    "以上 %lld 条以前情提要发送给模型": p("The %lld message above is sent to the model as a story so far",
                                         "The %lld messages above are sent to the model as a story so far"),
    "分支": "Branches",
    "分支 · %lld": "Branches · %lld",
    "全部摘要": "Summarize All",
    "为还没有摘要的分支生成一句话摘要": "Write a one-line summary for every branch that doesn't have one",
    "还没有分支。重新生成、编辑消息或回到历史节点后继续写，都会产生分支。":
        "No branches yet. Regenerating, editing a message, or writing on from an earlier point all create branches.",
    "命名分支": "Name Branch",
    "命名分支…": "Name Branch…",
    "例如：房东更可疑": "e.g. The landlord is more suspicious",
    "第 %lld 层 · 版本 %lld · ": "Level %1$lld · version %2$lld · ",
    "作者改写": "Rewritten by author",
    "生成摘要": "Summarize",
    "重新生成摘要": "Summarize Again",
    "用辅助模型生成": "Use Utility Model",
    "用其他模型生成摘要": "Summarize with Another Model",
    "汇总": "Info",
    "进度概要": "Progress Summary",
    "统计": "Statistics",
    "消息": "Messages",
    "字数": "Characters",
    "创建": "Created",
    "修改": "Modified",
    "花费（估算）": "Cost (estimated)",
    "花费最多的对话": "Most Expensive Conversations",
    "回复 %@": "replies %@",
    "辅助 %@": "utility %@",
    "压缩 %@": "compression %@",
    "前情提要": "Story So Far",
    "原文": "Original text",
    "自动压缩": "Compress Automatically",
    "预算": "Budget",
    "超过上限的 %lld%% 时，把较早的内容整理成前情提要，保留最近约 %lld%% 的原文。上限取预算和模型窗口中较小的一个。":
        "Past %1$lld%% of the limit, earlier text is condensed into a story so far, keeping about the latest %2$lld%% verbatim. The limit is the smaller of the budget and the model's context window.",
    "不会自动压缩。可以手动压缩，或在结构图上右键某条消息「压缩到这里」。":
        "Nothing is compressed automatically. Compress by hand, or right-click a message on the structure map and choose “Compress Up to Here”.",
    "正在整理前情提要…": "Writing the story so far…",
    "立即压缩": "Compress Now",
    "把到目前为止的全部内容整理成前情提要（使用当前对话的模型）":
        "Condense everything so far into a story so far (using this conversation's model)",
    "查看提要": "View Summary",
    "压缩失败：%@": "Compression failed: %@",
    "模型没有返回前情提要": "The model didn't return a story so far",
    "之后的请求会用它代替这条消息及之前的原文。记错的地方可以直接改。":
        "Later requests send this instead of the original text up to and including this message. Fix anything it got wrong right here.",
    "取消压缩": "Remove Compression",
    "删除这份提要，之后重新发送原文": "Delete this summary and send the original text again",

    # Manuscript
    "主稿": "Manuscript",
    "主稿 · %lld 块 · %@ 字": "Manuscript · %1$lld blocks · %2$@ characters",
    "编辑主稿": "Edit Manuscript",
    "主稿只放已经想定的内容。在对话里把一段写到满意，再点回复下面的「添加到主稿末尾」；也可以点工具栏的「写一段」自己写。":
        "The manuscript holds only what you've settled on. Once a passage in a conversation is right, click “Add to End of Manuscript” under the reply; or click “Write” in the toolbar to write one yourself.",
    "写一段": "Write",
    "在开头写一段": "Write at the Beginning",
    "在下面写一段": "Write a passage below",
    "在主稿最前面写一段自己的内容，比如一个标题": "Write your own passage at the very top of the manuscript, such as a title",
    "在主稿末尾写一段自己的内容": "Write your own passage at the end of the manuscript",
    "写的内容不会加入主稿。": "What you wrote won't be added to the manuscript.",
    "加入主稿": "Add to Manuscript",
    "加入主稿（⌘↩）": "Add to manuscript (⌘↩)",
    "保存为新版本": "Save as New Version",
    "保存为这一块的新版本，原文保留，可以切换回去（⌘↩）":
        "Save as a new version of this block; the original is kept and you can switch back (⌘↩)",
    "保存后成为新版本，之前的版本保留": "Saves as a new version; earlier versions are kept",
    "保存后成为新版本，定稿时的原文和来源不变": "Saves as a new version; the original text and its source stay as they were",
    "加在主稿开头": "Goes at the start of the manuscript",
    "加在主稿末尾": "Goes at the end of the manuscript",
    "插在下面这一块之后": "Goes after the block below",
    "接在": "After",
    "之后": "Before",
    "上一个版本": "Previous Version",
    "下一个版本": "Next Version",
    "编辑（保存为新版本，原文保留）": "Edit (saves a new version; the original is kept)",
    "设为结构标识（作为分界标题，进入目录）": "Mark as section heading (divides the manuscript and appears in Contents)",
    "取消结构标识": "Unmark section heading",
    "从主稿中移除": "Remove from Manuscript",
    "从主稿中移除这一块？": "Remove this block from the manuscript?",
    "等于撤销对这条回复的引用。对话里的原回复不受影响，之后可以重新添加。会记入历史。":
        "This withdraws the reference to the reply. The reply in the conversation is not affected and can be added again later. The change is recorded in History.",
    "删除这一块": "Delete this block",
    "删除这一块？": "Delete this block?",
    "会记入历史。": "The change is recorded in History.",
    "移除": "Remove",
    "主稿里这一块不会受影响。": "This block in the manuscript is not affected.",
    "原消息不会受影响。": "The original message is not affected.",
    "作者撰写": "Written by the author",
    "打开来源对话，定位到这条回复": "Open the source conversation at this reply",
    "来源对话已不在（可能在回收站里）": "The source conversation is gone (it may be in the Trash)",
    "主稿摘要": "Manuscript Summary",
    "主稿有改动，摘要待更新": "The manuscript has changed; the summary will be updated",
    "主稿还是空的。有了内容之后，这里会自动生成摘要。": "The manuscript is empty. Once it has content, a summary appears here automatically.",
    "设置辅助模型后会自动生成摘要；也可以点右边的按钮，选一个模型生成。":
        "Set a utility model to summarize automatically, or use the button on the right to pick a model.",
    "摘要会在主稿改动后自动生成。": "The summary is updated automatically after the manuscript changes.",
    "目录": "Contents",
    "点主稿里某一块下面的星星，它就会成为一个分界标题，出现在这里。":
        "Click the star under a block in the manuscript to make it a section heading; it will appear here.",
    "历史 · %lld": "History · %lld",
    "存里程碑": "Save Milestone",
    "在历史里存一个里程碑，可以写备注（⌘S）": "Save a milestone in History, with an optional note (⌘S)",
    "在主稿历史里留一个标记，方便以后回看这一刻。": "Leaves a mark in the manuscript's history so you can look back at this moment.",
    "备注（可不填），例如：第一幕初稿完成": "Note (optional), e.g. First draft of Act One done",
    "里程碑": "Milestone",
    "里程碑：%@": "Milestone: %@",
    "定稿、撰写、编辑、移除和结构标识的改动都会记在这里。":
        "Adding, writing, editing, removing and section-heading changes are all recorded here.",
    "定稿": "Added",
    "撰写": "Written",
    "主稿历史·编辑": "Edited",
    "编辑": "Edit",
    "设为标题": "Marked as heading",
    "取消标题": "Unmarked heading",
    "块": "Blocks",
    "改动": "Edits",
    "摘要": "Summary",
    # Asset library
    "@%@ · 第 %lld 版 · 约 %@ tokens": "@%1$@ · version %2$lld · about %3$@ tokens",
    "%@ · %@ 字": "%1$@ · %2$@ characters",
    "%@ · 第 %lld 版": "%1$@ · version %2$lld",
    "%lld 版": p("%lld version", "%lld versions"),
    "保存后成为第 %lld 版。之前 @ 过的地方仍然用当时那一版，之后的 @ 用新版。": "Saving makes this version %lld. Earlier @ references keep the version they used; later ones use the new version.",
    "删除后无法恢复。对话里引用过这份素材的地方，再发送时模型就看不到它的内容了。": "This can't be undone. Where conversations referenced this asset, the model will no longer see its text.",
    "删除的项目、对话和素材会先放在这里，可以随时还原。": "Deleted projects, conversations and assets stay here first. You can restore them at any time.",
    "回到当前版本": "Back to Current Version",
    "（已删除的素材）": "(deleted asset)",
    "回收站里的所有项目、对话和素材都会被永久删除，无法恢复。对话里引用过这些素材的地方，再发送时模型就看不到素材的内容了。": "Every project, conversation and asset in the Trash will be deleted permanently. This can't be undone. Where conversations referenced these assets, the model will no longer see their text.",
    "在对话的输入框里写 @%@，发送后这里会列出引用它的消息。": "Write @%@ in a conversation's message field; once sent, the messages that reference it are listed here.",
    "将引用": "Will reference",
    "引入于「%@」": "Introduced at “%@”",
    "引入于「%@」· 已提到前情提要前面": "Introduced at “%@” · moved ahead of the story so far",
    "引用 · %lld": "References · %lld",
    "引用这份素材": "Reference this asset",
    "引用这份素材（Tab）": "Reference this asset (Tab)",
    "打开这条消息": "Open this message",
    "新建素材": "New Asset",
    "导入 .md、.txt 文件，每个文件成为一份素材": "Import .md and .txt files, one asset per file",
    "新素材": "New Asset",
    "显示/隐藏概览：版本和引用（⌥⌘M）": "Show/hide the Overview: versions and references (⌥⌘M)",
    "标题": "Title",
    "版本 · %lld": "Versions · %lld",
    "第 %@ 版": "Version %@",
    "第 %lld 版": "Version %lld",
    "第 %lld 版 · %@": "Version %1$lld · %2$@",
    "第 %lld 版 · 当前": "Version %lld · current",
    "素材": "Assets",
    "素材 · %lld": "Assets · %lld",
    "素材 · %lld 版 · %@ 字": "Asset · %1$lld versions · %2$@ characters",
    "素材库还是空的": "The asset library is empty",
    "素材库里已经有一份叫「%@」的素材。@ 靠标题找素材，换一个吧。": "The library already has an asset called “%@”. @ finds assets by title, so pick another one.",
    "编辑这份素材，保存后成为新的一版；已经引用的旧版不受影响": "Edit this asset. Saving makes a new version; references to older versions are not affected",
    "跳到引入它的消息": "Go to the message that introduced it",
    "还没有素材。点左下角的 ＋ 新建一份，或导入 .md、.txt 文件。在对话里输入 @ 就能引用。": "No assets yet. Use + at the bottom left to create one or import .md and .txt files. Type @ in a conversation to reference one.",
    "前情快照：由一个对话压缩而来，只读": "Story so far: a read-only snapshot compressed from a conversation",
    "新建或导入": "New or Import",
    "新项目、新建素材、导入": "New project, new asset, import",
    "导入…": "Import…",
    "导入素材…": "Import Assets…",
    "新建一份素材": "Create a new asset",
    "这一版是空的。点工具栏的「编辑」写点内容。": "This version is empty. Click Edit in the toolbar to write something.",
}

# Only compiled into Debug builds (the 开发 menu and its alerts).
DEBUG_ONLY = {
    "开发": "Develop",
    "载入测试数据（替换现有内容）…": "Load Test Data (Replaces Everything)…",
    "清空所有内容…": "Clear All Content…",
    "复制当前对话的摘要": "Copy Summaries of Current Conversation",
    "载入测试数据？": "Load test data?",
    "会先备份数据库，再删除所有项目、对话、主稿和素材，换成内置的使用指南和测试内容。服务商和 API 密钥不受影响。":
        "Backs up the database first, then deletes all projects, conversations, manuscripts and assets and replaces them with the built-in user guide and test content. Providers and API keys are not affected.",
    "清空所有内容？": "Clear all content?",
    "会删除所有项目、对话、主稿和素材。服务商和 API 密钥不受影响。此操作无法撤销。":
        "Deletes all projects, conversations, manuscripts and assets. Providers and API keys are not affected. This can't be undone.",
}


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def localization(value):
    if isinstance(value, dict):
        return {"variations": {"plural": {form: unit(text) for form, text in value.items()}}}
    return unit(value)


def main():
    catalog = json.load(open(CATALOG))
    strings = catalog["strings"]
    for key in DEBUG_ONLY:
        strings.setdefault(key, {"extractionState": "manual"})
    table = {**EN, **DEBUG_ONLY}
    missing = [k for k in strings if k not in table and strings[k].get("extractionState") != "stale"]
    unused = [k for k in table if k not in strings]
    if "--check" in sys.argv:
        print("missing:", *missing, sep="\n  ")
        print("unused:", *unused, sep="\n  ")
        return
    for key, entry in strings.items():
        if key in table:
            entry.setdefault("localizations", {})["en"] = localization(table[key])
    with open(CATALOG, "w") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
        f.write("\n")
    print(f"{len(strings)} keys, {len(missing)} without English")
    for k in missing:
        print("  missing:", k)
    for k in unused:
        print("  unused:", k)


if __name__ == "__main__":
    main()
