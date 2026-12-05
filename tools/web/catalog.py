"""从 App 的 Swift 源码里抽出书目，生成网页版用的 catalog.json。

    python3 tools/web/catalog.py OUT_DIR
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
src = lambda f: open(os.path.join(ROOT, "Sources", f), encoding="utf-8").read()
timeline, library, reader, search = src("Timeline.swift"), src("Library.swift"), src("Reader.swift"), src("GlobalSearch.swift")

S = r'"((?:[^"\\]|\\.)*)"'

# 思想家：id、名字、地区、生年
thinkers = {}
for m in re.finditer(r'Thinker\(id: ' + S + r', name: ' + S + r', region: \.(\w+), born: (-?\d+)', timeline):
    thinkers[m.group(1)] = {"id": m.group(1), "name": m.group(2), "region": m.group(3), "born": int(m.group(4)), "works": []}

# 全文：书 id → [(全文 id, 标签)]
fulltexts = {}
for block in (reader, timeline):
    for m in re.finditer(r'\n\s*' + S + r': \[((?:FullText\([^)]*\),?\s*)+)\]', block):
        fulltexts[m.group(1)] = [{"id": a, "label": b} for a, b in re.findall(r'FullText\(id: ' + S + r', label: ' + S + r'\)', m.group(2))]

def add(thinker, wid, title, original, year, summary):
    if wid in fulltexts and thinker in thinkers:
        thinkers[thinker]["works"].append({"id": wid, "title": title, "original": original, "year": year,
                                           "summary": summary, "texts": fulltexts[wid]})

# 时间轴人物的著作
body = timeline[timeline.index("let thinkerWorks"):timeline.index("let thinkerFullTexts")]
keys = [(m.start(), m.group(1)) for m in re.finditer(r'\n\s*' + S + r': \[', body)]
for w in re.finditer(r'work\(' + S + r', ' + S + r', ' + S + r', ' + S + r',\s*' + S + r'\)', body, re.S):
    owner = [k for pos, k in keys if pos < w.start()]
    if owner: add(owner[-1], *w.groups())

# 书架上的主要哲学家（康德、黑格尔……）
for p in re.finditer(r'Philosopher\(id: ' + S + r', name: ' + S + r'.*?books: \[(.*?)\]\),\n', library, re.S):
    pid, pname = p.group(1), p.group(2)
    if pid not in thinkers:
        thinkers[pid] = {"id": pid, "name": pname, "region": "west", "born": 0, "works": []}
    for b in re.finditer(r'Book\(id: ' + S + r', title: ' + S + r', original: ' + S + r', year: ' + S + r',\s*summary: ' + S, p.group(3), re.S):
        add(pid, *b.groups())

supreme = dict(re.findall(S + r': ' + S, search[search.index("let supremeBooks"):search.index("\n", search.index("let supremeBooks"))]))
shelf = re.findall(r'\(' + S + r', ' + S + r'\)', search[search.index("let supremeShelf"):search.index("\n", search.index("let supremeShelf"))])

texts_dir = os.path.join(ROOT, "texts")
have = {f[:-5] for f in os.listdir(texts_dir) if f.endswith(".json")}
out = []
for t in sorted(thinkers.values(), key=lambda x: (["china", "west", "math"].index(x["region"]) if x["region"] in ("china", "west", "math") else 3, x["born"])):
    t["works"] = [w for w in t["works"] if any(x["id"] in have for x in w["texts"])]
    for w in t["works"]: w["texts"] = [x for x in w["texts"] if x["id"] in have]
    if t["works"]: out.append(t)

cat = {"thinkers": out, "supreme": [{"book": b, "text": supreme[b], "notes": n} for b, n in shelf if b in supreme]}
os.makedirs(sys.argv[1], exist_ok=True)
json.dump(cat, open(os.path.join(sys.argv[1], "catalog.json"), "w"), ensure_ascii=False, separators=(",", ":"))
print(f"{len(out)} 位作者，{sum(len(t['works']) for t in out)} 部著作，{sum(len(w['texts']) for t in out for w in t['works'])} 个全文；至高 {len(cat['supreme'])}")
