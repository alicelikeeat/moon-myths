"""把各书的白话稿合成 plain/<文本id>.json，按段落指纹索引（与讨论用的指纹同一算法，重新分章也不会错位）。

    python3 tools/plain/build.py
"""
import glob, hashlib, importlib.util, json, os, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BOOKS = {  # 白话稿文件前缀 → (文本 id, 说明)
    "lunyu": ("lunyu-zh", "Pure 白话版：逐章译成现代汉语，并附一句话要点。"),
}

def fingerprint(t):
    t = "".join(c for c in t if not (c in "\t\n\x0b\x0c\r\x85  " or unicodedata.category(c) == "Zs"))
    return hashlib.sha256(t.encode()).hexdigest()[:16]

os.makedirs(os.path.join(ROOT, "plain"), exist_ok=True)
for prefix, (tid, note) in BOOKS.items():
    paras = [p for s in json.load(open(os.path.join(ROOT, "texts", f"{tid}.json")))["sections"] for p in s["paragraphs"]]
    items = {}
    for f in sorted(glob.glob(os.path.join(ROOT, "tools", "plain", f"{prefix}_*.py"))):
        spec = importlib.util.spec_from_file_location(os.path.basename(f)[:-3], f)
        m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
        for i, t, s in m.B:
            assert 0 <= i < len(paras), (f, i)
            fp = fingerprint(paras[i])
            assert fp not in items or items[fp]["i"] == i, (f, i, "重复段落")
            items[fp] = {"i": i, "t": t, "s": s}
    out = {"textId": tid, "title": "白话", "note": note, "count": len(items), "total": len(paras), "items": items}
    json.dump(out, open(os.path.join(ROOT, "plain", f"{tid}.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"{tid}: {len(items)} / {len(paras)}")

# —— 《纯粹理性批判》白话导读（AI 解读）：按英译段号写，德文按对齐表换算 ——
spec = importlib.util.spec_from_file_location("kant_guide", os.path.join(ROOT, "tools", "plain", "kant_guide.py"))
kg = importlib.util.module_from_spec(spec); spec.loader.exec_module(kg)
amap = json.load(open(os.path.join(ROOT, "tools", "align", "kant-en-de.json")))
note = "Pure 白话导读（AI 解读）：每段一小段讲解和一句话要点，不是译文，以原文为准。目前覆盖两版序言、导论和先验感性论。"
for lang in ("en", "de"):
    tid = f"kant-cpr-{lang}"
    paras = [p for s in json.load(open(os.path.join(ROOT, "texts", f"{tid}.json")))["sections"] for p in s["paragraphs"]]
    groups = {}
    for e in sorted(kg.G):
        k = e if lang == "en" else amap[e]
        if k is not None: groups.setdefault(k, []).append(e)
    items = {}
    for k, es in groups.items():
        t = "\n\n".join(kg.G[e][0] for e in es)
        s = " ".join(kg.G[e][1] for e in es) if len(es) <= 2 else kg.G[max(es, key=lambda e: len(kg.G[e][0]))][1]
        items[fingerprint(paras[k])] = {"i": k, "t": t, "s": s}
    out = {"textId": tid, "title": "白话导读", "label": "AI 解读", "note": note, "count": len(items), "total": len(paras), "items": items}
    json.dump(out, open(os.path.join(ROOT, "plain", f"{tid}.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"{tid}: {len(items)} / {len(paras)}")

# —— 弗洛伊德两本书的白话导读（AI 解读）：取至高动画里逐拍写好的讲解 ——
import sys
sys.path.insert(0, os.path.join(ROOT, "tools")); sys.path.insert(0, os.path.join(ROOT, "tools", "anims"))
from freud_supreme import DREAMS, LECTURES
def _sent(h):
    h = h.strip()
    return h if h[-1:] in "。？！”…" else h + "。"
for tid, scenes, cover in (("freud-dreams-en", DREAMS, "第二章和第七章"), ("freud-lectures-en", LECTURES, "第二至第四讲")):
    paras = [p for s in json.load(open(os.path.join(ROOT, "texts", f"{tid}.json")))["sections"] for p in s["paragraphs"]]
    items = {}
    for sc in scenes:
        i = sc["en"]
        items[fingerprint(paras[i])] = {"i": i, "t": "".join(_sent(b["headline"]) for b in sc["beats"]), "s": sc["title"]}
    note = f"Pure 白话导读（AI 解读）：每段一小段讲解和一句话要点，不是译文，以原文为准。目前覆盖{cover}。"
    out = {"textId": tid, "title": "白话导读", "label": "AI 解读", "note": note, "count": len(items), "total": len(paras), "items": items}
    json.dump(out, open(os.path.join(ROOT, "plain", f"{tid}.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"{tid}: {len(items)} / {len(paras)}")
