"""《纯粹理性批判》概念星图：20 个核心概念的固定位置、两两在同一段出现的次数，以及每段涉及哪些概念。

    python3 tools/concepts/kant.py

德文原文（kant-cpr-de）和 Meiklejohn 英译（kant-cpr-en）各出一份，概念相同、位置相同，
各自按原文用词打标签。概念名用通行的中文译名（李秋零、邓晓芒），note 是一句白话，
term 是这个版本里的原词，点开概念时显示。

星图的排法跟着书的结构走：
- 顶上一行是全书的问题“先天综合判断如何可能”：先天 · 先验 · 综合；
- 左列感性（先验感性论）：感性、空间、时间、直观；
- 中列知性（先验分析论）：知性、范畴、统觉、图型，往下落到经验；
- 右列理性（先验辩证论）：理性、理念、幻相、二律背反、自由；
- 底下是认识的边界：现象 | 物自体。
图型放在直观和范畴之间，因为它就是两者的中介。

去掉几类明显不是这个概念的用法：
- 英译“time”不算“at the same time”“for the time”之类；
- 英译“reason”不算“for this reason”“the reason why”之类；
- 英译“transcendental”不含“transcendent”（超验），德文同理；
- 德文“Schein”只算名词（不算 scheinen“看起来”）。
输出 concepts/kant-cpr-de.json、concepts/kant-cpr-en.json，按段落指纹索引。
"""
import hashlib, itertools, math, json, os, re, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# 名称、白话一句、位置（0–1）、德文词、英译词、德文匹配、英译匹配
CONCEPTS = [
    ("先天", "不靠经验、先于经验就有的", 0.30, 0.08, "a priori", "a priori",
     r"a\s+priori", r"a\s+priori"),
    ("先验", "研究知识怎样能先天地成立", 0.50, 0.08, "transzendental", "transcendental",
     r"[Tt]ranss?zendental", r"\btranscendental"),
    ("综合", "把不同的表象连成一个；谓词超出主词", 0.70, 0.08, "Synthesis / synthetisch", "synthesis / synthetical",
     r"[Ss]ynthe(sis|tisch)", r"\bsynthe(sis|ses|tic|tical|tically|size|sized)\b"),

    ("感性", "被对象刺激、接受表象的能力", 0.15, 0.30, "Sinnlichkeit", "sensibility",
     r"Sinnlichkeit", r"\bsensibility"),
    ("空间", "外感官的直观形式", 0.06, 0.48, "Raum", "space",
     r"\bR[aä]um(e|es|en|s)?\b|\bräumlich", r"\bspaces?\b"),
    ("时间", "内感官的直观形式", 0.24, 0.48, "Zeit", "time",
     r"\bZeit(en|folge|reihe|bestimmung)?\b", r"\btimes?\b"),
    ("直观", "直接关联对象的表象", 0.15, 0.66, "Anschauung", "intuition",
     r"Anschauung", r"\bintuitions?\b"),

    ("知性", "用概念思维、下判断的能力", 0.50, 0.30, "Verstand", "understanding",
     r"\bVerstand(es|e)?\b|\bVerstandes", r"\bunderstanding\b"),
    ("范畴", "知性的十二个纯粹概念", 0.42, 0.46, "Kategorie", "category",
     r"Kategorie", r"\bcategor(y|ies)\b"),
    ("统觉", "“我思”必须能伴随我的一切表象", 0.60, 0.46, "Apperzeption", "apperception",
     r"Apperzeption", r"\bapperception"),
    ("图型", "让范畴用得到直观上的时间规定", 0.33, 0.63, "Schema / Schematismus", "schema / schematism",
     r"\bSchema(ta|tismus|s)?\b", r"\bschema(ta|tism|s)?\b"),
    ("经验", "直观加上概念得到的知识", 0.50, 0.78, "Erfahrung", "experience",
     r"Erfahrung", r"\bexperiences?\b"),

    ("理性", "追求无条件者的推理能力", 0.85, 0.30, "Vernunft", "reason",
     r"Vernunft", r"\breason\b"),
    ("理念", "理性的概念，经验里找不到对象", 0.75, 0.46, "Idee", "idea",
     r"\bIdee(n)?\b", r"\bideas?\b"),
    ("幻相", "理性越界时自然产生的错觉", 0.94, 0.46, "Schein / Dialektik", "illusion / dialectic",
     r"\bSchein(s|e)?\b|Dialekti", r"\billusions?\b|\billusory\b|\bdialectic"),
    ("二律背反", "正题反题都能证明的矛盾", 0.82, 0.64, "Antinomie", "antinomy",
     r"Antinomie", r"\bantinom"),
    ("自由", "不受自然因果决定、自己开始一个序列", 0.93, 0.80, "Freiheit", "freedom",
     r"Freiheit", r"\bfreedom\b"),

    ("现象", "在直观里显现给我们的对象", 0.28, 0.92, "Erscheinung", "phenomenon",
     r"Erscheinung|Phänomen", r"\bphenomen(on|a|al)\b|\bappearances?\b"),
    ("物自体", "不依赖我们的认识的物本身，不可知", 0.72, 0.92, "Ding an sich / Noumenon", "thing in itself / noumenon",
     r"\bDinge?(s|n)?\s+an\s+(sich|ihm|ihnen)|Noumen", r"\bthings?\s+in\s+(itself|themselves)|\bnoumen"),
]

