"""English edition of the tutorial: the user guide and the Fog Harbor sample.

Loaded by make_seed.py (which passes in its Conv, Manuscript and project helpers), so the two editions are
built the same way. Each guide conversation covers the same topic as its Chinese counterpart, under the same
number. The English edition says plainly where English support is still incomplete (the prompts).
"""

DS = "deepseek-flash"
OPUS = "claude-opus-5-5"
GEM = "gemini-2.5-pro"

ASSETS_EN = [
    {"key": "en-lin", "kind": "character", "name": "Lin Yanqiu", "body":
     "Former detective with the Fog Harbor police, thirty-four. Comes back three years after resigning, "
     "when his mother dies.\n\n"
     "- Looks: thin; half of his left ring finger is missing (an old case). Keeps his hands in his coat pockets.\n"
     "- Speech: short sentences, almost no adjectives. Steers any personal question back to the case.\n"
     "- Weakness: fog and ship horns frighten him physically, though he never admits it.\n"
     "- Secret: his mother gave him a letter before he left. He has never opened it."},
    {"key": "en-qi", "kind": "character", "name": "Old Qi", "body":
     "Landlord of 17 Lighthouse Street, in his fifties, a former fisherman.\n\n"
     "- Thick fishing-town accent; smacks his lips before he speaks.\n"
     "- Warm on the surface, but he knows every tenant's comings and goings.\n"
     "- His hands always smell of fish and lamp oil.\n"
     "- Involved in the mother's death, but not her killer."},
    {"key": "en-tang", "kind": "character", "name": "Tang Wan", "body":
     "Clerk at the Harbour Guild, twenty-seven, Lin Yanqiu's classmate from school.\n\n"
     "- Reads a bill of lading the way other people read faces: she can tell which route a ship took.\n"
     "- Cool and sharp-tongued, soft on anyone weaker than her."},
    {"key": "en-chen", "kind": "character", "name": "Chen Mo", "body":
     "Port Authority inspector, early thirties. Lives on the first floor of 17 Lighthouse Street, next to the mother's "
     "room, which everyone calls empty.\n\n"
     "- Cap pulled low; smells of camphor.\n"
     "- Steps over the seventh stair, the one that creaks.\n"
     "- Investigating the *Shun'an*. Whose side he is on is undecided."},
    {"key": "en-harbor", "kind": "place", "name": "Fog Harbor Old Town", "body":
     "A northern port city under sea fog four months a year. The old town curves around the bay; Lighthouse Street "
     "is the street nearest the docks, with a disused lighthouse at its end. In the fog season people tell the time "
     "by ship horns and church bells."},
    {"key": "en-no17", "kind": "place", "name": "17 Lighthouse Street", "body":
     "Three storeys of brick, with Old Qi's general store on the ground floor. The east room on the first floor was "
     "the mother's and has not been let since. The seventh stair creaks; the top-floor window faces the lighthouse."},
    {"key": "en-guild", "kind": "place", "name": "Harbour Guild", "body":
     "A two-storey building behind Pier Three that keeps most of the port's bills and berths. The clerks' office "
     "upstairs looks straight onto Pier Three. Night-sailing permits are registered here."},
    {"key": "en-order", "kind": "setting", "name": "Fog Season Closure Order", "body":
     "Every fog season the Port Authority closes the harbour at night: no ship may come in or go out. "
     "Offenders lose their cargo. The Harbour Guild, though, issues night-sailing permits; on the black market "
     "one costs as much as a small boat."},
    {"key": "en-style", "kind": "note", "name": "Style guide: cold and spare", "body":
     "- Few adjectives and metaphors; let actions and details carry the feeling.\n"
     "- No dialogue tags like \"he said angrily\".\n"
     "- One key sensory detail per scene.\n"
     "- Don't sum up or reach for meaning at the end of a paragraph."},
]

GUIDE_EN = [
    ("start", "1 · Start Here: Projects, Conversations and the Manuscript"),
    ("branches", "2 · Branches: Regenerate, Edit and Go Back"),
    ("overview", "3 · The Overview: Map, Branch List and Info"),
    ("input", "4 · The Input Box and the Buttons Under Messages"),
    ("prompts", "5 · System Prompts: Three Layers"),
    ("compression", "6 · Long Conversations: Context and Compression"),
    ("manuscript", "7 · The Manuscript: Only What You've Settled On"),
    ("assets", "8 · The Asset Library: Adding, Versions and @"),
    ("mention", "9 · @ a Conversation: Tell the Model What Happened Elsewhere"),
    ("export", "10 · Export and Import, One Project at a Time"),
    ("reading", "11 · Reading: Fonts, Sizes, Review Mode and Math"),
    ("settings", "12 · Settings: Utility Model, Providers, Language and Prices"),
    ("keys", "13 · Shortcuts, Your Data and Backups"),
]
TITLES = dict(GUIDE_EN)


def ref(key):
    return f"“{TITLES[key]}”"


LIMITS = (
    "## English support is not complete yet\n\n"
    "The interface, this guide and the sample story are in English, but some things are still Chinese only:\n\n"
    "- **The prompts Inkstone sends to models.** The base writing guidelines, the per-model adjustments, and the "
    "instructions for summaries, titles, suggestions, compression and the manuscript summary are all written in "
    "Chinese for now. Replies to your own messages follow the language you write in, so the story itself comes "
    "out in English. But the **utility model's work** (branch summaries, titles, suggestions, the manuscript summary) "
    "and **compression summaries** may come back in Chinese, and names may be translated "
    "(for example “Fog Harbor” turned into Chinese).\n"
    "- **The base writing guidelines ask for Chinese punctuation.** For English writing, turn them off in "
    "**Settings ▸ General ▸ Writing Prompt**, or replace them with your own English guidelines.\n"
    "- **Labels inside requests**, such as the heading the model sees above an asset, are Chinese.\n\n"
    "Fixing the prompts is on the list. Until then, if a summary comes back in the wrong language, you can rewrite "
    "it by hand: summaries and compression summaries are all editable.")


