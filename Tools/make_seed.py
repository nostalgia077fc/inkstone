#!/usr/bin/env python3
"""Generates Inkstone/DebugSeed/SeedData.json — test content for the Debug ▸ 载入测试数据 menu.

All story content is original (the 雾港 mystery and the 盐与星图 voyage are made up for testing).
Hand-written conversations exercise specific features; generated ones stress the tree and the map.

Run:  python3 -I Tools/make_seed.py
"""
import json
import pathlib
import random

OUT = pathlib.Path(__file__).resolve().parent.parent / "Inkstone" / "DebugSeed" / "SeedData.json"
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
        for key in ("thinking", "model", "provider", "label", "summary", "error", "stop"):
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

    def json(self):
        return {"title": self.title, "systemPrompt": self.system, "effort": self.effort,
                "ageHours": self.age_hours, "head": self.head, "nodes": self.nodes}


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


MANUSCRIPTS = {
    "雾港/01-雨夜.md": "# 第一章　雨夜\n\n"
                      "汽笛响了三声，第三声比前两声短。雾港的人都知道，这意味着有船没能进港。\n\n"
                      "林砚秋在车站的长椅上坐到最后一班车开走。他口袋里有一封信，信封的边角已经磨圆了，但封口还是好的。\n",
    "雾港/02-灯塔街.md": "# 第二章　灯塔街\n\n"
                        "灯塔街是最靠近码头的一条街。街口的灯塔已经废弃了二十年，铁锈从塔顶一路流到地面，像一道干掉的泪痕。\n\n"
                        "（本章仍是草稿，来自对话「第三章：房东登场」的分支「渔民口音」。）\n",
}


def main():
    data = {
        "assets": ASSETS,
        "projects": [
            {"name": "雾港", "assets": ["lin", "qi", "tang", "harbor", "no17", "tax", "style-cold"],
             "conversations": [c.json() for c in (chapter_three(), markdown_bio(), wide_tree(),
                                                  pending_states(), empty_conv(), deep_chain())]},
            {"name": "盐与星图", "assets": ["tang", "tide", "style-cold"],
             "conversations": [c.json() for c in (tide_calendar(), bushy_tree())]},
            {"name": "空项目", "assets": [], "conversations": []},
        ],
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")

    manuscript_root = OUT.parent.parent.parent / "TestData" / "Manuscript"
    for rel, text in MANUSCRIPTS.items():
        path = manuscript_root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    counts = [(p["name"], [(c["title"], len(c["nodes"])) for c in p["conversations"]]) for p in data["projects"]]
    for name, convs in counts:
        print(name)
        for title, n in convs:
            print(f"  {n:4d}  {title}")
    print(f"wrote {OUT} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
