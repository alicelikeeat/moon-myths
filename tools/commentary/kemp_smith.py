"""Norman Kemp Smith, A Commentary to Kant's 'Critique of Pure Reason'（London: Macmillan, 1918；美国公有领域）
多伦多大学藏本扫描 PDF（Internet Archive: commentarytokant00smituoft）的 OCR 文字层 → 清洗成段落 → 逐段对齐到 Meiklejohn 英译。

用法：python3 kemp_smith.py extract <pdf>   # 写 tools/commentary/kemp-smith-1918.json
      python3 kemp_smith.py align            # 写 comments/kant-cpr-en.json、comments/kant-cpr-de.json
"""
import json, math, os, re, subprocess, sys
from collections import Counter
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KS = f"{ROOT}/tools/commentary/kemp-smith-1918.json"
NAME = "Kemp Smith《纯粹理性批判评注》1918"
ZH_NAME = "评注要点（AI 解读）"
ZH_NOTE = "由 AI 概括下方 Kemp Smith 评注摘录的要点，不是 Kemp Smith 原话，以评注原文为准。目前覆盖两版序言、导论和先验感性论。"

JUNK = re.compile(r"^[\s:：;；.,，、页·•'\"“”()\[\]|_\-—~^*]*$")

def extract(pdf):
    raw = subprocess.run(["pdftotext", "-layout", pdf, "-"], capture_output=True, text=True).stdout
    words = Counter(w.lower() for w in re.findall(r"[A-Za-z]+(?=[ ,.;:])", raw))
    blocks, page = [], None
    for pg in raw.split("\f"):
        cur = []
        def flush():
            if cur: blocks.append((cur[:], page))
            cur.clear()
        for l in pg.split("\n"):
            s = l.strip()
            m = re.fullmatch(r"(?:(\d{1,3})\s+[A-Z][A-Z' ,.\-]+|[A-Z][A-Z' ,.\-]+?\s+(\d{1,3}))", re.sub(r"\s+", " ", s))
            if m and sum(c.isupper() for c in s) > 6:
                n = int(m.group(1) or m.group(2))
                if 1 <= n <= 615 and (page is None or 0 < n - page <= 6 or (n < 40 and page > 590)): page = n
                flush(); continue
            if not s or JUNK.match(s):
                flush(); continue
            cur.append(s)
        flush()
    paras = []
    for ls, pg in blocks:
        body = [x for x in ls if not re.search(r"\S {3,}\S", x)]
        if len(body) < max(2, 0.7 * len(ls)):
            continue                                   # 脚注、目录、表格：字间有大空隙
        n = sum(len(x) for x in ls)
        if n / len(ls) < 38 or n < 120: continue
        if re.match(r"^\d{1,2}\s+\S", ls[0]) or re.match(r"^(Cf\.|Ibid|Op\. cit)", ls[0]):
            continue
        text = ls[0]
        for nxt in ls[1:]:
            a = re.search(r"([A-Za-z]+)-?$", text)
            b = re.match(r"([a-z]+)", nxt)
            if text.endswith("-") and b:
                text = text[:-1] + nxt; continue
            if a and b:
                j = (a.group(1) + b.group(1)).lower()
                fa, fb, fj = words[a.group(1).lower()], words[b.group(1).lower()], words[j]
                if fj and (fa == 0 or fb == 0 or fj > min(fa, fb)):
                    text += nxt; continue
            text += " " + nxt
        text = re.sub(r"\s+", " ", text).replace(" ,", ",").replace(" .", ".").replace("^", "")
        text = re.sub(r"(?<=[a-z,;.)])\d{1,2}(?=[ ,.;]|$)", "", text)      # 正文里的脚注号
        if paras and text[0].islower() and paras[-1]["t"][-1] not in ".?!":
            paras[-1]["t"] += " " + text                                     # 跨页续段
        else:
            paras.append({"p": pg, "t": text})
    json.dump(paras, open(KS, "w"), ensure_ascii=False, indent=0)
    print(f"Kemp Smith：{len(paras)} 段，{sum(len(p['t']) for p in paras)} 字符")

STOP = set("""the of and to in a is that it as be by which this not for are its with or has have but we from
on an at our they their can only so any all such been must what also these may if more he his was them
one there those no other is was itself than thus then however upon kant kant's would will even very
into same through does do i my us himself under between""".split())

def toks(t):
    return [w for w in re.findall(r"[a-z]{3,}", t.lower()) if w not in STOP]

