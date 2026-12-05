"""至高馆索引：把全书至高段落按“部 → 章”组织好，供 App 的至高馆直接浏览。
输出 anims/<text>.hall.json：
  parts: [{title, en, icon, chapters: [{title, en, from, to}]}]
  items: [{p, s, t, f}]   p=段号  s=动画在 anims 文件里的序号  t=标题  f=公式
"""
import json, os, re, sys
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")

KANT = [
  ("序言", "Prefaces", "text.quote", [
    ("第一版序言", "Preface A · 1781", 78, 97), ("第二版序言", "Preface B · 1787", 98, 128)]),
  ("导论", "Introduction", "door.left.hand.open", [
    ("纯粹知识与经验知识", "Pure and empirical knowledge", 129, 141),
    ("分析判断与综合判断", "Analytic and synthetic judgements", 142, 154),
    ("纯粹理性的总课题", "The general problem of pure reason", 155, 167)]),
  ("先验感性论", "Transcendental Aesthetic", "eye", [
    ("空间", "Space", 168, 189), ("时间", "Time", 190, 205), ("总说明与结论", "General remarks", 206, 221)]),
  ("先验分析论", "Transcendental Analytic", "square.grid.3x3", [
    ("先验逻辑导言", "Introduction to logic", 222, 241),
    ("判断表与范畴表", "Clue to the categories", 242, 293),
    ("范畴的先验演绎", "Transcendental deduction", 294, 357),
    ("图型法与原理体系", "Schematism and principles", 358, 413),
    ("直观公理与知觉预测", "Axioms and anticipations", 414, 440),
    ("经验的类比", "Analogies of experience", 441, 508),
    ("经验思维的公设", "Postulates", 509, 541),
    ("现象与本体", "Phenomena and noumena", 542, 561),
    ("反思概念的歧义", "Amphiboly", 562, 602)]),
  ("先验辩证论", "Transcendental Dialectic", "arrow.left.arrow.right", [
    ("先验假象与理念", "Illusion and ideas", 603, 665),
    ("纯粹理性的谬误推理", "Paralogisms", 666, 717),
    ("宇宙论理念的体系", "Cosmological ideas", 718, 741),
    ("四个二律背反", "The four antinomies", 742, 823),
    ("理性的利益与解决的钥匙", "Interest of reason", 824, 873),
    ("批判的解决：自由与自然", "Critical solution", 874, 965),
    ("纯粹理性的理想", "The ideal", 966, 1044),
    ("自然神学与神学批判", "Physico-theology", 1045, 1078),
    ("附录：理念的调节性使用", "Regulative use of ideas", 1079, 1143)]),
  ("先验方法论", "Doctrine of Method", "building.columns", [
    ("纯粹理性的训练", "Discipline", 1144, 1243),
    ("纯粹理性的法规", "Canon", 1244, 1301),
    ("纯粹理性的建筑术", "Architectonic", 1302, 1329),
    ("纯粹理性的历史", "History", 1330, 1338)]),
]
PIAN = [("学而", "Xue Er"), ("为政", "Wei Zheng"), ("八佾", "Ba Yi"), ("里仁", "Li Ren"), ("公冶长", "Gongye Chang"),
        ("雍也", "Yong Ye"), ("述而", "Shu Er"), ("泰伯", "Tai Bo"), ("子罕", "Zi Han"), ("乡党", "Xiang Dang"),
        ("先进", "Xian Jin"), ("颜渊", "Yan Yuan"), ("子路", "Zi Lu"), ("宪问", "Xian Wen"), ("卫灵公", "Wei Ling Gong"),
        ("季氏", "Ji Shi"), ("阳货", "Yang Huo"), ("微子", "Wei Zi"), ("子张", "Zi Zhang"), ("尧曰", "Yao Yue")]
NUM = "一二三四五六七八九十"
def cn(i): return NUM[i - 1] if i <= 10 else ("十" + (NUM[i - 11] if i > 10 and i != 20 else "")) if i < 20 else "二十"

def lunyu_parts():
    text = json.load(open(os.path.join(ROOT, "texts", "lunyu-zh.json")))
    rng, n = [], 0
    for sec in text["sections"]:
        rng.append((n, n + len(sec["paragraphs"]) - 1)); n += len(sec["paragraphs"])
    ch = [(f"{z}第{cn(i + 1)}", f"{e} · Book {i + 1}", a, b) for i, ((z, e), (a, b)) in enumerate(zip(PIAN, rng))]
    return [("上论", "Upper Analects · Books 1–10", "scroll", ch[:10]),
            ("下论", "Lower Analects · Books 11–20", "books.vertical", ch[10:])]

def g(a, b): return (f"第{a}–{b}章", f"Chapters {a}–{b}", a, b)
DDJ = [("道经", "Dao Jing · 1–37", "circle.dotted", [g(1, 9), g(10, 18), g(19, 27), g(28, 37)]),
       ("德经", "De Jing · 38–81", "drop", [g(38, 46), g(47, 55), g(56, 64), g(65, 73), g(74, 81)])]

BOOKS = {"kant-cpr-en": ("kant-cpr", KANT), "lunyu-zh": ("lunyu", None), "daodejing-zh": ("daodejing", DDJ)}

def norm(s): return re.sub(r"\s+", " ", s)

def build(tid):
    book, parts = BOOKS[tid]
    if parts is None: parts = lunyu_parts()
    text = json.load(open(os.path.join(ROOT, "texts", f"{tid}.json")))
    paras = [norm(p) for s in text["sections"] for p in s["paragraphs"]]
    anim = json.load(open(os.path.join(ROOT, "anims", f"{tid}.json")))
    items, seen = [], set()
    for si, sc in enumerate(anim["scenes"]):
        if sc.get("tier") != "supreme": continue
        a = norm(sc["anchor"])
        p = next((i for i, t in enumerate(paras) if a in t), None)
        if p is None or p in seen: continue
        seen.add(p)
        items.append({"p": p, "s": si, "t": sc["title"], "f": sc.get("formula", "")})
    items.sort(key=lambda x: x["p"])
    out = {"book": book, "text": tid, "total": len(paras), "parts": [
        {"title": t, "en": en, "icon": ic,
         "chapters": [{"title": ct, "en": ce, "from": a, "to": b} for ct, ce, a, b in chs]}
        for t, en, ic, chs in parts], "items": items}
    if tid == "daodejing-zh": out["total"] = 81
    covered = sum(1 for it in items if any(c[2] <= it["p"] <= c[3] for _, _, _, chs in parts for c in chs))
    json.dump(out, open(os.path.join(ROOT, "anims", f"{tid}.hall.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"{tid}: {len(items)} 段至高，{covered} 段已归入章节")

for t in (sys.argv[1:] or BOOKS): build(t)
