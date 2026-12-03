#!/usr/bin/env python3
"""Generates Inkstone/Tutorial/SampleContent.json: the tutorial and the test data.

- Projects marked "tutorial" (使用指南, 示例：雾港) ship to everyone: 帮助 ▸ 添加使用指南 adds them next to
  the user's own work. Their replies carry no token counts, so they add nothing to anyone's spend.
- The other projects are test data for debug builds only (开发 ▸ 载入测试数据 replaces everything with all of it).

All story content is original (the 雾港 mystery and the 盐与星图 voyage are made up).
Hand-written conversations exercise specific features; generated ones stress the tree and the map.

Run:  python3 -I Tools/make_seed.py
"""
import json
import pathlib
import random

OUT = pathlib.Path(__file__).resolve().parent.parent / "Inkstone" / "Tutorial" / "SampleContent.json"
DS = "deepseek-flash"
OPUS = "claude-opus-5-5"
GEM = "gemini-2.5-pro"


class Conv:
    def __init__(self, title, system="", effort=None, age_hours=0.0):
        self.title, self.system, self.effort, self.age_hours = title, system, effort, age_hours
        self.nodes, self.head = [], None

    def add(self, parent, role, text, **kw):
        nid = f"n{len(self.nodes)}"
        node = {"id": nid, "parent": parent, "role": role, "text": text}
        for key in ("thinking", "model", "provider", "label", "summary", "error", "stop", "contextSummary"):
            if kw.get(key) is not None:
                node[key] = kw[key]
        if kw.get("starred"):
            node["starred"] = True
        if role == "assistant" and kw.get("model", "x") is not None:
            node.setdefault("model", DS)
            node.setdefault("provider", "DeepSeek")
            out = kw.get("tokens") or [1200 + 40 * len(self.nodes), max(len(text) * 2 // 3, 1), kw.get("cache", 0)]
            node["tokens"] = out
        self.nodes.append(node)
        return nid

    def u(self, parent, text, **kw):
        return self.add(parent, "user", text, **kw)

    def a(self, parent, text, **kw):
        return self.add(parent, "assistant", text, **kw)

    def guide(self, parent, text, **kw):
        """A reply in the tutorial: no model, no tokens (it was written for the guide, not generated)."""
        return self.add(parent, "assistant", text, model=None, **kw)

    def sample(self):
        """Tutorial copies of story conversations: keep the model names, drop the token counts."""
        for node in self.nodes:
            if "tokens" in node:
                node["tokens"] = [0, 0, 0]
        return self

    def json(self):
        return {"title": self.title, "systemPrompt": self.system, "effort": self.effort,
                "ageHours": self.age_hours, "head": self.head, "nodes": self.nodes}


class Manuscript:
    """Steps replayed in order by the loader. Blocks are appended; `key` names a block for later steps."""

    def __init__(self, conversations):
        self.conversations, self.steps, self.summary = conversations, [], None

    def write(self, key, text, heading=False):
        self.steps.append({"op": "write", "key": key, "text": text, "structure": heading})

    def collect(self, key, conv, node, heading=False):
        self.steps.append({"op": "collect", "key": key, "conversation": self.conversations.index(conv),
                           "node": node, "structure": heading})

    def edit(self, key, text):
        self.steps.append({"op": "edit", "key": key, "text": text})

    def remove(self, key):
        self.steps.append({"op": "remove", "key": key})

    def milestone(self, note):
        self.steps.append({"op": "milestone", "text": note})

    def json(self):
        return {"steps": self.steps, "summary": self.summary}


def project(name, conversations, assets=(), tutorial=False, read_from_top=False, style="", manuscript=None):
    return {"name": name, "tutorial": tutorial, "readFromTop": read_from_top, "stylePrompt": style, "assets": list(assets),
            "conversations": [c.json() for c in conversations],
            "manuscript": manuscript.json() if manuscript else None}


# ---------------------------------------------------------------------------
# Library assets (cross-project)
# ---------------------------------------------------------------------------

ASSETS = [
    {"key": "lin", "kind": "character", "name": "林砚秋", "body":
     "雾港刑侦科前探员，三十四岁。辞职三年后因母亲的死讯回到雾港。\n\n"
     "- 外在：瘦，左手无名指缺半截（旧案留下的），习惯把手插在大衣口袋里。\n"
     "- 说话：短句，几乎不用形容词；被问到私事时会把话题转回案子。\n"
     "- 弱点：对雾和汽笛声有生理性的恐惧，但从不承认。\n"
     "- 秘密：母亲生前给他寄过一封信，他至今没有拆。"},
    {"key": "qi", "kind": "character", "name": "祁老三", "body":
     "灯塔街十七号的房东，五十多岁，前渔民。\n\n"
     "- 本地渔民口音，说话前习惯先咂一下嘴。\n"
     "- 表面热络，实际上记得每个房客的作息。\n"
     "- 手上总有洗不掉的鱼腥和煤油味。\n"
     "- 与林砚秋母亲的死有关，但不是凶手。"},
    {"key": "tang", "kind": "character", "name": "唐婉", "body":
     "码头商会的账房，二十七岁，林砚秋的高中同学。\n\n"
     "- 精于算账，能从一张提货单看出船走了哪条航线。\n"
     "- 冷静、刻薄，但对弱者心软。\n"
     "- 在《盐与星图》里以「星图抄写员」的身份客串（跨项目复用测试）。"},
    {"key": "harbor", "kind": "place", "name": "雾港旧城", "body":
     "北方港口城市，一年中有四个月被海雾覆盖。旧城沿海湾呈弧形分布，"
     "灯塔街是最靠近码头的一条街，街口有一座废弃的灯塔。雾季时，城里的人靠汽笛和钟声判断时间。"},
    {"key": "no17", "kind": "place", "name": "灯塔街十七号", "body":
     "三层砖楼，底层是祁老三的杂货铺。二楼东侧是林砚秋母亲生前住的房间，至今没有租出去。"
     "楼梯第七级会响；三楼的窗户正对废弃的灯塔。"},
    {"key": "tax", "kind": "setting", "name": "雾季封港令", "body":
     "每年雾季，港务局会发布封港令：夜间禁止任何船只进出港。"
     "违令者罚没货物。但商会有「夜航特许状」，一张特许状的黑市价格相当于一艘小船。"},
    {"key": "style-cold", "kind": "note", "name": "文风指南：冷峻白描", "body":
     "- 少用形容词和比喻，靠动作和细节传达情绪。\n"
     "- 对白不加「他愤怒地说」这类提示语。\n"
     "- 每场戏只写一个最关键的感官细节。\n"
     "- 段落结尾不做总结、不升华。\n\n"
     "两个项目共用这份指南（跨项目引用测试）。"},
    {"key": "tide", "kind": "setting", "name": "潮汐历", "body":
     "《盐与星图》世界里的历法：一年分为十三个潮月，每个潮月以当月最大潮的高度命名。"
     "第十三个潮月「无潮月」只有九天，海面完全静止，所有航行都被禁止。"},
]

# ---------------------------------------------------------------------------
# 雾港 · 第三章：房东登场 — the main hand-written branching conversation
# ---------------------------------------------------------------------------

def chapter_three():
    c = Conv("第三章：房东登场", system="你在协助作者写一部发生在虚构港口城市「雾港」的悬疑小说。遵循冷峻白描的文风。",
             age_hours=2)
    u1 = c.u(None, "第三章开头：林砚秋在雨夜回到灯塔街十七号的旧公寓，房东祁老三第一次出场。要让读者隐约觉得不安，但说不出哪里不对。600 字左右。")

    a1 = c.a(u1, "门开的时候，祁老三已经在笑了。\n\n"
             "“哎呀，林先生！可算回来了！”他一把接过林砚秋手里的箱子，箱子不重，他却拎得很用力，"
             "“楼上我天天给你通风，被子也晒过了，你娘那屋——哎，你娘那屋我一直没动。”\n\n"
             "林砚秋没有说话。他看见柜台上摆着两只茶杯，其中一只还在冒热气。\n\n"
             "“有客人？”\n\n"
             "“没有没有，”祁老三说，“我自己喝，一只凉了就倒一只新的，老毛病。”\n\n"
             "他领着林砚秋上楼，一路都在说话：雾季来得早，港务局又加了税，隔壁的寡妇搬走了。"
             "第七级楼梯响的时候，他的话停了半拍，然后接上了，接得比之前更快。",
             summary="房东热情过头，靠话多制造不安", tokens=[1820, 640, 0])
    u2a = c.u(a1, "太刻意了，祁老三的话太多，读者一眼就看出他有问题。收着写。")
    c.a(u2a, "门开了一条缝。祁老三的半张脸露出来，看清是谁，才把门拉开。\n\n"
            "“回来了。”\n\n“回来了。”\n\n"
            "他没接箱子，转身往里走。柜台上摆着两只茶杯。林砚秋看了一眼，祁老三也看了一眼，谁都没提。\n\n"
            "楼梯第七级响了一声。祁老三在前面停了停，没回头。",
        summary="克制版：对话极简，靠两只茶杯留白", tokens=[2550, 410, 1800])

    a2 = c.a(u1, "灯塔街十七号的门没有锁。\n\n"
             "杂货铺里没人，煤油灯拧得很小，柜台上压着一张纸条：「去码头了，钥匙在老地方。——祁」\n\n"
             "林砚秋站了一会儿。他不记得「老地方」是哪里。他已经三年没有回来过了，而祁老三写这张纸条的样子，"
             "好像他昨天才离开。\n\n"
             "他在门框上摸到了钥匙。钥匙是温的。",
             label="房东缺席", tokens=[1820, 380, 0])

    a3 = c.a(u1, "雨把灯塔街泡软了。林砚秋拖着箱子走到十七号门口，杂货铺的灯还亮着，玻璃上全是水汽。\n\n"
             "他敲了两下。里面先是咂嘴的声音，然后门开了。\n\n"
             "“林家的。”祁老三说。他的口音比三年前更重，尾音往下沉，像船底刮过礁石，"
             "“雨大，进来。”\n\n"
             "铺子里有一股鱼腥和煤油混在一起的味道。祁老三弯腰去够柜台下面的钥匙，林砚秋看见他后颈上有一道新结的疤。\n\n"
             "“你娘那屋，”祁老三把钥匙放在柜台上，没有递过来，“还是你娘那屋。”\n\n"
             "林砚秋拿起钥匙。钥匙上缠着一根红线，是他母亲的习惯。\n\n"
             "“谁缠的？”\n\n"
             "祁老三咂了一下嘴。“一直就缠着。”\n\n"
             "楼梯第七级响了。林砚秋在第八级上停下来，回头看。祁老三还站在柜台后面，手按在钥匙原来放的地方，"
             "像是按着一只随时会跑掉的东西。",
             thinking="作者要的是“隐约不安但说不出哪里不对”。不能让房东显得明显可疑。可以用三个错位的小细节："
                      "口音变重（他最近常和谁说话？）、后颈的新疤、钥匙上母亲习惯缠的红线。最后一个画面留给手按在柜台上，不解释。",
             label="渔民口音", summary="压抑版：口音、新疤、红线三个细节制造错位感",
             starred=True, model=OPUS, provider="Anthropic", tokens=[1820, 980, 0])

    u2 = c.u(a3, "很好。接下来写他上楼，在母亲的房间门口听到隔壁有声音。")
    a4 = c.a(u2, "二楼的走廊比他记忆里短。\n\n"
             "母亲的房门关着，门把手上落了一层薄灰，只有一个拇指大小的地方是亮的。"
             "林砚秋把钥匙插进锁孔，还没转，隔壁传来一声很轻的响动——像是有人把椅子往后挪了一寸，然后停住，等着。\n\n"
             "隔壁是空房。祁老三在楼下说过，寡妇搬走了。\n\n"
             "他没有动。雨声里，隔壁也没有再动。两个房间之间只隔着一层木板，他甚至能想象出对面那个人"
             "把重心放在哪只脚上。\n\n"
             "过了很久，他转动钥匙，推门进去，把门在身后关上。他没有开灯。",
             model=OPUS, provider="Anthropic", tokens=[3100, 720, 2900],
             thinking="用“门把手上被擦亮的一小块”说明有人来过；隔壁的声音要克制，只写一次，然后写双方的静止。")
    u3 = c.u(a4, "把这段改成第一人称试试。")
    c.a(u3, "", error="HTTP 529：Overloaded", model=OPUS, provider="Anthropic", tokens=[0, 0, 0])
    a5b = c.a(u3, "二楼的走廊比我记忆里短。\n\n"
              "母亲的房门关着，门把手上落了一层薄灰，只有拇指大小的一块是亮的。我把钥匙插进锁孔，"
              "还没转，隔壁传来一声很轻的响动，像有人把椅子往后挪了一寸，然后停住。\n\n"
              "隔壁是空房。\n\n"
              "我没有动。我知道对面的人也没有动。",
              model=OPUS, provider="Anthropic", tokens=[3900, 300, 3100])
    u3b = c.u(a4, "还是保持第三人称，但节奏再慢一点，加一个声音以外的感官细节。")
    c.a(u3b, "二楼的走廊比他记忆里短。墙纸在靠近地面的地方卷起来，露出底下更早的一层，是母亲喜欢的那种淡绿色。\n\n"
             "他在门口站了一会儿，闻到一股很淡的",
        stop="cancelled", model=OPUS, provider="Anthropic", tokens=[3900, 120, 3100])

    u2b = c.u(a3, "跳过上楼，直接写第二天早上，他在码头见到唐婉。")
    c.a(u2b, "第二天雾没有散。\n\n"
             "唐婉在商会二楼的窗口后面，面前摊着三本账。她看见林砚秋，没有起身，用笔尖点了点对面的椅子。\n\n"
             "“灯塔街？”\n\n“嗯。”\n\n"
             "“祁老三上个月买了一张夜航特许状，”她说，眼睛还在账上，“一个开杂货铺的，买特许状做什么？”",
        label="直接跳到第二天", tokens=[2600, 330, 1700])

    # An edited first message makes a second root.
    u1b = c.u(None, "第三章开头：改成白天。林砚秋是以新房客的身份搬进来的，祁老三不认识他。")
    c.a(u1b, "中午的雾薄了一些，能看见灯塔顶上的铁锈。\n\n"
             "“租房？”祁老三把算盘往旁边推了推，“三楼还有一间，朝海，潮。”\n\n"
             "“我要二楼东边那间。”\n\n"
             "算盘珠子停了。祁老三抬起头，第一次认真地看了这个陌生人一眼。",
        label="白天·新房客", summary="身份互换：房东不认识主角")

    c.head = a5b
    c.ids = {"busy": a1, "accent": a3, "upstairs": a4}
    return c


# ---------------------------------------------------------------------------
# 雾港 · 人物小传 — block markdown for the renderer
# ---------------------------------------------------------------------------

def markdown_bio():
    c = Conv("人物小传：唐婉（Markdown 渲染测试）", age_hours=26)
    u = c.u(None, "帮我整理唐婉的人物小传，用结构化的格式，方便我以后放进素材库。")
    c.a(u, "# 唐婉\n\n"
           "> 「账不会骗人，骗人的是记账的人。」\n\n"
           "## 基本信息\n\n"
           "- **年龄**：27 岁\n"
           "- **职业**：码头商会账房\n"
           "- **与主角关系**：高中同学，*曾经*互相欣赏\n\n"
           "## 性格\n\n"
           "1. 冷静：遇事先算账，再说话。\n"
           "2. 刻薄：对有权势的人说话不留余地。\n"
           "3. 心软：会偷偷替交不起泊位费的小船主垫钱。\n\n"
           "---\n\n"
           "## 在故事中的功能\n\n"
           "她是林砚秋进入**码头经济**这条线索的入口。第三章她发现祁老三买了 `夜航特许状`，"
           "这是全书第一个把「房东」和「封港令」连起来的信息点。\n\n"
           "### 待定\n\n"
           "- [ ] 她是否知道林砚秋母亲的死因？\n"
           "- [x] 她和祁老三没有私交\n\n"
           "Mixed 中英文 typography check: “Fog Harbor” 与「雾港」，数字 1930、温度 -3°C，省略号……破折号——结束。",
       model=GEM, provider="Google Gemini", tokens=[900, 520, 0])
    c.head = c.nodes[-1]["id"]
    return c


# ---------------------------------------------------------------------------
# 雾港 · 宽树：同一个开头的十二种写法
# ---------------------------------------------------------------------------

OPENINGS = [
    ("汽笛", "汽笛响了三声，第三声比前两声短。雾港的人都知道，这意味着有船没能进港。"),
    ("红线", "母亲的钥匙上缠着一根红线。林砚秋在火车上把它解开，又缠了回去。"),
    ("灯塔", "废弃的灯塔今晚亮了。只亮了一下，像有人划了一根火柴，又立刻把它掐灭。"),
    ("账本", "唐婉合上账本的时候，发现最后一页被人撕掉了，撕得很整齐，像是用尺子比着。"),
    ("雾", "雾是从海上走进城里的，走得很慢，先吃掉码头，再吃掉灯塔街，最后吃掉十七号门口那盏灯。"),
    ("信", "那封信在他口袋里放了三年。信封的边角已经磨圆了，但封口还是好的。"),
    ("鱼腥", "整条街都是鱼腥味，只有祁老三的铺子里多了一股煤油味，像一句没说完的话。"),
    ("第七级", "楼梯的第七级会响。这件事雾港只有三个人知道，其中一个已经死了。"),
    ("雨", "雨下了一整夜，到天亮的时候，灯塔街的石板缝里长出了一层细细的绿。"),
    ("电报", "电报只有五个字：母病危速归。等他赶到雾港，葬礼已经结束四天了。"),
    ("手", "祁老三的手很大，指节上全是旧伤。他数钱的时候，林砚秋数了他的手指。"),
    ("潮", "退潮之后，码头的木桩上露出一道新的刻痕，刻痕的高度正好是一个人的脖子。"),
]


def wide_tree():
    c = Conv("宽树：开头的十二种写法", age_hours=50)
    u = c.u(None, "给第一章写一个开头句，一两句话就够，要能立刻抓住读者。")
    ids = []
    for i, (label, text) in enumerate(OPENINGS):
        nid = c.a(u, text, label=label if i % 3 == 0 else None, starred=(label in ("第七级", "潮")),
                  model=[DS, OPUS, GEM][i % 3], provider=["DeepSeek", "Anthropic", "Google Gemini"][i % 3],
                  tokens=[420, 60, 0])
        ids.append(nid)
    c.head = ids[7]
    return c


# ---------------------------------------------------------------------------
# 雾港 · 状态测试：未回复的消息、错误、空对话
# ---------------------------------------------------------------------------

def pending_states():
    c = Conv("状态测试：错误与未回复", age_hours=70)
    u = c.u(None, "列出第四章可能的三个转折。")
    c.a(u, "", error="HTTP 401：Authentication Fails, Your api key is invalid", tokens=[0, 0, 0])
    a = c.a(u, "1. 唐婉发现特许状上的签名是林砚秋母亲的笔迹。\n"
               "2. 隔壁的「空房」里住着港务局的人。\n"
               "3. 祁老三主动交出了那封信的另一半。")
    last = c.u(a, "第二个转折展开写一下。（这条消息还没有回复，用来测试「生成回复」提示。）")
    c.head = last
    return c


def empty_conv():
    return Conv("空对话", age_hours=90)


# ---------------------------------------------------------------------------
# Generated stress conversations
# ---------------------------------------------------------------------------

PEOPLE = ["林砚秋", "唐婉", "祁老三", "港务局的人", "隔壁的租客", "码头的孩子"]
PLACES = ["灯塔街", "商会二楼", "废弃的灯塔", "三号码头", "杂货铺后间", "雾港车站"]
OBJECTS = ["那封信", "夜航特许状", "缠红线的钥匙", "被撕掉的账页", "一盏煤油灯", "半张海图"]
ACTIONS = ["沉默了很久", "把手插回口袋", "数了数窗外的汽笛", "把门关上", "看了一眼楼梯", "没有回答"]
REQUESTS = ["继续往下写。", "节奏再快一点。", "这一段加一点对白。", "写得更冷一些。", "换一个视角继续。",
            "让这一场在雾里结束。", "补一个细节。", "接着写下一场。"]


def prose(rng, sentences=4):
    out = []
    for _ in range(sentences):
        p, q, o, act = rng.choice(PEOPLE), rng.choice(PLACES), rng.choice(OBJECTS), rng.choice(ACTIONS)
        out.append(rng.choice([
            f"{p}在{q}找到了{o}，{act}。",
            f"雾从{q}那边漫过来，{p}{act}。",
            f"“{o}不在这里，”{p}说，“一直就不在。”",
            f"{p}想起{o}的时候，已经走到了{q}。",
            f"没有人提起{o}。{p}{act}。",
        ]))
    return "".join(out)


def deep_chain():
    rng = random.Random(7)
    c = Conv("压力测试：连载逐段推进（约 170 条消息）", age_hours=120)
    parent = None
    for turn in range(80):
        u = c.u(parent, rng.choice(REQUESTS) if turn else "我们按段落连载，从林砚秋离开雾港车站写起。")
        parent = c.a(u, prose(rng, rng.randint(3, 6)), cache=1500 + turn * 300)
        # Occasional side branches so the map has something to fold around.
        if turn in (12, 33, 57):
            alt = c.a(u, prose(rng, 3), summary=f"第 {turn + 1} 段的另一种写法")
            c.a(c.u(alt, "沿这个方向再写一段。"), prose(rng, 4))
    c.head = parent
    return c


def bushy_tree():
    rng = random.Random(11)
    c = Conv("压力测试：随机大树（约 400 节点）", age_hours=200)
    frontier = [c.u(None, "头脑风暴：灯塔为什么会在雾季重新亮起来？")]
    while len(c.nodes) < 400:
        user_id = rng.choice(frontier[-40:])
        reply = c.a(user_id, prose(rng, 2), starred=rng.random() < 0.03,
                    summary=("一句话分支摘要 #%d" % len(c.nodes)) if rng.random() < 0.05 else None)
        if rng.random() < 0.8:
            frontier.append(c.u(reply, rng.choice(REQUESTS)))
    c.head = c.nodes[-1]["id"] if c.nodes[-1]["role"] == "assistant" else c.nodes[-2]["id"]
    return c


# ---------------------------------------------------------------------------
# 盐与星图 — second project, shares assets with 雾港
# ---------------------------------------------------------------------------

def tide_calendar():
    c = Conv("世界观：潮汐历与无潮月", system="这是一个航海奇幻故事。", age_hours=30)
    u = c.u(None, "无潮月只有九天，海面完全静止。这九天里，沿海的人会做什么？给我几个有画面感的风俗。")
    a = c.a(u, "**封镜**：无潮月的第一天，每家把镜子翻过去扣在桌上。老人说静止的海会把人的影子吸走。\n\n"
               "**走海**：第五天正午，孩子们被允许走到海面上——海静到可以承重的说法当然是假的，"
               "但每年都有人试，每年都有人被捞上来。\n\n"
               "**抄星**：星图抄写员只在这九天工作。没有潮声干扰，他们相信星星的位置会“说真话”。"
               "唐婉就是在无潮月的第三夜，发现星图上多了一颗不该存在的星。",
            model=OPUS, provider="Anthropic", starred=True, summary="三个风俗，引出唐婉与多出来的星")
    c.a(c.u(a, "“抄星”这个很好，展开成一场戏。"), "", stop="cancelled", tokens=[0, 0, 0])
    c.head = a
    return c


# ---------------------------------------------------------------------------
# 使用指南 — the tutorial project (shipped to everyone)
# ---------------------------------------------------------------------------

def guide_start():
    c = Conv("1 · 从这里开始", age_hours=1)
    u = c.u(None, "Inkstone 是什么？我该从哪里开始？")
    a = c.guide(u,
        "Inkstone 是一个和大模型一起写小说的地方。它和普通聊天工具最大的不同是：**对话会分支，不会被覆盖**。"
        "重新生成、编辑消息、回到更早的地方接着写，原来的内容都还在，随时可以切回去。\n\n"
        "## 三层结构\n\n"
        "- **项目**：一部作品。左侧栏里每个项目下面是它的对话。\n"
        "- **对话**：和模型来回写的地方。对话之间是平级的，按章节、按人物、按试验来开都行。\n"
        "- **主稿**：每个项目一份，点左侧栏里的项目名打开。它不和模型对话，只放你在对话里反复推敲、"
        "已经想定了的段落，再加上你自己写的衔接和补充。对话是草稿纸，主稿是这部作品本身。\n\n"
        "## 开始之前\n\n"
        "1. 打开 **设置 ▸ Provider**（⌘,），添加一个服务商（Anthropic、OpenAI、DeepSeek、OpenRouter、Gemini，"
        "或者本地运行的 Ollama、LM Studio），填入 API Key。Key 只保存在本机钥匙串中。\n"
        "2. 在输入框下方选模型。每个对话可以用不同的模型。\n"
        "3. ⌘N 新建对话，⇧⌘N 新建项目，左侧栏顶部的两个按钮也一样。\n\n"
        "## 左侧栏\n\n"
        "- 点项目名打开主稿，点对话名打开对话。对话名右边的数字是它有几条分支。\n"
        "- 右键项目或对话可以「重命名…」「移到回收站」；对话还可以「移动到」别的项目。\n"
        "- 左下角是**回收站**。删掉的项目和对话先放在那里，可以「还原」，也可以「彻底删除」或「清空回收站」。\n\n"
        "这个「使用指南」项目里的对话都是预先写好的示例，可以随便点、随便改。它们打开时停在开头，方便从上往下读；"
        "你自己的对话打开时停在最新的一条。不需要了，就在左侧栏右键项目，移到回收站。")
    u2 = c.u(a, "这些示例回复是哪个模型写的？")
    c.guide(u2,
        "都不是。它们是为这份指南手写的，所以消息上没有模型名，也不计入花费。\n\n"
        "你自己的对话里，每条回复下方都会写着用的模型：\n\n"
        "- 鼠标停在**模型名**上，会浮出完整的模型名、生成参数、Token 用量和估算的价格。\n"
        "- 停在模型名后面的**小图标**上，会浮出这条回复当时用的系统提示词。\n\n"
        "按 ⌥⌘M 打开右侧的「概览」，在「汇总」里能看到整个对话和整个项目的花费。")
    c.head = c.nodes[-1]["id"]
    c.ids = {"intro": a}
    return c


def guide_branches():
    c = Conv("2 · 分支：同一个问题的几种回答", age_hours=2)
    u = c.u(None, "给第一章写一个开头句，一两句话，要能立刻抓住读者。")
    r1 = c.guide(u, "汽笛响了三声，第三声比前两声短。雾港的人都知道，这意味着有船没能进港。", label="汽笛")
    r2 = c.guide(u, "楼梯的第七级会响。这件事雾港只有三个人知道，其中一个已经死了。", label="第七级", starred=True,
                 summary="用一个只有三个人知道的细节埋下死亡")
    c.guide(u, "母亲的钥匙上缠着一根红线。林砚秋在火车上把它解开，又缠了回去。")
    q = c.u(r2, "上面这句是怎么来的？好像还有别的版本。")
    explain = c.guide(q,
        "对，开头句有三个版本，它们是同一个问题的三个回答，也就是三条**分支**。"
        "回到上一条回复，下方的 ‹ 2 / 3 › 可以在它们之间切换。\n\n"
        "产生分支的几种方式：\n\n"
        "- **重新生成**（⌘R，或回复下方的循环箭头）：同一个问题再问一次，新回答成为并排的分支。"
        "长按这个按钮，可以换一个模型来写。\n"
        "- **编辑**：改你自己发过的消息，会另起一条分支，原来的不变。"
        "这个对话的第一条消息就被编辑过一次，切过去看看。\n"
        "- **回到这里**：在更早的某条消息上选「回到这里」，从那里接着写，之后的内容保留为分支。"
        "这时输入框上方会提示你：发送的内容会开出一条新分支。\n\n"
        "给分支起个名字（「命名分支…」），或者加星标，之后更容易找到。")
    q2 = c.u(explain, "右边的结构图和分支列表怎么用？")
    tree = c.guide(q2,
        "按 ⌥⌘M 打开「概览」。\n\n"
        "## 结构\n\n"
        "整棵树画在这里，每个圆点是一条消息，蓝色的线是你现在所在的分支。\n\n"
        "- **预览**：鼠标停在圆点上，会浮出这条消息的内容。\n"
        "- **跳转**：点一下圆点就跳到那条消息。也可以先点一下结构图，再用 ↑ ↓ 走到上一条、下一条，"
        "← → 换到相邻的分支，↩ 跳过去。\n"
        "- **缩放**：拖动可以平移，触控板双指捏合可以缩放，上方也有放大、缩小按钮。"
        "取景框按钮会缩放到从开头到当前位置的整条分支。\n"
        "- **折叠**：没有分叉的一长串消息会收成一条虚线，上面的数字是收起了几条。点一下展开，「重新折叠」再收回去。\n"
        "- **右键**：跳到这里、回到这里、压缩到这里、删除这条消息。\n"
        "- **大窗口**：⌥⇧⌘M 在新窗口中打开结构，分支很多的时候更好看。\n\n"
        "## 分支\n\n"
        "列出每一条分支，可以按名字、星标和摘要查找。\n\n"
        "- 设置了辅助模型时，每条分支会自动得到一句话摘要。还没有摘要的，可以右键「生成摘要」，"
        "或者点「全部摘要」一次补齐；右键「用其他模型生成摘要」可以换一个模型来写。\n"
        "- 你改写过的消息会标上「作者改写」。\n\n"
        "## 汇总\n\n"
        "花费、各模型用量、上下文用量、压缩设置和统计。上方可以切换看「对话」还是整个「项目」。")
    u2 = c.u(None, "给第一章写一个开头句，安静一点，不要悬念。")
    c.guide(u2, "雨下了一整夜，到天亮的时候，灯塔街的石板缝里长出了一层细细的绿。", label="安静的开头")
    c.head = tree
    c.ids = {"siren": r1, "explain": explain, "tree": tree}
    return c


def guide_prompts():
    c = Conv("3 · 提示词的三层", system="（这是「本对话」一层的示例。）回答尽量简短，用列表。", age_hours=3)
    u = c.u(None, "怎么让模型一直按我想要的文风写，不用每次都重复要求？")
    a = c.guide(u,
        "把要求写进**系统提示词**。它由三层拼起来，从上到下依次是：\n\n"
        "| 层 | 在哪里改 | 对谁生效 |\n"
        "|---|---|---|\n"
        "| 基础写作规范 | 设置 ▸ 通用 | 所有对话 |\n"
        "| 项目文风 | 输入框旁的「系统提示词」按钮 | 这个项目里的所有对话 |\n"
        "| 本对话 | 同上 | 只有这个对话 |\n\n"
        "- 项目文风适合写叙事视角、时态、基调这类整部作品都要守的规矩。\n"
        "- 本对话适合写这一章、这一场的特殊要求。\n"
        "- 这个对话两层都填了示例。点「系统提示词」按钮能看到，展开「预览完整的系统提示词」能看到最终发给模型的全文。\n\n"
        "每条回复都会记下它当时用的系统提示词。鼠标停在回复下方模型名后面的小图标上就能看到，"
        "以后改了提示词，也能查到旧回复是在什么要求下写的。")
    q = c.u(a, "设置里的「基础写作规范」是什么？")
    base = c.guide(q,
        "它是三层里最底下的一层，在 **设置 ▸ 通用 ▸ 写作提示词**：\n\n"
        "- **基础写作规范**：让模型直接写正文，不寒暄、不总结、不加标题列表，用中文全角标点。不想要可以关掉。\n"
        "- **按模型调整**：针对 Claude、GPT、Gemini、DeepSeek 各自的习惯，再补充几句。\n"
        "- **规范内容 ▸ 编辑…**：打开规范全文自己改；改乱了可以「恢复默认」。")
    c.head = base
    c.ids = {"layers": a}
    return c


SERIAL = [
    ("我们按段落连载。第一段：林砚秋在雾港车站下车。",
     "最后一班车进站的时候，站台上只有一盏灯是亮的。林砚秋提着箱子下车，雾从铁轨的尽头漫过来，很快就没过了他的膝盖。"),
    ("第二段：他在车站外面叫不到车。",
     "车站外面停着两辆黄包车，车夫都缩在雨篷底下。他报了灯塔街，两个车夫对看了一眼，都说不去。"),
    ("第三段：他决定走过去。",
     "他把大衣领子竖起来，往海的方向走。越往前走，汽笛声越清楚，三声一组，第三声总是短一点。"),
    ("第四段：路上遇到一个提灯的孩子。",
     "巷口有个孩子提着一盏煤油灯，站在雾里一动不动。林砚秋走近了，孩子才说：“灯塔街往左，先生。祁老三让我等你。”"),
    ("第五段：他跟着孩子走到灯塔街口。",
     "孩子走得很快，灯光在雾里一跳一跳。到了灯塔街口，他回头看，孩子和灯都不见了，只有那座废弃的灯塔，黑黑地立在海边。"),
]


def guide_compression():
    c = Conv("4 · 长对话与压缩", age_hours=4)
    parent = None
    checkpoint = None
    for i, (ask, reply) in enumerate(SERIAL):
        u = c.u(parent, ask)
        kw = {}
        if i == 2:
            kw["contextSummary"] = ("林砚秋坐最后一班车回到雾港。车站外的车夫都不肯去灯塔街，"
                                    "他决定步行，朝着汽笛声走向海边。汽笛三声一组，第三声总是短一点。")
        parent = c.guide(u, reply, **kw)
        if i == 2:
            checkpoint = parent
    q = c.u(parent, "第三段那里写着「以上 6 条以前情提要发送给模型」，这是什么意思？")
    a = c.guide(q,
        "那是一个**压缩点**。对话越长，每次请求要发送的内容就越多，又慢又贵。"
        "压缩会把前面的内容换成一段「前情提要」：\n\n"
        "- 在结构图上右键某条消息，或者在消息的菜单里，选「压缩到这里」。"
        "模型会把从开头到这条的内容写成提要，之后的请求只发提要，加上它后面的原文。\n"
        "- 原文不会删除，对话里照常显示，只是变淡一些，下面多了一行标记。\n"
        "- 「查看提要」可以看提要的内容。模型记错的地方可以直接改；「取消压缩」恢复发送原文。\n"
        "- 概览的「汇总」里能看到上下文用了多少，也可以设置：\n"
        "  - **自动压缩**：上下文快到预算时自动压缩，保留后面一部分原文。\n"
        "  - **预算**：从 32K 到 1M，按你用的模型来选。\n"
        "  - **立即压缩**：马上把到目前为止的全部内容整理成提要，用的是当前对话的模型。\n\n"
        "这个对话第三段的提要是手写的示例。")
    c.head = a
    c.ids = {"checkpoint": checkpoint, "explain": a}
    return c


def guide_manuscript():
    c = Conv("5 · 主稿：只放想定了的内容", age_hours=5)
    u = c.u(None, "写好的段落散在不同的对话和分支里，怎么整理成一份稿子？")
    a = c.guide(u,
        "用**主稿**。每个项目一份，点左侧栏里的项目名打开。\n\n"
        "先说清楚它的分量：**主稿不是草稿箱**。真正的草稿箱是对话本身，重新生成、编辑、开分支，怎么试都不会丢。"
        "主稿只放你已经想定了的部分：这一段读过几遍，和前后接得上，你愿意让它成为这部作品的一部分，再把它放进来。\n\n"
        "## 怎么用\n\n"
        "- **定稿**：每条回复下方有「添加到主稿末尾」按钮（带加号的文本图标）。点了之后，整条回复接到主稿最后，"
        "按钮变成「已定稿」，并记下它来自哪个对话、哪个模型。之后对话怎么改，主稿里这一块都不变。\n"
        "- **自己写**：主稿工具栏的「写一段」加在末尾；每一块下方的按钮可以在它后面插一段；"
        "最上面有「在开头写一段」。衔接、过渡、标题，都可以自己写。\n"
        "- **修改**：在主稿里编辑一块会保存为新版本，定稿时的原文保留，用 ‹ › 切换。"
        "编辑器支持 ⌘B 粗体、⌘I 斜体、⌘U 下划线，⌘↩ 保存，Esc 取消。\n"
        "- **来源**：从对话定稿的块，下方写着来自哪个对话，点一下就跳回那条回复。\n"
        "- **结构**：点一块下方的星标，它就成了标题，出现在概览的「目录」里，点一下就跳过去。"
        "比如写一块「第二幕」再标上星，就是一个分幕。\n"
        "- **移除**：把这一块拿出主稿。对话里的原回复还在，想清楚之后可以再添加。\n"
        "- **里程碑**：⌘S 存一个里程碑，可以写一句备注。每一次定稿、修改、移除都记在概览的「历史」里。\n"
        "- **摘要**：设置了辅助模型时，主稿顶部的摘要会在你停手几秒后自动更新，概括这部作品写到了哪里。"
        "摘要右上角的按钮可以马上重写，也可以换一个模型来写。\n\n"
        "这个项目的主稿就是这样一块一块定下来的。点左侧栏的「使用指南」打开看看。")
    u2 = c.u(a, "能不能先把觉得还行的都加进去，以后再在主稿里慢慢挑？")
    a2 = c.guide(u2,
        "可以，但不建议这样用。\n\n"
        "- **只能接在末尾**：从对话添加的回复总是接到主稿最后，不能拖动调换顺序。"
        "随手加进去的东西越多，后面就越要靠删和补来收拾。\n"
        "- **每一步都有记录**：定稿、修改、移除都会进「历史」，摘要也会跟着重写。"
        "主稿越干净，历史和摘要就越能说明这部作品真正走到了哪里。\n"
        "- **没定的东西在对话里更好用**：那里有分支，几个版本可以并排比较，结构图上一眼看得到，也永远不会丢。\n\n"
        "一个简单的标准：**明天重读这一段，你多半不会再改它的走向**，就可以添加了。"
        "字句上的小修小补，可以留到主稿里再改，改动会存成新版本。")
    c.head = a2
    c.ids = {"manuscript": a, "weight": a2}
    return c


def guide_writing():
    c = Conv("6 · 写作时的小工具", age_hours=6)
    u = c.u(None, "写的时候，输入框和消息下面那些按钮都是做什么的？")
    a = c.guide(u,
        "## 输入框\n\n"
        "- **⌘↩ 发送**。生成的时候按 ⌘.，或者点停止按钮，可以中断。\n"
        "- **模型名**（输入框下方）：换这个对话用的 Provider 和模型，每个对话各自记住。"
        "菜单里的「管理 Provider…」直接打开设置。\n"
        "- **系统提示词**：这个对话和这个项目的要求，见第 3 个对话。\n"
        "- **思考**：支持的模型可以选思考强度，从 low 到 max，越高越深入，也越慢、越贵。"
        "思考过的回复上方会有一个「思考过程」，点开能看到模型是怎么想的。\n"
        "- **建议**：设置了辅助模型时，输入框上方会给出几条下一步可以写什么。"
        "点一条只会填进输入框，不会直接发送；↻ 换一批，× 隐藏。\n"
        "- 当前位置是一条还没有回复的消息时，输入框上方会出现「生成回复」。\n\n"
        "## 消息下面的按钮\n\n"
        "从左到右：\n\n"
        "- **‹ 1 / 3 ›**：同一个位置的几个版本，点箭头切换。\n"
        "- **复制**：复制整条消息。\n"
        "- **重新生成**（⌘R）：开出一条新分支；长按可以换模型重写。\n"
        "- **添加到主稿末尾**：只放想定了的回复，见第 5 个对话。\n"
        "- **编辑**：打开编辑器，保存后成为新分支，原消息不变。编辑器支持 ⌘B 粗体、⌘I 斜体、⌘U 下划线，"
        "⌘↩ 保存，Esc 取消，底部显示字数。\n"
        "- **回到这里**：从这条消息接着写，之后的内容保留为分支。\n"
        "- **星标**：标记重要的位置，「分支」页可以按星标查找。\n"
        "- **删除**：永久删除这一条，之后的内容接到上一条后面，其他分支不受影响。这一步不能撤销，会先问你。\n\n"
        "回复被中途停下时会标上「已停止」。旁边的「发送「接着写」」让模型从断开的地方继续；"
        "也可以自己写一句更具体的要求。")
    c.head = a
    c.ids = {"writing": a}
    return c


def guide_reading():
    c = Conv("7 · 阅读：字体、字号与审阅模式", age_hours=7)
    u = c.u(None, "怎么让回复读起来更舒服？")
    a = c.guide(u,
        "## 字体和字号\n\n"
        "在 **设置 ▸ 通用 ▸ 文字**：\n\n"
        "- **书卷字体**（默认打开）：回复用衬线体排版，中文是宋体，西文是 Tiempos（没有安装时用 New York），"
        "日文、韩文用明朝体。关掉就换成系统的无衬线体。\n"
        "- **回复字号**：只调回复正文，12 到 25。\n"
        "- **界面字号**：调其余的文字和按钮，也是 12 到 25。两个分开调，正文可以放大，界面保持紧凑。\n\n"
        "## 审阅模式\n\n"
        "⇧⌘R，或者工具栏右上角的审阅按钮。中间只留下正文，你的消息缩成很小的一行，"
        "适合写完一段之后从头连贯地读一遍。再按 ⇧⌘R 或 Esc 退出。\n\n"
        "## Markdown、表格和公式\n\n"
        "回复按 Markdown 排版：**粗体**、*斜体*、列表、引用和表格都能正常显示。\n\n"
        "| 写法 | 效果 |\n"
        "|---|---|\n"
        "| `**粗体**` | **粗体** |\n"
        "| `*斜体*` | *斜体* |\n\n"
        "数学公式用 LaTeX 写。行内用一对 `$`，比如 $E = mc^2$；单独一行用一对 `$$`：\n\n"
        "$$\n\\sum_{k=1}^{n} k = \\frac{n(n+1)}{2}\n$$\n\n"
        "公式写错、渲染不出来的时候，会直接显示原文。")
    c.head = a
    c.ids = {"reading": a}
    return c


def guide_more():
    c = Conv("8 · 设置、花费与快捷键", age_hours=8)
    u = c.u(None, "还有哪些设置？快捷键有哪些？")
    a = c.guide(u,
        "## 辅助模型\n\n"
        "**设置 ▸ 通用 ▸ 辅助模型**：选一个便宜、快的模型。它在每条回复后发几次很短的请求，下面三件事可以分别开关：\n\n"
        "- 回复后自动生成摘要（分支摘要）\n"
        "- 自动起对话标题\n"
        "- 输入框上方的建议\n\n"
        "主稿摘要也由它来写。不设置也能正常写作，只是这些都不会自动出现。\n\n"
        "## Provider\n\n"
        "**设置 ▸ Provider**：左下角的 + 选择预设来添加。「从 Provider 获取模型列表」把能用的模型拉下来，"
        "也可以手动添加；「测试连接」检查 Key 和地址是否可用；每个 Provider 有自己的默认模型。"
        "**设置 ▸ 通用 ▸ 新对话默认使用** 决定 ⌘N 新建的对话用哪个模型。\n\n"
        "## 价格\n\n"
        "**设置 ▸ 价格**：花费按公开的价格表估算。价格表每周自动更新，也可以「立即更新」，或者给某个模型手动填价格。"
        "这些都是估算，可能和实际账单有出入。\n\n"
        "## 快捷键\n\n"
        "| 快捷键 | 作用 |\n"
        "|---|---|\n"
        "| ⌘N | 新对话 |\n"
        "| ⇧⌘N | 新项目 |\n"
        "| ⌘↩ | 发送；在编辑器里是保存 |\n"
        "| ⌘. | 停止生成 |\n"
        "| ⌘R | 重新生成最后一条回复 |\n"
        "| ⇧⌘R | 审阅模式 |\n"
        "| Esc | 退出审阅模式；在编辑器里是取消 |\n"
        "| ⌥⌘M | 显示或隐藏概览 |\n"
        "| ⌥⇧⌘M | 在新窗口中打开结构 |\n"
        "| ⌘S | 在主稿里存一个里程碑 |\n"
        "| ⌘B ⌘I ⌘U | 编辑器里的粗体、斜体、下划线 |\n"
        "| ↑ ↓ ← → ↩ | 在结构图里移动和跳转 |\n"
        "| ⌘, | 设置 |\n\n"
        "想再看一遍这份指南，可以从菜单 **帮助 ▸ 添加使用指南** 重新加入。它只会追加，不会动你已有的内容。")
    c.head = a
    c.ids = {"more": a}
    return c


def guide_project():
    convs = [guide_start(), guide_branches(), guide_prompts(), guide_compression(), guide_manuscript(),
             guide_writing(), guide_reading(), guide_more()]
    start, branches, prompts, compression, manuscript, writing, reading, more = convs
    m = Manuscript(convs)
    m.write("h1", "一　开始之前", heading=True)
    m.collect("intro", start, start.ids["intro"])
    m.write("note", "（这一段是直接在主稿里写的。自己写的衔接和定稿的回复一样是正文，可以插在任何位置。）")
    m.write("h2", "二　分支与提示词", heading=True)
    m.collect("siren", branches, branches.ids["siren"])
    m.collect("branches", branches, branches.ids["explain"])
    m.remove("siren")
    m.collect("tree", branches, branches.ids["tree"])
    m.collect("layers", prompts, prompts.ids["layers"])
    m.edit("layers",
           "系统提示词分三层：设置里的**基础写作规范**对所有对话生效；**项目文风**对一个项目里的所有对话生效；"
           "**本对话**只对当前对话生效。后两层都在输入框旁的「系统提示词」按钮里改。\n\n"
           "（这一块在主稿里改写过：它有两个版本，用下方的 ‹ › 切回定稿时的原文。）")
    m.collect("compression", compression, compression.ids["explain"])
    m.write("h3", "三　主稿", heading=True)
    m.collect("manuscript", manuscript, manuscript.ids["manuscript"])
    m.collect("weight", manuscript, manuscript.ids["weight"])
    m.write("h4", "四　写作、阅读与设置", heading=True)
    m.collect("writing", writing, writing.ids["writing"])
    m.collect("reading", reading, reading.ids["reading"])
    m.collect("more", more, more.ids["more"])
    m.milestone("使用指南第一版")
    m.summary = ("这份主稿是 Inkstone 的使用指南，由八个示例对话里定下来的回复和改写组成。"
                 "开始之前：介绍项目、对话、主稿三层结构，左侧栏和回收站，以及添加 Provider 和 API Key 的方法。"
                 "分支与提示词：讲分支如何产生，结构图、分支列表和汇总怎么用，系统提示词的三层，以及长对话的压缩。"
                 "主稿：强调主稿只放想定了的内容，说明定稿、撰写、版本、来源、结构标识、移除、里程碑和摘要。"
                 "写作、阅读与设置：输入框和消息按钮，书卷字体、字号、审阅模式和公式，辅助模型、Provider、价格和全部快捷键。")
    return project("使用指南", convs, tutorial=True, read_from_top=True,
                   style="（这是「项目文风」一层的示例。）面向第一次使用 Inkstone 的作者，说明要具体，指出按钮在哪里。",
                   manuscript=m)


# ---------------------------------------------------------------------------
# 示例：雾港 — a story project with a manuscript (shipped to everyone)
# ---------------------------------------------------------------------------

def chapter_one():
    c = Conv("第一章：雨夜", age_hours=30)
    u1 = c.u(None, "第一章开头：林砚秋坐最后一班车回到雾港。车站里的一个场景，400 字左右。")
    a1 = c.a(u1, "汽笛响了三声，第三声比前两声短。雾港的人都知道，这意味着有船没能进港。\n\n"
                 "林砚秋在车站的长椅上坐到最后一班车开走。候车室里只剩一个扫地的老人，扫帚从他脚边绕过去，"
                 "又绕回来，像是在确认他还在。\n\n"
                 "“等人？”老人问。\n\n“不等。”\n\n"
                 "老人没有再问。林砚秋把手插进大衣口袋，指尖碰到那封信。信封的边角已经磨圆了，但封口还是好的。"
                 "三年里他无数次想把它拆开，每一次都只是把它换到另一只口袋里。\n\n"
                 "钟敲了十一下。他站起来，提起箱子。箱子很轻，里面除了两件换洗衣服，只有一张母亲年轻时的照片。",
             model=OPUS, provider="Anthropic", summary="车站长椅、扫地老人、没拆的信")
    u2 = c.u(a1, "接着写他走出车站，第一次看见灯塔街。")
    a2 = c.a(u2, "车站外面没有车。雾从海上走进城里，走得很慢，先吃掉码头，再吃掉灯塔街，"
                 "最后吃掉十七号门口那盏灯。\n\n"
                 "林砚秋站在街口。废弃的灯塔立在海边，铁锈从塔顶一路流到地面，像一道干掉的泪痕。"
                 "他记得小时候母亲说过，灯塔灭的那天，雾港就开始有雾季了。他那时候不信，现在也不信。\n\n"
                 "他往前走了一步，又停下。整条街都是鱼腥味，只有一个地方多了一股煤油味。")
    c.head = a2
    c.ids = {"station": a1, "street": a2}
    return c


def harbor_project():
    one, three, bio, wide = chapter_one(), chapter_three(), markdown_bio(), wide_tree()
    bio.title = "人物小传：唐婉"
    convs = [c.sample() for c in (one, three, bio, wide)]
    m = Manuscript(convs)
    m.write("act1", "第一幕　雨夜", heading=True)
    m.collect("station", one, one.ids["station"])
    m.collect("street", one, one.ids["street"])
    m.write("bridge", "那天夜里他没有去旅馆。他在街口站了很久，等雾把废弃的灯塔整个吃掉，才往十七号走。")
    m.write("act2", "第二幕　灯塔街十七号", heading=True)
    m.collect("accent", three, three.ids["accent"])
    m.edit("accent", three_edit())
    m.collect("upstairs", three, three.ids["upstairs"])
    m.milestone("第一幕定稿")
    m.summary = ("林砚秋在母亲去世三年后，坐最后一班车回到被海雾笼罩的雾港。他口袋里装着一封始终没有拆开的信，"
                 "在车站坐到深夜，又独自走到灯塔街。第二幕里，房东祁老三以过重的渔民口音、后颈的新疤和钥匙上母亲习惯缠的红线"
                 "让他隐约不安；他上楼走到母亲的房门前，听见本该空着的隔壁有人挪动椅子，双方隔着一层木板对峙。")
    return project("示例：雾港", convs, tutorial=True,
                   assets=["lin", "qi", "tang", "harbor", "no17", "tax", "style-cold"],
                   style="第三人称限知视角，过去时。冷峻白描：少用形容词，不写心理独白，对白不加提示语。",
                   manuscript=m)


def three_edit():
    return ("雨把灯塔街泡软了。林砚秋拖着箱子走到十七号门口，杂货铺的灯还亮着，玻璃上全是水汽。\n\n"
            "他敲了两下。里面先是咂嘴的声音，然后门开了。\n\n"
            "“林家的。”祁老三说。他的口音比三年前更重，尾音往下沉，“雨大，进来。”\n\n"
            "铺子里有一股鱼腥和煤油混在一起的味道。祁老三弯腰去够柜台下面的钥匙，林砚秋看见他后颈上有一道新结的疤。\n\n"
            "钥匙上缠着一根红线，是他母亲的习惯。\n\n"
            "“谁缠的？”\n\n"
            "祁老三咂了一下嘴。“一直就缠着。”")


# ---------------------------------------------------------------------------
# Test-only content (debug builds)
# ---------------------------------------------------------------------------

def render_test():
    c = Conv("渲染测试：Markdown、表格与公式", age_hours=40)
    u = c.u(None, "把潮汐历整理成一张表，再写出潮高的估算公式。")
    a = c.a(u, "## 潮汐历（节选）\n\n"
               "| 潮月 | 最大潮高 | 备注 |\n"
               "|:---|---:|:---:|\n"
               "| 一月·白潮 | 4.2 米 | 开港 |\n"
               "| 七月·赤潮 | 6.8 米 | 全年最高 |\n"
               "| 十三月·无潮 | 0 米 | 禁航九天 |\n\n"
               "潮高近似为两个分潮的叠加，行内写作 $h(t) = A_1\\cos(\\omega_1 t) + A_2\\cos(\\omega_2 t)$，"
               "单独成行：\n\n"
               "$$\nh_{\\max} \\approx A_1 + A_2 = \\sum_{i=1}^{2} A_i\n$$\n\n"
               "```\n代码块：潮高 = 月相系数 × 基准潮高\n```\n\n"
               "> 引用：无潮月里，星星的位置会说真话。",
            model=GEM, provider="Google Gemini", tokens=[700, 380, 0])
    c.head = a
    c.ids = {"table": a}
    return c


def test_projects():
    pending, empty, deep, render = pending_states(), empty_conv(), deep_chain(), render_test()
    m = Manuscript([pending, empty, deep, render])
    m.write("h", "渲染", heading=True)
    m.collect("table", render, render.ids["table"])
    edge = project("测试：边界情况", [pending, empty, deep, render], assets=["lin"], manuscript=m)
    salt = project("测试：盐与星图", [tide_calendar(), bushy_tree()], assets=["tang", "tide", "style-cold"])
    blank = project("测试：空项目", [])
    return [edge, salt, blank]


def main():
    data = {"assets": ASSETS, "projects": [guide_project(), harbor_project(), *test_projects()]}
    used = {key for p in data["projects"] for key in p["assets"]}
    assert used <= {a["key"] for a in ASSETS}, used
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")

    for p in data["projects"]:
        steps = len((p["manuscript"] or {}).get("steps", []))
        print(f"{p['name']}{'（教程）' if p['tutorial'] else ''}  主稿步骤 {steps}")
        for c in p["conversations"]:
            print(f"  {len(c['nodes']):4d}  {c['title']}")
    print(f"wrote {OUT} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