def align():
    ks = json.load(open(KS))
    en_doc = json.load(open(f"{ROOT}/texts/kant-cpr-en.json"))
    EN = [p for s in en_doc["sections"] for p in s["paragraphs"]]
    start = next(i for i, p in enumerate(EN) if i > 70 and "PREFACE TO THE FIRST EDITION" in "".join(
        s["title"] for s in en_doc["sections"] if p in s["paragraphs"]))
    # 评注正文从第一版序言开始（跳过 Kemp Smith 的总论，约前 1/12）
    k0 = next(i for i, p in enumerate(ks) if p["p"] and p["p"] >= 1)
    K = ks[k0:]
    docs = [toks(p["t"]) for p in K] + [toks(p) for p in EN]
    df = Counter(w for d in docs for w in set(d))
    N = len(docs)
    def vec(d):
        c = Counter(d); v = {w: (1 + math.log(n)) * math.log(N / df[w]) for w, n in c.items()}
        z = math.sqrt(sum(x * x for x in v.values())) or 1
        return {w: x / z for w, x in v.items()}
    VK = [vec(toks(p["t"])) for p in K]
    inv = {}
    for j, v in enumerate(VK):
        for w, x in v.items(): inv.setdefault(w, []).append((j, x))
    m = len(K)
    order = list(range(start, len(EN)))
    BACK = 8.0
    best_prev = [0.0] * m
    choice = []
    for i in order:
        v = vec(toks(EN[i]))
        sim = [0.0] * m
        for w, x in v.items():
            for j, y in inv.get(w, ()): sim[j] += x * y
        run, g = -1e9, max(best_prev)
        cur, arg = [0.0] * m, [0] * m
        prefix_arg = 0
        pm = -1e9
        for j in range(m):
            if best_prev[j] > pm: pm, prefix_arg = best_prev[j], j
            # 顺着往后（免费）或往回跳（罚分）
            if pm >= g - BACK:
                cur[j], arg[j] = sim[j] + pm, prefix_arg
            else:
                cur[j], arg[j] = sim[j] + g - BACK, best_prev.index(g)
        choice.append((cur, arg, sim))
        best_prev = cur
    # 回溯
    j = max(range(m), key=lambda k: choice[-1][0][k])
    pick = {}
    for idx in range(len(order) - 1, -1, -1):
        pick[order[idx]] = (j, choice[idx][2][j])
        j = choice[idx][1][j]
    def excerpt(j):
        t = K[j]["t"]
        if len(t) < 500 and j + 1 < m: t += "\n\n" + K[j + 1]["t"]
        if len(t) > 1800:
            cut = t.rfind(". ", 0, 1800)
            t = t[:cut + 1 if cut > 900 else 1800] + " …"
        pg = K[j]["p"]
        return (f"p. {pg} · " if pg else "") + t
    items = {str(i): excerpt(j) for i, (j, s) in pick.items()}
    meta = {"note": "据 Internet Archive commentarytokant00smituoft 扫描本 OCR 整理；按词频相似度与评注顺序自动对应到本段，个别段落可能对应到相邻的讨论。",
            "author": "Norman Kemp Smith（1872–1958），苏格兰哲学家，普林斯顿大学 McCosh 讲座教授，后任爱丁堡大学逻辑与形而上学教授"}
    # 中文要点（AI 解读）：同一条摘录覆盖的段落共用一条要点
    from kemp_smith_zh import ZH
    first, zh_items = {}, {}
    for e in sorted(items, key=int):
        first.setdefault(items[e], int(e))
    for e, t in items.items():
        if first[t] in ZH: zh_items[e] = ZH[first[t]]
    zh_src = {"name": ZH_NAME, "items": zh_items, "note": ZH_NOTE}
    out = {"id": "kant-cpr-en", "sources": [zh_src, {"name": NAME, "items": items, **meta}]}
    json.dump(out, open(f"{ROOT}/comments/kant-cpr-en.json", "w"), ensure_ascii=False, separators=(",", ":"))
    amap = json.load(open(f"{ROOT}/tools/align/kant-en-de.json"))
    def to_de(src):
        res = {}
        for e, t in src.items():
            d = amap[int(e)]
            if d is not None and str(d) not in res: res[str(d)] = t
        return res
    de_items = to_de(items)
    json.dump({"id": "kant-cpr-de", "sources": [dict(zh_src, items=to_de(zh_items)), {"name": NAME, "items": de_items, **meta}]},
              open(f"{ROOT}/comments/kant-cpr-de.json", "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"中文要点：英译 {len(zh_items)} 段、德文 {len(to_de(zh_items))} 段")
    sims = sorted(s for _, s in pick.values())
    print(f"英译 {len(items)} 段、德文 {len(de_items)} 段有评注；相似度中位数 {sims[len(sims)//2]:.2f}，低于 0.1 的 {sum(s < 0.1 for s in sims)} 段")
    return pick, K, EN

if __name__ == "__main__":
    if sys.argv[1] == "extract": extract(sys.argv[2])
    else: align()