# 英译里不算的固定说法
EN_DROP = {
    "时间": r"\b(at|for)\s+(the\s+)?same\s+time|\bfor\s+(the|a|some)\s+time\b|\bat\s+(a|one|any|that|this|the\s+present)\s+time\b|\bin\s+(due\s+)?time\b|\bmany\s+times\b|\bsome\s*times?\b|\bat\s+times\b",
    "理性": r"\b(for|by)\s+(this|that|the\s+same|which|no|good|what)\s+reason\b|\bthe\s+reason\s+(why|that|of\s+this|for)\b|\bby\s+reason\s+of\b|\bwith\s+(good\s+)?reason\b|\breason\s+to\b|\bno\s+reason\b",
}
DE_DROP = {}
MAX = 6
ORDER = [c[0] for c in CONCEPTS]


def fingerprint(t):
    t = "".join(c for c in t if not (c in "\t\n\x0b\x0c\r\x85  " or unicodedata.category(c) == "Zs"))
    return hashlib.sha256(t.encode()).hexdigest()[:16]


def build(lang):
    paras = [p for s in json.load(open(os.path.join(ROOT, "texts", f"kant-cpr-{lang}.json")))["sections"] for p in s["paragraphs"]]
    drop = EN_DROP if lang == "en" else DE_DROP
    flags = re.I if lang == "en" else 0

    def hits(c, p):
        name, pat = c[0], (c[7] if lang == "en" else c[6])
        if name in drop:
            p = re.sub(drop[name], " ", p, flags=flags)
        return len(re.findall(pat, p, flags))

    # 全书出现的段数，用来在一段里给概念排先后：这段里提得多、全书又少见（更专门）的在前（tf·idf）
    raw = [{c[0]: hits(c, p) for c in CONCEPTS} for p in paras]
    book = {c[0]: sum(1 for r in raw if r[c[0]]) for c in CONCEPTS}

    items, count, pairs = {}, {c[0]: 0 for c in CONCEPTS}, {}
    for p, r in zip(paras, raw):
        if len(p) < 40:      # 标题、目录行
            continue
        # 一段最多点亮 MAX 个：长段落几乎什么都提到，全亮就看不出这段讲什么
        tags = sorted((n for n, k in r.items() if k), key=lambda n: -r[n] * math.log(len(paras) / book[n]))[:MAX]
        if not tags:
            continue
        items[fingerprint(p)] = tags
        for t in tags:
            count[t] += 1
        for a, b in itertools.combinations(sorted(tags, key=ORDER.index), 2):
            pairs[(a, b)] = pairs.get((a, b), 0) + 1

    # 常见连线：同一段一起出现的次数排前 40 的
    edges = sorted(([a, b, n] for (a, b), n in pairs.items() if n >= 8), key=lambda e: -e[2])[:40]
    tid = f"kant-cpr-{lang}"
    out = {
        "textId": tid,
        "unit": "段",
        "concepts": [{"id": c[0], "note": c[1], "x": c[2], "y": c[3], "n": count[c[0]],
                      "term": c[4] if lang == "de" else c[5]} for c in CONCEPTS],
        "edges": edges,
        "items": items,
    }
    json.dump(out, open(os.path.join(ROOT, "concepts", f"{tid}.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"{tid}: {len(items)} / {len(paras)} 段有概念，{len(edges)} 条常见连线")
    print("  " + " ".join(f"{c[0]}{count[c[0]]}" for c in CONCEPTS))
    sizes = {}
    for v in items.values():
        sizes[len(v)] = sizes.get(len(v), 0) + 1
    print("  每段概念数:", dict(sorted(sizes.items())))


for lang in ("de", "en"):
    build(lang)