def build(Conv, Manuscript, project):
    """Returns (assets, [guide project, sample project])."""

    def conv(key, **kw):
        index = [k for k, _ in GUIDE_EN].index(key)
        return Conv(TITLES[key], age_hours=index + 1, **kw)

    # --- 1 ------------------------------------------------------------------
    def start():
        c = conv("start")
        u = c.u(None, "What is Inkstone, and where do I start?")
        a = c.guide(u,
            "Inkstone is a place to write fiction together with a large language model. What sets it apart from an "
            "ordinary chat app: **conversations branch instead of being overwritten**. Regenerate a reply, edit a "
            "message, or go back and continue from an earlier point, and everything that was there is still there.\n\n"
            "## Three layers\n\n"
            "- **Project**: one work. In the sidebar, each project lists its conversations.\n"
            "- **Conversation**: where you write back and forth with a model. Conversations sit side by side: open one "
            "per chapter, per character, per experiment.\n"
            "- **Manuscript**: one per project; click the project's name in the sidebar. It doesn't talk to a model. It "
            "holds only the passages you worked out in conversations and settled on, plus the joins you write yourself. "
            "Conversations are scratch paper; the manuscript is the work.\n\n"
            "## Before you start\n\n"
            "1. Open **Settings ▸ Providers** (⌘,), add a provider (Anthropic, OpenAI, DeepSeek, OpenRouter, Gemini, "
            "or Ollama / LM Studio running locally) and enter its API key. Keys are kept only in this Mac's Keychain. "
            "The first time a key is used, macOS may ask whether Inkstone can use the Keychain: choose Always Allow. "
            "If the key can't be read, the app says so instead of sending the request. More in " + ref("settings") + ".\n"
            "2. ⌘N starts a conversation, as does the button at the top of the sidebar; ⇧⌘N starts a project, as does the + at the sidebar's bottom left.\n"
            "3. Pick a model below the input box, write your first line and press ⌘↩. The rest of the input box is in "
            + ref("input") + ".\n\n"
            "## The sidebar\n\n"
            "- Click a project's name for its manuscript, a conversation's name to open it. The number next to a "
            "conversation is how many branches it has.\n"
            "- Right-click a project or conversation to Rename… or Move to Trash; a conversation can also Move To "
            "another project.\n"
            "- Below is the **asset library**: characters, places, world-building, shared by every project. See "
            + ref("assets") + ". A story-so-far snapshot has a small speech-bubble icon on its right.\n"
            "- The **+** at the bottom left is a menu: New Project, New Asset, Import Assets…, Import Project….\n"
            "- At the bottom right is the **Trash**. Deleted projects, conversations and assets wait there: Restore them, "
            "Delete Permanently, or Empty Trash.\n\n"
            "## How to read this guide\n\n"
            "Each conversation covers one topic, and its title says which. Read them in order, top to bottom. They are "
            "written in advance as examples, so click and change anything. Guide conversations open at their first "
            "message; your own open at the latest one.\n\n"
            "Next to it, **Sample: Fog Harbor** is a half-written mystery novel that shows a project in real use: an "
            "outline and trial openings first, then one conversation per chapter, branches to compare versions, "
            "separate conversations for characters and clues. Its manuscript holds only the settled passages; chapter "
            "five is still being tried out, so it isn't there.\n\n"
            "When you no longer need these two projects, right-click them and move them to the Trash. To add them again, "
            "see " + ref("keys") + ".\n\n" + LIMITS)
        u2 = c.u(a, "Which model wrote these sample replies?")
        c.guide(u2,
            "None. They were written by hand for this guide, so they show no model name and cost nothing.\n\n"
            "In your own conversations, every reply names the model under it:\n\n"
            "- Hover over the **model name** for the full model name, generation settings, token usage and estimated price.\n"
            "- Hover over the **small icon** after it for the system prompt the reply was written with.\n\n"
            "Spending is totalled in the Overview on the right; see " + ref("overview") + ".")
        c.head = c.nodes[-1]["id"]
        c.ids = {"intro": a}
        return c

    # --- 2 ------------------------------------------------------------------
    def branches():
        c = conv("branches")
        u = c.u(None, "Write an opening line for chapter one. One or two sentences that grab the reader at once.")
        r1 = c.guide(u, "The horn sounded three times, the third shorter than the other two. Everyone in Fog Harbor "
                        "knew what that meant: a ship had not made it in.", label="The horn")
        r2 = c.guide(u, "The seventh stair creaks. Only three people in Fog Harbor know that, and one of them is dead.",
                     label="Seventh stair", starred=True, summary="A detail only three people know plants a death")
        c.guide(u, "His mother's key had a red thread wound around it. On the train Lin Yanqiu unwound it, then wound it back.")
        q = c.u(r2, "Where did that line come from? It looks like there are other versions.")
        explain = c.guide(q,
            "Yes: there are three opening lines, three answers to the same request, which makes three **branches**. "
            "Go back to the previous reply and use ‹ 2 / 3 › under it to switch between them.\n\n"
            "## Three ways to branch\n\n"
            "- **Regenerate** (⌘R, or the circular arrow under a reply): ask the same thing again; the new answer sits "
            "beside the old one. Press and hold the button to rewrite with another model.\n"
            "- **Edit**: change a message you sent, and it starts a new branch; the original stays. This "
            "conversation's first message was edited once: go back to it and switch with ‹ ›.\n"
            "- **Go back here**: on an earlier message, choose Go back here and continue from there; what came after "
            "is kept as a branch. The input box then tells you that what you send starts a new branch.\n\n"
            "## Finding branches again\n\n"
            "- Right-click a branch in the Overview's branch list and choose Name Branch…, or star a message with the button under it, so it's easy to find later.\n"
            "- The whole tree and the list of every branch are in the Overview on the right; see " + ref("overview") + ".\n\n"
            "Every branch is kept, so there is nothing to break. To delete one for good, see Delete in " + ref("input") + ".")
        u2 = c.u(None, "Write an opening line for chapter one. Something quiet, no suspense.")
        c.guide(u2, "It rained all night, and by morning a fine green had grown in the cracks between the stones of "
                    "Lighthouse Street.", label="A quiet opening")
        c.head = explain
        c.ids = {"siren": r1, "explain": explain}
        return c

    # --- 3 ------------------------------------------------------------------
    def overview():
        c = conv("overview")
        u = c.u(None, "What is the panel on the right? How do the map and the branch list work?")
        a = c.guide(u,
            "That's the **Overview**; ⌥⌘M shows or hides it. On a conversation it has three tabs: Structure, Branches "
            "and Info. It's clearer in " + ref("branches") + ", which has several branches.\n\n"
            "## Structure\n\n"
            "The whole tree is drawn here. Each dot is a message; the blue line is the branch you're on.\n\n"
            "- **Preview**: hover over a dot to see the message.\n"
            "- **Jump**: click a dot to go to that message. Or click the map once, then use ↑ ↓ to move to the previous "
            "or next message, ← → to move to a neighbouring branch, and ↩ to go there.\n"
            "- **Zoom**: drag to pan, pinch on the trackpad to zoom, or use the buttons above. The viewfinder button "
            "fits the whole branch from the start to where you are.\n"
            "- **Folding**: a long run of messages with no fork folds into a dashed line; the number says how many are "
            "folded. Click to expand; Collapse Again folds it back.\n"
            "- **Right-click**: Jump Here, Go back here, Star, Summarize, Compress Up to Here, Delete This Message…\n"
            "- **Big window**: ⌥⇧⌘M opens the structure in its own window, handy when there are many branches.\n\n"
            "## Branches\n\n"
            "Where every branch starts; click one to go there. Each row shows the branch's name (or, without one, its summary or first words), and a star if it's starred.\n\n- Right-click to Name Branch…, star it, summarize it or Compress Up to Here.\n"
            "- With a utility model set, each branch gets a one-line summary automatically. For one that has none, "
            "right-click and Summarize, or click Summarize All; Summarize with Another Model picks a different model. "
            "If a summary fails, the row ends in an orange warning icon: hover over it for the reason, click it to try "
            "again. The utility model is in " + ref("settings") + ".\n"
            "- Messages you rewrote are marked Rewritten by author.\n\n"
            "## Info\n\n"
            "This conversation's cost, usage per model, context usage, compression settings, the assets it carries and "
            "some statistics. Context and compression are in " + ref("compression") + ", assets in " + ref("assets") + ".\n\n"
            "The whole project's totals are not here but on the manuscript page, whose Overview has a different set of "
            "tabs: Contents, History and Info. See " + ref("manuscript") + ".")
        c.head = a
        c.ids = {"tree": a}
        return c

    # --- 4 ------------------------------------------------------------------
    def input_box():
        c = conv("input")
        u = c.u(None, "What do the input box and the buttons under each message do?")
        a = c.guide(u,
            "## The input box\n\n"
            "- **⌘↩ sends.** While a reply is being written, ⌘. or the stop button interrupts it.\n"
            "- Each conversation keeps what you haven't sent yet: edit a message, switch to review mode or open another "
            "conversation, and it's still there when you come back (until you quit the app).\n"
            "- **Model name** (below the input box): the provider and model for this conversation; each conversation "
            "remembers its own. Manage Providers… in that menu opens Settings.\n"
            "- **System Prompt**: requirements for this conversation and this project; see " + ref("prompts") + ".\n"
            "- **Thinking**: for models that support it, choose how hard the model thinks, from Low to the highest "
            "level. Higher is deeper, slower and more expensive. A reply that thought shows Thinking above it; open it "
            "to see the reasoning.\n"
            "- **@**: reference an asset from the library, or another conversation in the same project. Type @ and a "
            "name, or pick one with the @ button below the box. See " + ref("assets") + " and " + ref("mention") + ".\n"
            "- **Suggestions**: with a utility model set, a few ideas for what to write next appear above the box. "
            "Clicking one only fills the box; nothing is sent. ↻ gives new ones, × hides them.\n"
            "- When you are at a message with no reply yet, Generate Reply appears above the box.\n\n"
            "## The buttons under a message\n\n"
            "From left to right:\n\n"
            "- **‹ 1 / 3 ›**: the versions at this point; click the arrows to switch. See " + ref("branches") + ".\n"
            "- **Copy**: the whole message.\n"
            "- **Regenerate** (⌘R): starts a new branch; press and hold to rewrite with another model.\n"
            "- **Add to End of Manuscript**: only for replies you've settled on; see " + ref("manuscript") + ".\n"
            "- **Edit**: opens the editor; saving makes a new branch and leaves the original alone. The editor has "
            "⌘B bold, ⌘I italic, ⌘U underline, ⌘↩ to save and Esc to cancel, with a word count at the bottom.\n"
            "- **Go back here**: continue from this message; what came after is kept as a branch.\n"
            "- **Star**: marks an important place. Starred messages are yellow dots on the map and carry a star in the branch list.\n"
            "- **Delete**: removes this message for good; what followed attaches to the message before it, and other "
            "branches are untouched. It can't be undone, so Inkstone asks first.\n\n"
            "When a reply fails, it says why in red: a network or provider error, the provider's content filter, the "
            "length limit, or no text at all from the model. Regenerate to try again, or switch models. A reply cut "
            "off by the length limit has Send “Keep Going” next to it, which lets the model continue from where it "
            "broke off; or write a more specific request yourself. A reply you stopped yourself is marked Stopped.")
        c.head = a
        c.ids = {"writing": a}
        return c

    # --- 5 ------------------------------------------------------------------
    def prompts():
        c = conv("prompts", system="(An example of the This Conversation layer.) Keep answers short; use lists.")
        u = c.u(None, "How do I keep the model writing in my style without repeating myself every time?")
        a = c.guide(u,
            "Put your requirements in the **system prompt**. It is built from three layers, top to bottom:\n\n"
            "| Layer | Where to change it | Applies to |\n"
            "|---|---|---|\n"
            "| Base writing guidelines | Settings ▸ General ▸ Writing Prompt | every conversation |\n"
            "| Project style | the System Prompt button below the input box | every conversation in the project |\n"
            "| This conversation | the same button | this conversation only |\n\n"
            "- Project style suits rules the whole work keeps: point of view, tense, tone.\n"
            "- This conversation suits what one chapter or scene needs.\n"
            "- This conversation has examples in both layers. Click System Prompt to see them, and open Preview the "
            "Full System Prompt to see exactly what the model receives.\n\n"
            "Every reply records the system prompt it was written with. Hover over the small icon after the model name "
            "under a reply to see it, so after changing your prompts you can still tell what an old reply was asked for.")
        q = c.u(a, "What are the base writing guidelines in Settings?")
        base = c.guide(q,
            "The bottom layer, in **Settings ▸ General ▸ Writing Prompt**:\n\n"
            "- **Base Writing Guidelines**: tell the model to write the text itself, with no pleasantries, no summing "
            "up, no headings or lists. Turn them off if you don't want them.\n"
            "- **Adjust per Model**: a few extra lines for the habits of Claude, GPT, Gemini and DeepSeek.\n"
            "- **Guidelines ▸ Edit…**: open the full text and change it; Restore Default if it goes wrong.\n\n"
            "**These guidelines are written in Chinese for now, and ask for Chinese punctuation.** For English writing, "
            "turn them off or replace them with your own English text. See “English support is not complete yet” in "
            + ref("start") + ".")
        c.head = base
        c.ids = {"layers": a}
        return c

    # --- 6 ------------------------------------------------------------------
    serial = [
        ("Let's write it one paragraph at a time. First: Lin Yanqiu gets off the train at Fog Harbor.",
         "When the last train pulled in, only one lamp on the platform was lit. Lin Yanqiu stepped down with his case, "
         "and the fog came rolling from the end of the tracks until it was over his knees."),
        ("Second: he can't find a ride outside the station.",
         "Two rickshaws waited outside the station, their pullers huddled under the canopy. He said Lighthouse Street. "
         "The two men looked at each other, and both said no."),
        ("Third: he decides to walk.",
         "He turned up his collar and walked towards the sea. The further he went, the clearer the horn: three blasts "
         "at a time, the third always a little shorter."),
        ("Fourth: on the way he meets a child carrying a lamp.",
         "At the mouth of an alley a child stood in the fog with an oil lamp, perfectly still. Only when Lin Yanqiu was "
         "close did the child speak. “Lighthouse Street is to the left, sir. Old Qi told me to wait for you.”"),
        ("Fifth: he follows the child to the end of Lighthouse Street.",
         "The child walked fast, the light bobbing in the fog. At the end of Lighthouse Street he looked back. The child "
         "and the lamp were gone; there was only the old lighthouse, standing black against the sea."),
    ]

    def compression():
        c = conv("compression")
        parent = None
        checkpoint = None
        for i, (ask, reply) in enumerate(serial):
            u = c.u(parent, ask)
            kw = {}
            if i == 2:
                kw["contextSummary"] = ("Lin Yanqiu came back to Fog Harbor on the last train. The rickshaw pullers "
                                        "outside the station refused to go to Lighthouse Street, so he walked towards "
                                        "the sea, following the horn: three blasts at a time, the third always shorter.")
            parent = c.guide(u, reply, **kw)
            if i == 2:
                checkpoint = parent
        q = c.u(parent, "At the third paragraph it says the messages above are sent as a story so far. What does that mean?")
        a = c.guide(q,
            "That is a **compression point**. The longer a conversation, the more each request has to send, which is "
            "slow and expensive. Compression replaces the earlier part with a “story so far”:\n\n"
            "- Right-click a message on the map (or a branch in the branch list) and choose Compress Up to Here. The model "
            "writes a summary from the start up to that message; later requests send the summary plus the original "
            "text after it.\n"
            "- Nothing is deleted. The original stays in the conversation, slightly faded, with a marker below it.\n"
            "- View Summary shows the summary. Fix anything the model got wrong by editing it; Remove Compression goes "
            "back to sending the original text.\n"
            "- The Info tab of the Overview shows how much context is used, and has the settings:\n"
            "  - **Compress Automatically**: compresses when the context nears the budget, keeping some recent text.\n"
            "  - **Budget**: from 32K to 1M; choose to suit your model.\n"
            "  - **Compress Now**: summarises everything so far, using this conversation's model.\n\n"
            "The summary at the third paragraph here was written by hand as an example. Note that compression "
            "instructions are still Chinese, so a summary may come back in Chinese; you can edit it.\n\n"
            "To let another conversation know what this one says, don't copy and paste: @ it. See " + ref("mention") + ".")
        c.head = a
        c.ids = {"explain": a}
        return c

    # --- 7 ------------------------------------------------------------------
    def manuscript():
        c = conv("manuscript")
        u = c.u(None, "My finished passages are scattered across conversations and branches. How do I gather them into a draft?")
        a = c.guide(u,
            "Use the **manuscript**. One per project; click the project's name in the sidebar.\n\n"
            "First, what it's for: **the manuscript is not a holding pen**. The conversations are your drafts: "
            "regenerate, edit, branch, nothing is ever lost there. The manuscript holds only what you've settled on: "
            "you've read the passage a few times, it fits what comes before and after, and you want it to be part of "
            "the work.\n\n"
            "## How to use it\n\n"
            "- **Settle a reply**: under each reply is Add to End of Manuscript (a text icon with a plus). The whole "
            "reply goes to the end of the manuscript, the button becomes In Manuscript, and the block remembers which "
            "conversation and model it came from. Whatever happens in the conversation later, the block doesn't change.\n"
            "- **Write your own**: Write in the manuscript's toolbar adds at the end; the button under each block "
            "inserts after it; Write at the Beginning is at the top. Joins, transitions, headings: write them yourself.\n"
            "- **Revise**: editing a block saves a new version and keeps the original; switch with ‹ ›. The editor has "
            "⌘B bold, ⌘I italic, ⌘U underline, ⌘↩ to save and Esc to cancel.\n"
            "- **Source**: a settled block says which conversation it came from; click to jump back to that reply.\n"
            "- **Structure**: click the star under a block to make it a heading. It appears in Contents in the "
            "Overview; click to jump there. Write a block called “Act Two” and star it, and you have an act.\n"
            "- **Remove**: takes the block out of the manuscript. The reply is still in its conversation; you can add "
            "it again later.\n"
            "- **Milestones**: ⌘S saves a milestone with an optional note. Every settle, edit and removal is in History "
            "in the Overview.\n"
            "- **Summary**: with a utility model set, the summary at the top updates a few seconds after you stop. The "
            "button at its top right rewrites it now, or with another model.\n"
            "- **Export**: Export at the top right of the manuscript page saves it as Markdown or plain text, or exports "
            "the whole project. See " + ref("export") + ".\n\n"
            "## The manuscript's Overview\n\n"
            "On the manuscript page the Overview has three tabs:\n\n"
            "- **Contents**: the starred blocks; click to jump.\n"
            "- **History**: every settle, write, edit, removal and milestone.\n"
            "- **Info**: the whole project: what all its conversations cost, the most expensive conversations, project "
            "statistics, the assets referenced, and the manuscript's own blocks, words and changes. A conversation's "
            "Info tab covers only that conversation.\n\n"
            "This project's manuscript was built block by block this way. Click “User Guide” in the sidebar to see it.")
        u2 = c.u(a, "Can't I just add everything that's decent and pick later in the manuscript?")
        a2 = c.guide(u2,
            "You can, but it works against you.\n\n"
            "- **Replies only go to the end**: replies from conversations are always appended and can't be dragged "
            "around. The more you add casually, the more you'll delete and patch later.\n"
            "- **Every step is recorded**: settling, editing and removing all go into History, and the summary is "
            "rewritten. The cleaner the manuscript, the better History and the summary show where the work really is.\n"
            "- **Unsettled text is better off in conversations**: branches sit side by side there, the map shows them "
            "at a glance, and nothing is ever lost.\n\n"
            "A simple test: **if you reread it tomorrow, you probably wouldn't change where it goes**. Then add it. "
            "Small fixes to the wording can wait for the manuscript, where they are saved as versions.")
        c.head = a2
        c.ids = {"manuscript": a, "weight": a2}
        return c

    # --- 8 ------------------------------------------------------------------
    def assets():
        c = conv("assets")
        u = c.u(None, "Where do character sheets and setting notes go? How does the model learn about them?")
        a = c.guide(u,
            "In the **asset library**, at the bottom of the sidebar. An asset is one document of any length about "
            "anything: a character, a place, world-building, a style note. There are no fixed kinds; just give it a "
            "clear title. The library is shared by every project, so a series can share one world.\n\n"
            "## Adding\n\n"
            "- Choose **+ ▸ New Asset** at the sidebar's bottom left (or **File ▸ New Asset**) and write a title and text. "
            "It joins the library when you save; leave the page without saving and the new asset isn't kept.\n"
            "- Or **+ ▸ Import Assets…** (**File ▸ Import Assets…**) and choose .md or .txt files; the file name becomes the title.\n"
            "- Titles must be unique in the library, because @ finds assets by title.\n\n"
            "## Versions\n\n"
            "Click an asset in the sidebar to open it. It's read-only until you click **Edit** in the toolbar; "
            "**Save** (⌘↩) stores a new version. Old versions are kept: click one under Versions in the Overview.\n\n"
            "## Referencing an asset\n\n"
            "In the input box, type **@** and the asset's name, like @Lin Yanqiu. Matching assets appear above the box; "
            "click one or press Tab. The @ button below the box works too. Above the box, Will reference lists which "
            "assets and versions the message will carry.\n\n"
            "A recognised reference shows as **accent-coloured text on a light tint**, both in the input box and in sent "
            "messages. An @ without the tint didn't match any name and is sent as plain text. A reference is still "
            "ordinary text you can edit; once it no longer matches a name, the tint goes away.\n\n"
            "Each @ is pinned to **the version current when you send**. Edit the asset later and messages already sent "
            "keep the old version; only new @s use the new one. That way earlier text always matches the setting it "
            "was written against.\n\n"
            "## What the model sees\n\n"
            "- The asset's text follows the message that referenced it, under a label with its name and version (that "
            "label is in Chinese for now). The model meets it where you brought it in.\n"
            "- A version is expanded once per branch; a later @ just points back to it, so it doesn't fill the context twice.\n"
            "- Compression never summarises assets: they are kept word for word ahead of the story so far.\n"
            "- Assets follow the branch that referenced them; a branch that never @-ed one doesn't carry it.\n\n"
            "A good habit: @ the world and the setting at the start, and characters and details when they come up. The "
            "model gets less to read, and reads it better.\n\n"
            "## Continuing earlier text: make it an asset\n\n"
            "Inkstone has no separate “continue” mode. To pick up from text you already have, reference it:\n\n"
            "- **Continuing a finished passage**, such as an earlier chapter, a draft written elsewhere, or a chapter "
            "exported from the manuscript: create an asset (or import a .md or .txt file), put the text in it and give "
            "it a title such as “Chapter 3 Text”. Then, in a new conversation, write “Continue from @Chapter 3 Text; "
            "the next scene is…”. The model gets the text itself, not a summary of it.\n"
            "- **Continuing another conversation in the same project**: @ that conversation and it's compressed into a "
            "story so far when you send; see " + ref("mention") + ".\n"
            "- If the earlier text changes, save a new version of the asset. New @s use it; messages already sent keep "
            "the version they were sent with.\n\n"
            "A long passage takes up a fair amount of context. When the model only needs the plot, @ the conversation "
            "(a summary) is cheaper; when it should follow the voice and the details closely, use the text as an asset.")
        q = c.u(a, "@{en-lin} goes back to @{en-harbor} for the first night. Where does he go first?")
        b = c.guide(q,
            "The message above references two assets, @Lin Yanqiu and @Fog Harbor Old Town. They belong to “Sample: "
            "Fog Harbor” and are in the library in the sidebar. When the message is sent, both texts follow the question.\n\n"
            "Press ⌥⌘M for the Overview: the **assets** section of the Info tab lists which assets this branch carries, "
            "which versions and roughly how many tokens; click one to jump to the message that brought it in. The "
            "manuscript page's Info tab also lists every asset the project has referenced.\n\n"
            "Open an asset and its **References** section in the Overview lists every message that referenced it; "
            "click one to open that conversation.\n\n"
            "Right-click an asset you don't need and Move to Trash. Messages that referenced it are unaffected; only "
            "after it is deleted permanently from the Trash do those references lose their text. If another asset took its "
            "title while it was in the Trash, restoring it renames it (such as “Chen Mo 2”), and the new name is saved as "
            "a new version.\n\n"
            "@ can also reference another conversation in the same project; see " + ref("mention") + ".")
        c.head = b
        c.ids = {"assets": a}
        return c

    # --- 9 ------------------------------------------------------------------
    def mention():
        c = conv("mention")
        u = c.u(None, "Chapter two picks up from chapter one. How do I tell the model what happened in chapter one?")
        a = c.guide(u,
            "Type **@ and the title of chapter one's conversation**. Other conversations in the same project appear in "
            "the @ completions and in the @ button's menu, with a speech-bubble icon.\n\n"
            "## What happens when you send\n\n"
            "- Inkstone first compresses that conversation's current branch into a story so far, using that "
            "conversation's own model, then sends your message. Progress shows above the input box; if compression "
            "fails, nothing is sent and your text stays in the box.\n"
            "- The result is saved in the asset library as “Story so far: <title>”, with a small speech-bubble icon on its right in the sidebar. It starts "
            "with the assets that conversation referenced, followed by the summary. The referenced conversation itself "
            "is not compressed or changed in any way.\n"
            "- The model sees the whole snapshot, with its assets expanded; a version is still expanded once per branch. "
            "How compression works is in " + ref("compression") + ".\n\n"
            "## Reuse and updates\n\n"
            "- If that conversation has nothing new, the next @ reuses the snapshot: no compression, no cost. Will "
            "reference above the box says whether it reuses or compresses on send.\n"
            "- If it has new messages, the next @ compresses again and saves a new version of the snapshot. Messages "
            "already sent keep the old version.\n"
            "- You can also @ the “Story so far: …” asset directly; that uses its current version without compressing.\n"
            "- Snapshots are read-only. Open one and click **Open Conversation** to go to the conversation it came from.\n"
            "- Snapshots can nest: when chapter three @s chapter two, the chapter one snapshot that chapter two "
            "referenced comes along.\n\n"
            "Because compression instructions are still Chinese, a snapshot of an English conversation may be partly "
            "in Chinese, and names may be translated. Snapshots can't be edited; if that happens, compress the "
            "conversation yourself and correct the summary, or describe the earlier chapter in your own words.\n\n"
            "Here is a real example.")
        q = c.u(a, "Continue from the opening line settled in @{snap-branches}: three or four more sentences, still chapter one.")
        r = c.guide(q,
            "The seventh stair creaks. Only three people in Fog Harbor know that, and one of them is dead.\n\n"
            "Lin Yanqiu was one of the other two. On his first night back he stood at the foot of the stairs at "
            "number seventeen, Lighthouse Street, without turning on the light, and counted his way up. Sixth. "
            "Seventh. The seventh stair made no sound.\n\n"
            "He stood in the dark a long time. Someone had fixed it, or someone knew where to step.")
        q2 = c.u(r, "What happened when that message was sent?")
        b = c.guide(q2,
            "That message @-ed another conversation in this project: " + ref("branches") + ". On send, Inkstone did "
            "three things:\n\n"
            "1. It compressed that conversation's current branch into a story so far and saved it in the asset "
            "library as “Story so far: " + TITLES["branches"] + "”. You'll find it in the sidebar's library, with a "
            "small speech-bubble icon on its right. Open it: it says the author asked for an opening line, and of "
            "three candidates settled on the seventh-stair one.\n"
            "2. It sent the whole snapshot after the message, so the model knew which line was “the one settled on” "
            "and carried on from the seventh stair.\n"
            "3. The conversation itself wasn't touched.\n\n"
            "Type @2 in the input box again and pick that conversation: Will reference above the box says it "
            "**reuses** the snapshot, because the conversation has nothing new. No compression, no cost.\n\n"
            "“Sample: Fog Harbor” does the same: “Clue Table” @s the first four chapters, and “Chapter 5: The "
            "Lighthouse (Still Trying)” @s chapter four and the clue table, so chapter four's snapshot is shared by both.")
        c.head = b
        c.ids = {"mention": a}
        return c

    # --- 10 -----------------------------------------------------------------
    def export():
        c = conv("export")
        u = c.u(None, "How do I get my writing out? What if I move to another Mac?")
        a = c.guide(u,
            "Export and import work on **one project** at a time. Click **Export** at the top right of the manuscript "
            "page (or **File ▸ Export…**, which exports the selected project), then choose:\n\n"
            "## Export Manuscript\n\n"
            "Saves one Markdown or plain-text file. Each block uses the version on show; removed blocks are left out.\n\n"
            "- Markdown: the project name is the top heading, starred blocks are second-level headings, and bold, "
            "italic and underline are kept.\n"
            "- Plain text: all formatting removed, only the words.\n"
            "- Optionally include the manuscript summary and each block's source; with neither, it's a clean draft.\n\n"
            "## Export Project\n\n"
            "Choose a location and Inkstone creates a folder named after the project:\n\n"
            "- **project.json**: the complete data: every conversation and branch, the manuscript and its history, "
            "and every version of the assets referenced. Import reads only this.\n"
            "- The manuscript, every branch and every asset are also saved as Markdown, readable without Inkstone. "
            "Check “Include thinking in the conversation Markdown” to put the model's thinking before each reply, "
            "as a quote; it's off by default. project.json always has the full thinking.\n"
            "- Providers the conversations use are saved by name, type, endpoint and model list. **API keys are never exported.**\n"
            "- Writing prompt settings come along. Conversations in the Trash and removed blocks are not exported.\n\n"
            "## Import Project\n\n"
            "**File ▸ Import Project…** (or **+ ▸ Import Project…** at the sidebar's bottom left) and choose an exported project folder. The project comes in as a copy and "
            "nothing you already have changes; afterwards the new project is selected, with a summary of what came in.\n\n"
            "- **Assets are matched by identity, not by name**: one this Mac already has unchanged is reused; one "
            "this Mac has fewer versions of gets the missing versions; one that changed on both sides, or merely shares "
            "a name, comes in as a new asset with a new name (such as “Chen Mo 2”), saved as a new version so that later @s "
            "show the new name. Either way, every @ in the "
            "conversations reads exactly what it read at export.\n"
            "- **Providers**: only ones this Mac lacks are added, without keys; enter them in **Settings ▸ Providers**.\n"
            "- **Writing prompts**: imported settings are used only where yours are still the defaults.\n"
            "- If anything fails, the whole import is abandoned and nothing changes. A project exported by a newer "
            "Inkstone needs an update first.")
        c.head = a
        c.ids = {"export": a}
        return c

    # --- 11 -----------------------------------------------------------------
    def reading():
        c = conv("reading")
        u = c.u(None, "How do I make replies more comfortable to read?")
        a = c.guide(u,
            "## Fonts and sizes\n\n"
            "In **Settings ▸ General ▸ Text**:\n\n"
            "- **Book Typeface** (on by default): replies are set in a serif: Tiempos for Latin text (New York if it "
            "isn't installed), Songti for Chinese, Mincho for Japanese and Myeongjo for Korean. Turn it off for the system sans-serif.\n"
            "- **Reply Text Size**: reply text only, 12 to 25.\n"
            "- **Interface Text Size**: everything else, also 12 to 25. Set them apart: large text to read, a compact interface.\n\n"
            "## Review mode\n\n"
            "⇧⌘R, or the review button at the top right of the toolbar. Only the text is left in the middle and your "
            "messages shrink to a thin line: good for reading a stretch straight through. ⇧⌘R or Esc leaves it.\n\n"
            "## Markdown, tables and math\n\n"
            "Replies are rendered as Markdown: **bold**, *italic*, lists, quotes and tables all display properly.\n\n"
            "| You type | You get |\n"
            "|---|---|\n"
            "| `**bold**` | **bold** |\n"
            "| `*italic*` | *italic* |\n\n"
            "Math is LaTeX: inline between single `$`, like $E = mc^2$; on its own line between `$$`:\n\n"
            "$$\n\\sum_{k=1}^{n} k = \\frac{n(n+1)}{2}\n$$\n\n"
            "If a formula is wrong and can't be rendered, its source is shown instead.")
        c.head = a
        c.ids = {"reading": a}
        return c

    # --- 12 -----------------------------------------------------------------
    def settings():
        c = conv("settings")
        u = c.u(None, "What else is in Settings that I should know about?")
        a = c.guide(u,
            "⌘, opens Settings. Writing prompts are in " + ref("prompts") + ", fonts and sizes in " + ref("reading") + ". The rest:\n\n"
            "## Utility model\n\n"
            "**Settings ▸ General ▸ Utility Model**: pick a cheap, fast model. After each reply it sends a few very "
            "short requests, for three things you can switch on and off separately:\n\n"
            "- summaries after each reply (branch summaries)\n"
            "- automatic conversation titles\n"
            "- suggestions above the input box\n\n"
            "It also writes the manuscript summary. You can write without one; these just won't appear. Its "
            "instructions are still Chinese, so for an English story its output may be in Chinese.\n\n"
            "## Providers\n\n"
            "**Settings ▸ Providers**: add one with + at the bottom left and choose a preset. Fetch Models from Provider "
            "lists what you can use, or add models by hand; Test Connection sends one line to the default model to check the API key and endpoint (no text back counts as a "
            "failure); each "
            "provider has its own default model. **Settings ▸ General ▸ New Conversations Use** decides which model a "
            "conversation started with ⌘N uses. Deleting a provider also clears the utility model and New Conversations "
            "Use if they were set to it; a conversation that used it asks you to pick another when you next send.\n\n"
            "## Language\n\n"
            "**Settings ▸ General ▸ Language**: the interface can be English or Simplified Chinese, following the "
            "system by default. A change takes effect after a restart; there's a Restart Now button. It changes only "
            "menus, buttons and messages; your conversations, manuscripts and prompts stay as they are.\n\n"
            "The user guide and the sample come in English and Chinese. **Help ▸ Add User Guide** adds the edition "
            "that matches the interface language.\n\n"
            "## Prices\n\n"
            "**Settings ▸ Prices**: costs are estimated from a public price table, updated weekly; Update Now, or enter "
            "a price for a model by hand. These are estimates and may differ from your bill.")
        c.head = a
        c.ids = {"settings": a}
        return c

    # --- 13 -----------------------------------------------------------------
    def keys():
        c = conv("keys")
        u = c.u(None, "What are the keyboard shortcuts? And where is my writing stored?")
        a = c.guide(u,
            "## Keyboard shortcuts\n\n"
            "| Shortcut | Does |\n"
            "|---|---|\n"
            "| ⌘N | New conversation |\n"
            "| ⇧⌘N | New project |\n"
            "| ⌘↩ | Send; save in an editor |\n"
            "| ⌘. | Stop generating |\n"
            "| ⌘R | Regenerate the last reply |\n"
            "| ⇧⌘R | Review mode |\n"
            "| Esc | Leave review mode; cancel in an editor |\n"
            "| ⌥⌘M | Show or hide the Overview |\n"
            "| ⌥⇧⌘M | Open the structure in a new window |\n"
            "| ⌘S | Save a milestone in the manuscript |\n"
            "| ⌘B ⌘I ⌘U | Bold, italic, underline in an editor |\n"
            "| ↑ ↓ ← → ↩ | Move and jump on the map |\n"
            "| ⌘, | Settings |\n\n"
            "## Your data and backups\n\n"
            "Everything is stored in a database on this Mac; iCloud sync isn't on yet. To take a project to another "
            "Mac, or keep a copy of its own, export it; see " + ref("export") + ".\n\n"
            "Before each upgrade of the data structure, Inkstone backs up the database. If the database ever fails to "
            "open, Inkstone loads nothing and changes nothing; it explains what went wrong, and **Copy Data To…** copies "
            "the database and every backup somewhere safe, or **Show in Finder** shows where the files are. If you have "
            "just changed versions (especially gone back to an older one), reinstalling the version you used before "
            "usually opens it again.\n\n"
            "## Adding this guide again\n\n"
            "This guide and “Sample: Fog Harbor” were added the first time Inkstone opened. To get them back after "
            "deleting them, choose **Help ▸ Add User Guide**. It only adds; nothing you have is touched.")
        c.head = a
        c.ids = {"keys": a}
        return c

    def guide_project():
        convs = [start(), branches(), overview(), input_box(), prompts(), compression(), manuscript(), assets(),
                 mention(), export(), reading(), settings(), keys()]
        (c_start, c_branches, c_overview, c_input, c_prompts, c_compression, c_manuscript, c_assets, c_mention,
         c_export, c_reading, c_settings, c_keys) = convs
        m = Manuscript(convs)
        m.write("h1", "I. Before You Start", heading=True)
        m.collect("intro", c_start, c_start.ids["intro"])
        m.write("note", "(This paragraph was written directly in the manuscript. Your own joins are text just like "
                        "settled replies, and can go anywhere.)")
        m.write("h2", "II. Conversations and Branches", heading=True)
        m.collect("siren", c_branches, c_branches.ids["siren"])
        m.collect("branches", c_branches, c_branches.ids["explain"])
        m.remove("siren")
        m.collect("tree", c_overview, c_overview.ids["tree"])
        m.collect("writing", c_input, c_input.ids["writing"])
        m.write("h3", "III. Prompts and Long Conversations", heading=True)
        m.collect("layers", c_prompts, c_prompts.ids["layers"])
        m.edit("layers",
               "The system prompt has three layers: the **base writing guidelines** in Settings apply to every "
               "conversation; the **project style** to every conversation in a project; **this conversation** to the "
               "current one only. The last two are set with the System Prompt button below the input box.\n\n"
               "(This block was revised in the manuscript: it has two versions. Use ‹ › below it to go back to the "
               "settled original.)")
        m.collect("compression", c_compression, c_compression.ids["explain"])
        m.write("h4", "IV. The Manuscript", heading=True)
        m.collect("manuscript", c_manuscript, c_manuscript.ids["manuscript"])
        m.collect("weight", c_manuscript, c_manuscript.ids["weight"])
        m.write("h5", "V. Assets and @", heading=True)
        m.collect("assets", c_assets, c_assets.ids["assets"])
        m.collect("mention", c_mention, c_mention.ids["mention"])
        m.write("h6", "VI. Export, Reading and Settings", heading=True)
        m.collect("export", c_export, c_export.ids["export"])
        m.collect("reading", c_reading, c_reading.ids["reading"])
        m.collect("settings", c_settings, c_settings.ids["settings"])
        m.collect("keys", c_keys, c_keys.ids["keys"])
        m.milestone("User guide, first edition")
        m.summary = ("This manuscript is Inkstone's user guide, made of replies settled from thirteen example "
                     "conversations. Before you start: projects, conversations and the manuscript, adding a provider "
                     "and API key, the sidebar and the Trash, and what is still Chinese only. Conversations and "
                     "branches: how branches form, the Overview's map, branch list and info, the input box and the "
                     "buttons under messages. Prompts and long conversations: the three layers of the system prompt, "
                     "context and compression. The manuscript: only what you've settled on. Assets and @: the library, "
                     "versions, referencing assets and other conversations. Export, reading and settings: exporting and "
                     "importing projects, fonts and review mode, the utility model, providers, language, prices, "
                     "shortcuts and backups.")
        return project("User Guide", convs, assets=["en-lin", "en-harbor"], tutorial=True, read_from_top=True,
                       language="en",
                       style="(An example of the project style layer.) Written for authors new to Inkstone: be "
                             "concrete and say where each button is.",
                       manuscript=m,
                       snapshots=[("snap-branches", c_branches,
                                   "The author asked for an opening line for chapter one, one or two sentences that grab "
                                   "the reader at once. Three candidates: the harbour horn sounding three times, the third "
                                   "shorter, meaning a ship didn't make it in; “The seventh stair creaks. Only three people "
                                   "in Fog Harbor know that, and one of them is dead.”; and the mother's key with red thread "
                                   "that Lin Yanqiu unwinds and winds back on the train. The author settled on the second, "
                                   "the seventh stair, and starred it.", ())])

    # --- Sample: Fog Harbor ----------------------------------------------------
    def outline():
        c = Conv("Outline: Three Acts", age_hours=30)
        u = c.u(None, "I'm writing a mystery, working title Fog Harbor. Lin Yanqiu, a detective who quit, comes home "
                      "to Fog Harbor when his mother dies. She drowned on a foggy night in the fog season and the "
                      "police called it an accident. Give me a three-act outline with the key events in each act; "
                      "leave the ending open.")
        a = c.a(u,
            "## Act One: The Rainy Night (chapters 1–3)\n\n"
            "- Lin Yanqiu takes the last train home with a letter his mother gave him three years ago, still unopened.\n"
            "- Flashback: the day he left, his mother gave him the letter on the platform.\n"
            "- He moves into her old room at 17 Lighthouse Street. The landlord, Old Qi, is off; someone is in the "
            "“empty” room next door.\n\n"
            "## Act Two: The Docks (chapters 4–7)\n\n"
            "- His classmate Tang Wan, a clerk at the Harbour Guild, finds that Old Qi bought a night-sailing permit "
            "the night his mother died.\n"
            "- The permit's ship, the *Shun'an*, never came back into port.\n"
            "- Port Authority inspector Chen Mo appears: he is the one living next door.\n"
            "- The old lighthouse flashes once on a foggy night. Midpoint: Lin Yanqiu finally opens the letter.\n\n"
            "## Act Three: The Night Without Lights (chapters 8–10)\n\n"
            "- On the strictest night of the closure, Lin Yanqiu boards the *Shun'an*.\n"
            "- Why his mother went out to sea that night.\n"
            "- Ending to be decided.",
            model=OPUS, provider="Anthropic", summary="Three acts: rainy night, docks, night without lights")
        q = c.u(a, "Give me two directions for the ending, a paragraph each. Don't pick one yet.")
        e1 = c.a(q, "**One: she went aboard herself.**\n\n"
                    "His mother knew what the *Shun'an* carried and boarded to stop it. Old Qi bought the permit for her. "
                    "The letter says so; she knew she might not come back. What Lin Yanqiu finally faces is not a killer "
                    "but a choice his mother made for him.",
                 model=OPUS, provider="Anthropic", label="Ending one: she chose to go", starred=True,
                 summary="The mother went to sea on purpose; the letter explains")
        c.a(q, "**Two: the letter is blank.**\n\n"
               "At the midpoint he opens the letter and finds a blank sheet. She only wanted him to stay. The real clue "
               "was the red-threaded key all along. Colder, and readers may feel tricked unless the key is planted well.",
            model=GEM, provider="Google Gemini", label="Ending two: the blank letter",
            summary="The letter is blank; the clue is the key")
        c.head = e1
        return c

    def chapter_one():
        c = Conv("Chapter 1: The Rainy Night", age_hours=12)
        u1 = c.u(None, "Chapter one opens: Lin Yanqiu comes back to Fog Harbor on the last train. A scene in the station, about 300 words.")
        a1 = c.a(u1, "The horn sounded three times, the third shorter than the other two. Everyone in Fog Harbor knew "
                     "what that meant: a ship had not made it in.\n\n"
                     "Lin Yanqiu sat on a bench in the station until the last train had gone. Only an old man sweeping "
                     "was left in the waiting room. The broom went around his feet and came back, as if checking he "
                     "was still there.\n\n"
                     "“Waiting for someone?” the old man asked.\n\n“No.”\n\n"
                     "The old man didn't ask again. Lin Yanqiu put his hands in his coat pockets and touched the letter. "
                     "Its corners had worn round, but the seal held. For three years he had meant to open it, and every "
                     "time he had only moved it to the other pocket.\n\n"
                     "The clock struck eleven. He stood and picked up his case. It was light: two changes of clothes "
                     "and a photograph of his mother when she was young.",
                 model=OPUS, provider="Anthropic", summary="Station bench, the sweeper, the unopened letter", starred=True)
        c.a(u1, "By the time the train pulled in, the fog had swallowed half the platform.\n\n"
                "Lin Yanqiu got off last. He waited in the doorway for the fog to draw back a little before he stepped "
                "down. No one had come to meet him; he hadn't told anyone.\n\n"
                "A board hung on the railing at the exit: FOG SEASON. HARBOUR CLOSED. NO NIGHT SAILING. Freshly painted, "
                "the same words as three years ago.",
            model=GEM, provider="Google Gemini", label="Platform version",
            summary="Starts from getting off; the closure notice sets up the fog season")
        u2 = c.u(a1, "Next he walks out of the station and sees Lighthouse Street for the first time.")
        a2 = c.a(u2, "There were no cabs outside. The fog walked in from the sea, slowly: first it ate the docks, then "
                     "Lighthouse Street, then the lamp over the door of number seventeen.\n\n"
                     "Lin Yanqiu stood at the end of the street. The old lighthouse stood by the sea, rust running from "
                     "the top all the way down, like a dried tear. His mother used to say the fog seasons began the day "
                     "the lighthouse went dark. He hadn't believed it then and didn't now.\n\n"
                     "He took a step and stopped. The whole street smelled of fish; one place smelled of lamp oil as well.",
                 model=OPUS, provider="Anthropic")
        u3 = c.u(a2, "End the chapter with a small hook: the lighthouse flashes once. Don't explain it.")
        a3 = c.a(u3, "He picked up his case and walked towards seventeen. At the third telegraph pole, the fog behind "
                     "him lit up.\n\n"
                     "Briefly, as if someone at the top of the tower had struck a match and pinched it out.\n\n"
                     "Lin Yanqiu turned. The lighthouse was dark; the fog was fog. He stood and counted to twenty. "
                     "Nothing else happened.\n\n"
                     "He put his hand back in his pocket and walked on. The letter against his fingers was a little damp.",
                 model=OPUS, provider="Anthropic", summary="The lighthouse flashes once, unexplained")
        c.head = a3
        c.ids = {"station": a1, "street": a2, "flash": a3}
        return c

    def chapter_two():
        c = Conv("Chapter 2: The Platform (Flashback)", age_hours=8)
        u = c.u(None, "Chapter two is a flashback: three years ago, the day Lin Yanqiu left, his mother gave him the "
                      "letter on the platform. Show how much went unsaid between them, and plant where the red thread "
                      "comes from. About 400 words.")
        a1 = c.a(u, "There was no fog that day. Fog Harbor gets a few days like that a year: the sea flat, the rust on "
                    "the lighthouse red in the sun.\n\n"
                    "His mother had come an hour early. She sat on a bench with a cloth bundle on her knees and moved "
                    "over when she saw him.\n\n"
                    "“Does your hand still hurt?”\n\n“No.”\n\n"
                    "She looked at the bandage on his left hand and didn't ask again. In the bundle were two buns, a "
                    "boiled egg and a letter. The envelope was the cheapest kind from the general store, glued shut and "
                    "then stitched along the flap with thread.\n\n"
                    "“Read it on the train.”\n\n"
                    "He put it in his pocket. The train wasn't in yet. His mother took out a ring of keys and began "
                    "winding red thread around the bow of one, turn after turn, slowly.\n\n"
                    "“In the fog season you can't see them,” she said. “With this, your hand knows which one it is.”\n\n"
                    "The train came. She stood, put the keys back in her pocket and did up his top button. He got on, "
                    "sat down and looked at her through the glass. She didn't wave. She stood there until the train "
                    "left the platform.\n\n"
                    "He didn't open the letter on the train. Or later.",
                 model=OPUS, provider="Anthropic", starred=True,
                 summary="The farewell, the stitched letter, where the red thread comes from")
        q = c.u(a1, "The last line sums things up too much. End it another way, without saying he never opened it.")
        a2 = c.a(q, "The train came. She stood, put the keys back in her pocket and did up his top button. He got on, "
                    "sat down and looked at her through the glass. She didn't wave. She stood there until the train left "
                    "the platform.\n\n"
                    "After the first tunnel he took the letter out of his pocket, looked at the stitching, and put it back.",
                 model=OPUS, provider="Anthropic", summary="New ending: he looks at the stitching and puts it back")
        c.head = a2
        c.ids = {"platform": a1, "platform-end": a2}
        return c

    def chapter_three():
        c = Conv("Chapter 3: The Landlord", age_hours=5,
                 system="You are helping the author write a mystery set in the fictional port city of Fog Harbor. "
                        "Keep to a cold, spare style.")
        u1 = c.u(None, "Chapter three opens: on a rainy night Lin Yanqiu arrives at the old flat at 17 Lighthouse "
                       "Street and we meet the landlord, Old Qi. The reader should feel uneasy without being able to "
                       "say why. About 400 words.")
        a1 = c.a(u1, "Old Qi was already smiling when the door opened.\n\n"
                     "“Mr Lin! At last!” He took the case from Lin Yanqiu. It wasn't heavy, but he carried it as if it "
                     "were. “I've aired the place every day, the quilt's been out in the sun, and your mother's room, "
                     "well, I haven't touched your mother's room.”\n\n"
                     "Lin Yanqiu said nothing. Two teacups stood on the counter. One was still steaming.\n\n"
                     "“Company?”\n\n"
                     "“No, no,” said Old Qi. “Just me. When one goes cold I pour another. Old habit.”\n\n"
                     "He talked all the way upstairs: the fog season had come early, the Port Authority had raised its "
                     "fees again, the widow next door had moved out. When the seventh stair creaked he stopped for half "
                     "a beat, then went on, faster than before.",
                 summary="Over-friendly landlord; unease from too much talk", tokens=[1820, 640, 0])
        u2a = c.u(a1, "Too obvious. He talks so much the reader can tell straight away. Hold back.")
        c.a(u2a, "The door opened a crack. Half of Old Qi's face appeared; only when he saw who it was did he open it.\n\n"
                 "“You're back.”\n\n“I'm back.”\n\n"
                 "He didn't take the case. He turned and went in. Two teacups stood on the counter. Lin Yanqiu looked at "
                 "them; Old Qi looked at them too. Neither said anything.\n\n"
                 "The seventh stair creaked. Ahead of him, Old Qi paused, and didn't look back.",
            summary="Restrained version: almost no talk, the two teacups do the work", tokens=[2550, 410, 1800])
        c.a(u1, "The door of 17 Lighthouse Street wasn't locked.\n\n"
                "There was no one in the shop. The oil lamp was turned low, and a note lay on the counter: Gone to the "
                "docks. Key's in the usual place. — Qi\n\n"
                "Lin Yanqiu stood a while. He didn't remember any usual place. He hadn't been back in three years, and "
                "the note read as if he'd left yesterday.\n\n"
                "He found the key on the door frame. It was warm.",
            label="Landlord absent", tokens=[1820, 380, 0])
        a3 = c.a(u1, "The rain had soaked Lighthouse Street soft. Lin Yanqiu dragged his case to number seventeen. The "
                     "shop light was still on, the glass fogged.\n\n"
                     "He knocked twice. First a smack of lips inside, then the door opened.\n\n"
                     "“The Lin boy,” said Old Qi. His accent was thicker than three years ago, every sentence sinking at "
                     "the end like a hull scraping a reef. “Raining hard. Come in.”\n\n"
                     "The shop smelled of fish and lamp oil. Old Qi bent for the key under the counter, and Lin Yanqiu "
                     "saw a fresh scar on the back of his neck.\n\n"
                     "“Your mother's room,” Old Qi said, laying the key on the counter instead of handing it over, "
                     "“is still your mother's room.”\n\n"
                     "Lin Yanqiu picked up the key. Red thread was wound around it: his mother's habit.\n\n"
                     "“Who wound that?”\n\n"
                     "Old Qi smacked his lips. “It's always been like that.”\n\n"
                     "The seventh stair creaked. On the eighth, Lin Yanqiu stopped and looked back. Old Qi was still "
                     "behind the counter, his hand flat where the key had been, as if holding down something that might "
                     "run away.",
                 thinking="The author wants unease that can't be pinned down, so the landlord must not look obviously "
                          "guilty. Three small things out of place: a thicker accent (who has he been talking to?), a "
                          "fresh scar, the mother's red thread on the key. End on his hand on the counter, unexplained.",
                 label="Fisherman's accent", summary="Quiet version: accent, scar and red thread feel out of place",
                 starred=True, model=OPUS, provider="Anthropic", tokens=[1820, 980, 0])
        u2 = c.u(a3, "Good. Next he goes upstairs and hears a sound next door, outside his mother's room.")
        a4 = c.a(u2, "The first-floor landing was shorter than he remembered.\n\n"
                     "His mother's door was shut. Dust lay on the handle except for one bright patch the size of a "
                     "thumb. Lin Yanqiu put the key in the lock, and before he could turn it there was a faint sound "
                     "next door, as if someone had pushed a chair back an inch and stopped, waiting.\n\n"
                     "Next door was empty. Old Qi had said so downstairs: the widow had moved out.\n\n"
                     "He didn't move. Through the rain, next door didn't move either. Only a wooden wall stood between the "
                     "rooms; he could almost tell which foot the other person was leaning on.\n\n"
                     "After a long time he turned the key, went in and shut the door behind him. He didn't turn on the light.",
                 model=OPUS, provider="Anthropic", tokens=[3100, 720, 2900],
                 thinking="The polished patch on the handle says someone has been here. Keep the sound next door to "
                          "one, then write both of them keeping still.")
        u3 = c.u(a4, "Try this in the first person.")
        c.a(u3, "", error="HTTP 529: Overloaded", model=OPUS, provider="Anthropic", tokens=[0, 0, 0])
        a5b = c.a(u3, "The landing was shorter than I remembered.\n\n"
                      "My mother's door was shut, dust on the handle except one thumb-sized patch that shone. I put the "
                      "key in the lock, and before I turned it there was a faint sound next door, like a chair pushed "
                      "back an inch and stopped.\n\n"
                      "Next door was empty.\n\n"
                      "I didn't move. I knew the person on the other side hadn't either.",
                  model=OPUS, provider="Anthropic", tokens=[3900, 300, 3100])
        u3b = c.u(a4, "Keep it in the third person, but slower, with one sense besides sound.")
        c.a(u3b, "The landing was shorter than he remembered. Near the floor the wallpaper had curled up, showing an "
                 "older layer beneath, the pale green his mother liked.\n\n"
                 "He stood at the door a moment and caught a faint smell of",
            stop="cancelled", model=OPUS, provider="Anthropic", tokens=[3900, 120, 3100])
        u2b = c.u(a3, "Skip going upstairs. Jump to the next morning, when he meets Tang Wan at the docks.")
        c.a(u2b, "The fog hadn't lifted the next day.\n\n"
                 "Tang Wan sat behind the window of the Guild's upstairs office with three ledgers open. She saw Lin "
                 "Yanqiu, didn't get up, and pointed her pen at the chair opposite.\n\n"
                 "“Lighthouse Street?”\n\n“Yes.”\n\n"
                 "“Old Qi bought a night-sailing permit last month,” she said, still looking at the ledger. “A man who "
                 "keeps a general store. What does he want with a permit?”",
            label="Straight to the next day", tokens=[2600, 330, 1700])
        u1b = c.u(None, "Chapter three opens: make it daytime. Lin Yanqiu moves in as a new tenant, and Old Qi doesn't know him.")
        c.a(u1b, "By noon the fog had thinned enough to show the rust on top of the lighthouse.\n\n"
                 "“A room?” Old Qi pushed the abacus aside. “There's one on the top floor. Faces the sea. Damp.”\n\n"
                 "“I want the east room on the first floor.”\n\n"
                 "The beads stopped. Old Qi looked up and, for the first time, properly looked at the stranger.",
            label="Daytime, new tenant", summary="Roles swapped: the landlord doesn't know him")
        c.head = a5b
        c.ids = {"accent": a3, "upstairs": a4}
        return c

    def chapter_four():
        c = Conv("Chapter 4: The Guild Office", age_hours=3,
                 system="The clues start in this chapter. Give the reader one new fact per scene.")
        u1 = c.u(None, "Chapter four: the next morning Lin Yanqiu goes to the Harbour Guild to see his classmate Tang "
                       "Wan. She finds Old Qi bought a night-sailing permit the night his mother died. About 400 words.")
        a1 = c.a(u1, "The fog hadn't lifted the next day.\n\n"
                     "The Guild stood behind the docks; its upstairs window faced Pier Three. Tang Wan sat behind it "
                     "with three ledgers open. She saw Lin Yanqiu, didn't get up, and pointed her pen at the chair "
                     "opposite.\n\n"
                     "“Lighthouse Street?”\n\n“Yes.”\n\n"
                     "“I'm sorry,” she said, eyes still on the ledger. She turned a page, stopped, turned the ledger "
                     "round and pushed it across. “October the fourteenth. The night your mother died.”\n\n"
                     "The line read: Night-sailing permit, one. *Shun'an*. Handled by Qi.\n\n"
                     "“A man with a general store,” said Tang Wan. “What does he want with a permit?”\n\n"
                     "Lin Yanqiu looked at the name. It had been written hard; the last stroke had torn the paper.\n\n"
                     "“Where's the *Shun'an* now?”\n\n"
                     "Tang Wan took the ledger back and closed it. “It never came into port again.”",
                 model=OPUS, provider="Anthropic", starred=True, summary="The permit in the ledger; the Shun'an is gone")
        c.a(u1, "Tang Wan wasn't there.\n\nA young man Lin Yanqiu didn't know said she had gone to the Port Authority "
                "and would be back in the afternoon. Lin Yanqiu said he would wait.\n\n"
                "The young man poured him tea, went back to his desk, then got up again and put one of the ledgers in a drawer.",
            model=DS, provider="DeepSeek", label="Tang Wan absent", summary="Tang Wan is out; a ledger is put away")
        u2 = c.u(a1, "Next they go to Pier Three to look at the Shun'an's old berth.")
        a2 = c.a(u2, "Half a mooring line was still tied to a post on Pier Three, cut clean.\n\n"
                     "Tang Wan stayed at the top of the steps. Lin Yanqiu crouched and turned the rope over. A red "
                     "thread was wound into it, bleached by the water, but you could still tell the colour.\n\n"
                     "He pulled it out and closed his hand on it.\n\n"
                     "“What is it?” asked Tang Wan.\n\n"
                     "“Nothing.”\n\n"
                     "The tide was going out. A fresh notch showed on the post, at exactly the height of a man's neck.",
                 model=OPUS, provider="Anthropic", summary="Cut rope, bleached red thread, the notch on the post",
                 contextSummary="Lin Yanqiu came back to Fog Harbor and moved into his mother's old room at 17 "
                                "Lighthouse Street. The landlord, Old Qi, is off, and someone is in the room next door "
                                "that should be empty. The next day Tang Wan shows him the Guild ledger: Old Qi bought "
                                "a night-sailing permit for the Shun'an the night his mother drowned, and the ship never "
                                "came back. At Pier Three he finds a bleached red thread in a cut mooring line and "
                                "doesn't tell Tang Wan.")
        u3 = c.u(a2, "Last scene: on the way back to number seventeen someone follows him. It's the man next door, "
                     "Chen Mo of the Port Authority. Don't let them have it out.")
        a3 = c.a(u3, "The fog was thicker than in the morning. At the end of Lighthouse Street Lin Yanqiu heard steps "
                     "behind him, half a beat off his own.\n\n"
                     "He stopped at the shop door and pretended to look for his key. The steps stopped too.\n\n"
                     "“Mr Lin.”\n\n"
                     "A man in a Port Authority uniform came out of the fog, early thirties, cap pulled low. He smelled "
                     "of camphor, the same smell that had come under the door next door last night.\n\n"
                     "“Port Authority. Chen Mo,” the man said. “Routine registration. New residents have to register.”\n\n"
                     "“I'm not new.”\n\n"
                     "Chen Mo looked at him a while, wrote something in his notebook, closed it and walked back into the "
                     "fog. When he went upstairs, the seventh stair didn't creak.",
                 model=OPUS, provider="Anthropic", summary="Chen Mo appears: camphor and a stair that doesn't creak")
        c.head = a3
        c.ids = {"ledger": a1, "dock": a2, "chen": a3}
        return c

    def chapter_five():
        c = Conv("Chapter 5: The Lighthouse (Still Trying)", effort="high", age_hours=1)
        u = c.u(None, "@{snap-four} @{snap-clues} Chapter five is about the lighthouse. Don't write yet: give me three "
                      "reasons it might flash on a foggy night, one sentence each, that fit the clues so far.")
        a = c.a(u, "1. **A signal**: someone is using the lighthouse to signal the *Shun'an*; one flash means “come in”.\n"
                   "2. **A search**: Chen Mo is looking for something the mother hid in the tower, striking a match to "
                   "see, and Lin Yanqiu saw it.\n"
                   "3. **A vigil**: since the mother drowned, Old Qi climbs up every night and strikes a match, the old "
                   "custom of lighting the way for the drowned.",
                model=OPUS, provider="Anthropic",
                thinking="Clues so far: the missing Shun'an, the permit, the red thread, Chen Mo's camphor, the flash "
                         "in chapter one. Put one reason each on the ship, Chen Mo and Old Qi, so the author can choose "
                         "where the second half of act two leans.")
        q = c.u(a, "The third is best; it makes Old Qi real at once. Write a scene: Lin Yanqiu climbs the lighthouse at night and runs into Old Qi.")
        c.a(q, "The tower door wasn't locked. Lin Yanqiu climbed; every rung of the iron ladder shook. Halfway up he "
               "smelled a struck match.\n\n"
               "Someone was crouching on the platform at the top, back to him, seven burnt matches laid side by side on "
               "the iron plate.\n\n"
               "“The day your mother went,” Old Qi said, without turning, “I made her a promise.”",
            model=OPUS, provider="Anthropic", label="Runs into him")
        q2 = c.u(a, "The third is best. Lin Yanqiu climbs the lighthouse at night, but in this scene he doesn't meet "
                    "Old Qi yet; he only finds traces.")
        d2 = c.a(q2, "The tower door wasn't locked. Lin Yanqiu climbed; every rung of the iron ladder shook.\n\n"
                     "There was no one on the platform. Wind came through the broken glass, salt with the sea. On the "
                     "iron plate lay seven burnt matches side by side, evenly spaced; the newest still smelled of sulphur.\n\n"
                     "Seven. Counting from the fourteenth, today was the seventh day.",
                 model=OPUS, provider="Anthropic", label="Only traces", starred=True,
                 summary="Seven matches at the top: the seventh day since she drowned")
        c.head = d2
        return c

    def clue_table():
        c = Conv("Clue Table", age_hours=2.5)
        u = c.u(None, "@{snap-one} @{snap-two} @{snap-three} @{snap-four} Put the clues up to chapter four in a table: clue, chapter, what it might point to, and whether it's been paid off.")
        c.a(u, "| Clue | Chapter | Might point to | Status |\n"
               "|---|---|---|---|\n"
               "| The unopened letter | 1, 2 | Why the mother went to sea | Opened at the midpoint |\n"
               "| Red thread on the key | 2, 3 | The mother's habit; also in the cut rope | Echoed in ch. 4 |\n"
               "| The lighthouse flashes | 1 | Someone in the tower | Open |\n"
               "| Fresh scar on Old Qi's neck | 3 | He was on the boat that night | Open |\n"
               "| The empty room next door | 3 | Chen Mo | Revealed in ch. 4 |\n"
               "| Night-sailing permit | 4 | The *Shun'an* | To follow up |\n"
               "| Notch on the post | 4 | Someone was tied at the pier | Open |\n"
               "| The seventh stair is silent | 4 | Chen Mo knows where to step | Open |\n\n"
               "Four are still open. I'd pay off the scar first in chapter six; it's closest to Old Qi's thread.",
            model=GEM, provider="Google Gemini")
        c.head = c.nodes[-1]["id"]
        return c

    def bio():
        c = Conv("Character Sheet: Tang Wan", age_hours=40)
        u = c.u(None, "Write up Tang Wan's character sheet in a structured format, so I can move it into the asset library later.")
        c.a(u, "# Tang Wan\n\n"
               "> “Ledgers don't lie. The people who keep them do.”\n\n"
               "## Basics\n\n"
               "- **Age**: 27\n"
               "- **Work**: clerk at the Harbour Guild\n"
               "- **To the protagonist**: classmate from school; they *once* admired each other\n\n"
               "## Character\n\n"
               "1. Cool: does the sums first, talks second.\n"
               "2. Sharp: gives powerful people no quarter.\n"
               "3. Soft: quietly pays the berth fees of small boat owners who can't.\n\n"
               "---\n\n"
               "## Her role in the story\n\n"
               "She is Lin Yanqiu's way into the **dock economy**. In chapter four she finds Old Qi's "
               "`night-sailing permit`, the first fact tying the landlord to the closure order.\n\n"
               "### Open questions\n\n"
               "- [ ] Does she know how his mother died?\n"
               "- [x] She and Old Qi are not friends",
            model=GEM, provider="Google Gemini", tokens=[900, 520, 0])
        c.head = c.nodes[-1]["id"]
        return c

    openings = [
        ("The horn", "The horn sounded three times, the third shorter than the other two. A ship had not made it in."),
        ("Red thread", "His mother's key had a red thread wound around it. On the train he unwound it, then wound it back."),
        ("Lighthouse", "The old lighthouse lit up tonight. Just once, like a match struck and pinched out."),
        ("Ledger", "When Tang Wan closed the ledger she saw the last page had been torn out, neatly, as if along a ruler."),
        ("Fog", "The fog walked in from the sea, slowly: first the docks, then Lighthouse Street, then the lamp over number seventeen."),
        ("Letter", "The letter had been in his pocket for three years. Its corners had worn round, but the seal held."),
        ("Fish", "The whole street smelled of fish; only Old Qi's shop smelled of lamp oil too, like a sentence left unfinished."),
        ("Seventh stair", "The seventh stair creaks. Only three people in Fog Harbor know that, and one of them is dead."),
        ("Rain", "It rained all night, and by morning a fine green had grown between the stones of Lighthouse Street."),
        ("Telegram", "The telegram had four words: MOTHER ILL COME HOME. By the time he reached Fog Harbor, the funeral was four days over."),
        ("Hands", "Old Qi had big hands, every knuckle scarred. While he counted the money, Lin Yanqiu counted his fingers."),
        ("Tide", "When the tide went out, a fresh notch showed on a post at the pier, at exactly the height of a man's neck."),
    ]

    def wide():
        c = Conv("Wide Tree: Twelve Ways to Open", age_hours=60)
        u = c.u(None, "Write an opening line for chapter one. One or two sentences that grab the reader at once.")
        ids = []
        for i, (label, text) in enumerate(openings):
            ids.append(c.a(u, text, label=label if i % 3 == 0 else None, starred=(label in ("Seventh stair", "Tide")),
                           model=[DS, OPUS, GEM][i % 3], provider=["DeepSeek", "Anthropic", "Google Gemini"][i % 3],
                           tokens=[420, 60, 0]))
        c.head = ids[7]
        return c

    def sample_project():
        five, four, three, two, one = chapter_five(), chapter_four(), chapter_three(), chapter_two(), chapter_one()
        clues = clue_table()
        convs = [c.sample() for c in (five, four, three, two, one, clues, outline(), bio(), wide())]
        m = Manuscript(convs)
        m.write("act1", "Act One: The Rainy Night", heading=True)
        m.collect("station", one, one.ids["station"])
        m.collect("street", one, one.ids["street"])
        m.collect("flash", one, one.ids["flash"])
        m.collect("platform", two, two.ids["platform"])
        m.edit("platform", two.nodes[[n["id"] for n in two.nodes].index(two.ids["platform"])]["text"]
               .rsplit("\n\n", 2)[0] + "\n\n"
               "After the first tunnel he took the letter out of his pocket, looked at the stitching, and put it back.")
        m.write("bridge", "The moment the train pulled in, this was the platform he remembered. Three years, and the "
                          "fog in Fog Harbor hadn't changed at all.")
        m.collect("accent", three, three.ids["accent"])
        m.edit("accent",
               "The rain had soaked Lighthouse Street soft. Lin Yanqiu dragged his case to number seventeen. The shop "
               "light was still on, the glass fogged.\n\n"
               "He knocked twice. First a smack of lips inside, then the door opened.\n\n"
               "“The Lin boy,” said Old Qi. His accent was thicker than three years ago. “Raining hard. Come in.”\n\n"
               "The shop smelled of fish and lamp oil. Old Qi bent for the key under the counter, and Lin Yanqiu saw a "
               "fresh scar on the back of his neck.\n\n"
               "Red thread was wound around the key: his mother's habit.\n\n"
               "“Who wound that?”\n\n"
               "Old Qi smacked his lips. “It's always been like that.”")
        m.collect("upstairs", three, three.ids["upstairs"])
        m.milestone("Act one settled")
        m.write("act2", "Act Two: The Docks", heading=True)
        m.collect("ledger", four, four.ids["ledger"])
        m.collect("dock", four, four.ids["dock"])
        m.collect("chen", four, four.ids["chen"])
        m.milestone("First three scenes of act two")
        m.summary = ("Lin Yanqiu, a detective who quit three years ago, takes the last train home to fog-bound Fog "
                     "Harbor after his mother's death, carrying a letter she gave him on the platform that he has never "
                     "opened; on Lighthouse Street the old lighthouse flashes once in the fog. In a flashback his mother "
                     "winds red thread around a key so her hand can find it in the fog. The landlord, Old Qi, unsettles "
                     "him with a thicker accent, a fresh scar and the red thread on the key, and someone is in the empty "
                     "room next door. In act two, Guild clerk Tang Wan finds Old Qi bought a night-sailing permit the "
                     "night his mother drowned, for the Shun'an, which never came back; at Pier Three Lin Yanqiu finds a "
                     "bleached red thread in a cut rope. On the way home Port Authority inspector Chen Mo follows him, "
                     "smelling of the same camphor as the room next door.")
        return project("Sample: Fog Harbor", convs, tutorial=True, language="en",
                       assets=["en-lin", "en-qi", "en-tang", "en-chen", "en-harbor", "en-no17", "en-guild", "en-order",
                               "en-style"],
                       style="Third person limited, past tense. Cold and spare: few adjectives, no interior monologue, "
                             "no dialogue tags.",
                       manuscript=m, snapshots=[
                           ("snap-one", one,
                            "Lin Yanqiu sits in Fog Harbor station until the last train has gone; only an old sweeper is "
                            "left. In his pocket is a letter he hasn't opened in three years; his case holds two changes of "
                            "clothes and a photo of his mother young. Outside he reaches the end of Lighthouse Street: the "
                            "derelict lighthouse streaked with rust, and among the smell of fish, a smell of lamp oil. On the "
                            "way to number seventeen the lighthouse flashes once in the fog behind him, briefly, and not again.", ()),
                           ("snap-two", two,
                            "Flashback. Three years ago, on a rare day without fog, his mother sees Lin Yanqiu off at the "
                            "station. She glances at the bandage on his left hand and asks nothing more, and gives him a "
                            "cloth bundle with a letter, pasted shut and then stitched, to read on the train. Waiting, she "
                            "winds red thread round a key so her hand can find it in the fog. She doesn't wave as the train "
                            "leaves. After the first tunnel he takes out the letter, looks at the stitching, and puts it back.", ()),
                           ("snap-three", three,
                            "A rainy night: Lin Yanqiu returns to number seventeen, Lighthouse Street. The landlord, Old Qi, "
                            "has a thicker accent than three years ago and a fresh scar on his neck; the key he hands over "
                            "has red thread wound round it, the mother's habit, and he says it's always been like that. The "
                            "seventh stair creaks on the way up. The handle of the mother's door has one rubbed-clean spot; "
                            "as Lin Yanqiu puts the key in, a chair shifts in the supposedly empty room next door, and then "
                            "neither side moves. The author is trying this passage in the first person.", ()),
                           ("snap-four", four,
                            "Next day Lin Yanqiu finds his school friend Tang Wan at the Guild office. The ledger shows that "
                            "the night his mother drowned, Old Qi bought a night-sailing permit for the Shun'an, which never "
                            "came back to port. At Pier Three he finds a bleached red thread in a cut rope and doesn't tell "
                            "Tang Wan; the ebb uncovers a fresh notch on a post. On the way back, Port Authority inspector "
                            "Chen Mo follows him, says it's routine registration, and smells of the same camphor as the room "
                            "next door. On Chen Mo's way upstairs the seventh stair makes no sound.", ()),
                           ("snap-clues", clues,
                            "The author had the clues up to chapter four put in a table. Still open: the lighthouse flash "
                            "(ch. 1), the fresh scar on Old Qi's neck (ch. 3), the notch on the post (ch. 4), the silent "
                            "seventh stair (ch. 4). Echoed or revealed: the red thread from the key turns up in the cut rope, "
                            "and the empty room next door is Chen Mo's. The letter is to be opened at the midpoint; the permit "
                            "and the Shun'an are to be followed up. The suggestion is to pay off Old Qi's scar first in "
                            "chapter six.", ()),
                       ])

    return ASSETS_EN, [guide_project(), sample_project()]
