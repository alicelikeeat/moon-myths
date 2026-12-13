"""《论语》概念星图：全书 18 个核心概念的固定位置、两两在同一章出现的次数，以及每章涉及哪些概念。

    python3 tools/concepts/build.py

按原文用字打标签，去掉几类明显不是这个概念的用法：
- “天”不算“天下”“天子”；
- “道”不算集注训为“治”“言”“引”的那几章（如“道千乘之國”）；
- “弟”“言”太多义，不收。
输出 concepts/lunyu-zh.json，按段落指纹索引。
"""
import hashlib, itertools, json, os, re, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# 名称、白话一句、在星图上的位置（0–1，仁居中，内圈是德目，外圈是人、学与政）
CONCEPTS = [
    ("仁", "爱人，人之所以为人", 0.50, 0.48),
    ("禮", "规矩与分寸", 0.30, 0.34),
    ("義", "该做的事", 0.70, 0.34),
    ("知", "明白事理", 0.24, 0.58),
    ("信", "说话算数", 0.76, 0.58),
    ("孝", "敬爱父母", 0.40, 0.72),
    ("德", "修养在身上的样子", 0.60, 0.72),
    ("君子", "孔子心中的好人", 0.50, 0.12),
    ("小人", "只顾自己的人", 0.84, 0.16),
    ("學", "学习并且去做", 0.16, 0.16),
    ("道", "该走的路", 0.08, 0.40),
    ("政", "治理", 0.92, 0.40),
    ("天", "天意与天道", 0.10, 0.70),
    ("命", "天命与命运", 0.22, 0.88),
    ("忠", "尽心为人", 0.90, 0.70),
    ("敬", "恭敬认真", 0.78, 0.88),
    ("樂", "音乐与快乐", 0.50, 0.92),
    ("勇", "敢于去做", 0.64, 0.20),
]

def fingerprint(t):
    t = "".join(c for c in t if not (c in "\t\n\x0b\x0c\r\x85  " or unicodedata.category(c) == "Zs"))
    return hashlib.sha256(t.encode()).hexdigest()[:16]

paras = [p for s in json.load(open(os.path.join(ROOT, "texts", "lunyu-zh.json")))["sections"] for p in s["paragraphs"]]
com = json.load(open(os.path.join(ROOT, "comments", "lunyu-zh.json")))["sources"][0]["items"]

def has(name, i, p):
    if name == "天":
        return "天" in re.sub("天下|天子", "", p)
    if name == "道":
        c = com.get(str(i), "")
        if re.search(r"道[，,]?(治|言|引)也", c):
            return "道" in p.replace("道", "", 1)   # 训为“治/言/引”的那个“道”不算，同章别处的“道”仍算
        return "道" in p
    return name in p

items, count = {}, {c[0]: 0 for c in CONCEPTS}
pairs = {}
for i, p in enumerate(paras):
    tags = [c[0] for c in CONCEPTS if has(c[0], i, p)]
    if not tags:
        continue
    items[fingerprint(p)] = tags
    for t in tags:
        count[t] += 1
    for a, b in itertools.combinations(tags, 2):
        pairs[(a, b)] = pairs.get((a, b), 0) + 1

ids = [c[0] for c in CONCEPTS]
edges = sorted(([a, b, n] for (a, b), n in pairs.items() if n >= 3), key=lambda e: -e[2])
out = {
    "textId": "lunyu-zh",
    "concepts": [{"id": n, "note": note, "x": x, "y": y, "n": count[n]} for n, note, x, y in CONCEPTS],
    "edges": edges,
    "items": items,
}
json.dump(out, open(os.path.join(ROOT, "concepts", "lunyu-zh.json"), "w"), ensure_ascii=False, separators=(",", ":"))
print(f"lunyu-zh: {len(items)} / {len(paras)} 章有概念，{len(edges)} 条常见连线")
print(" ".join(f"{n}{count[n]}" for n in ids))
