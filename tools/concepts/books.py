"""其余各书的概念星图：每本书十几个核心概念，排法跟着书的结构走。

    python3 tools/concepts/books.py            # 全部
    python3 tools/concepts/books.py republic   # 只做 id 里含 republic 的

《论语》《纯粹理性批判》各有自己的脚本（build.py、kant.py），这里做其余的书。
每本书的概念写在 specs_west.py、specs_china.py、specs_math.py 里：

    Book(["zarathustra-de", "zarathustra-en"], top=[...], cols=[[...], [...]], bottom=[...])
    C("永恒轮回", "一切都会无数次重来", de=("Wiederkunft", r"Wiederkunft"), en=("eternal recurrence", r"recurrence"))

- 概念名是星图上写的字：中文书用原文用字（繁体），西文书用通行的中文译名，term 是这个版本里的原词；
- 位置不手写，按书的结构排：top 一行、若干列 cols（左到右，每列上到下）、bottom 一行；
- 匹配：西文不分大小写（德文分，名词大写），中文按原字；drop 里的说法先去掉再数；
- 一段（章）里按 tf·idf 最多点亮 6 个，常见连线取一起出现最多的 36 对（至少 3 次）。
同一部书的几个版本（不同语言、不同卷）共用一套概念和位置，各自按原文打标签。
《论语》英译（理雅各）与原文逐章对齐，直接沿用原文每章的概念。
输出 concepts/<全文 id>.json，按段落指纹索引，格式与 lunyu-zh.json 相同。
"""
import hashlib, itertools, json, math, os, re, sys, unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

MAX = 6
EDGES = 36


class C:
    def __init__(self, id, note, zh=None, **langs):
        self.id, self.note = id, note
        self.langs = {}   # 语言 → (term, 匹配, 不算的说法)
        if zh is not None or not langs:
            self.langs["zh"] = (None, zh or re.escape(id), None)
        for lang, v in langs.items():
            term, pat, *rest = v
            self.langs[lang] = (term, pat, rest[0] if rest else None)


class Book:
    def __init__(self, ids, cols, top=(), bottom=(), unit=None, drop=None, minlen=None):
        self.ids, self.cols, self.top, self.bottom = ids, cols, list(top), list(bottom)
        self.unit, self.drop, self.minlen = unit, drop or {}, minlen

    @property
    def concepts(self):
        return self.top + [c for col in self.cols for c in col] + self.bottom

    def layout(self):
        """top 一行在上，bottom 一行在下，中间各列均匀分开；同一列里错开一点，连线不会穿过字。"""
        pos = {}
        def row(cs, y):
            k = len(cs)
            for i, c in enumerate(cs):
                pos[c.id] = (0.5 if k == 1 else 0.12 + 0.76 * i / (k - 1), y)
        row(self.top, 0.07)
        row(self.bottom, 0.93)
        y0 = 0.27 if self.top else 0.08
        y1 = 0.73 if self.bottom else 0.92
        n = len(self.cols)
        for j, col in enumerate(self.cols):
            x = 0.5 if n == 1 else 0.1 + 0.8 * j / (n - 1)
            k = len(col)
            for i, c in enumerate(col):
                y = (y0 + y1) / 2 if k == 1 else y0 + (y1 - y0) * i / (k - 1)
                dx = 0 if n == 1 or k < 3 else (0.035 if i % 2 else -0.035)
                pos[c.id] = (round(min(0.95, max(0.05, x + dx)), 3), round(y, 3))
        return pos


def fingerprint(t):
    t = "".join(c for c in t if not (c in "\t\n\x0b\x0c\r\x85  " or unicodedata.category(c) == "Zs"))
    return hashlib.sha256(t.encode()).hexdigest()[:16]


def paragraphs(tid):
    return [p for s in json.load(open(os.path.join(ROOT, "texts", f"{tid}.json")))["sections"] for p in s["paragraphs"]]


def write(tid, out):
    json.dump(out, open(os.path.join(ROOT, "concepts", f"{tid}.json"), "w"), ensure_ascii=False, separators=(",", ":"))


def edges_of(pairs):
    return sorted(([a, b, n] for (a, b), n in pairs.items() if n >= 3), key=lambda e: -e[2])[:EDGES]


def build(book, tid):
    lang = tid.rsplit("-", 1)[1]
    paras = paragraphs(tid)
    cs = book.concepts
    order = [c.id for c in cs]
    assert len(set(order)) == len(order), f"{tid}: 概念重名"
    flags = 0 if lang in ("zh", "de") else re.I
    minlen = book.minlen if book.minlen is not None else (6 if lang == "zh" else 40)

    def hits(c, p):
        term, pat, drop = c.langs[lang]
        if drop:
            p = re.sub(drop, " ", p, flags=flags)
        return len(re.findall(pat, p, flags))

    raw = [{c.id: (hits(c, p) if len(p) >= minlen else 0) for c in cs} for p in paras]
    book_n = {c.id: sum(1 for r in raw if r[c.id]) for c in cs}
    items, count, pairs = {}, {c.id: 0 for c in cs}, {}
    for p, r in zip(paras, raw):
        tags = sorted((n for n, k in r.items() if k), key=lambda n: -r[n] * math.log((len(paras) + 1) / book_n[n]))[:MAX]
        if not tags:
            continue
        items[fingerprint(p)] = tags
        for t in tags:
            count[t] += 1
        for a, b in itertools.combinations(sorted(tags, key=order.index), 2):
            pairs[(a, b)] = pairs.get((a, b), 0) + 1
    pos = book.layout()
    unit = (book.unit.get(tid) if isinstance(book.unit, dict) else book.unit) or "段"
    concepts = []
    for c in cs:
        d = {"id": c.id, "note": c.note, "x": pos[c.id][0], "y": pos[c.id][1], "n": count[c.id]}
        if c.langs[lang][0]:
            d["term"] = c.langs[lang][0]
        concepts.append(d)
    write(tid, {"textId": tid, "unit": unit, "concepts": concepts, "edges": edges_of(pairs), "items": items})
    return len(items), len(paras), count


def lunyu_en():
    """理雅各英译与原文逐章对齐：沿用原文每章的概念，term 是理雅各的译法。"""
    zh = json.load(open(os.path.join(ROOT, "concepts", "lunyu-zh.json")))
    terms = {"仁": "virtue / benevolence", "禮": "propriety / ceremonies", "義": "righteousness", "知": "knowledge / wisdom",
             "信": "sincerity / faithfulness", "孝": "filial piety", "德": "virtue", "君子": "the superior man",
             "小人": "the mean man", "學": "learning", "道": "the Way / path", "政": "government",
             "天": "Heaven", "命": "the ordinances of Heaven", "忠": "loyalty / faithfulness",
             "敬": "reverence", "樂": "music / pleasure", "勇": "boldness / valour"}
    pz, pe = paragraphs("lunyu-zh"), paragraphs("lunyu-en")
    assert len(pz) == len(pe)
    items, count, pairs = {}, {c["id"]: 0 for c in zh["concepts"]}, {}
    order = [c["id"] for c in zh["concepts"]]
    for a, b in zip(pz, pe):
        tags = zh["items"].get(fingerprint(a))
        if not tags:
            continue
        items[fingerprint(b)] = tags
        for t in tags:
            count[t] += 1
        for x, y in itertools.combinations(sorted(tags, key=order.index), 2):
            pairs[(x, y)] = pairs.get((x, y), 0) + 1
    concepts = [dict(c, n=count[c["id"]], term=terms[c["id"]]) for c in zh["concepts"]]
    write("lunyu-en", {"textId": "lunyu-en", "unit": "章", "concepts": concepts,
                       "edges": sorted(([a, b, n] for (a, b), n in pairs.items() if n >= 3), key=lambda e: -e[2]),
                       "items": items})
    return len(items), len(pe), count


def overlaps(tid):
    """在手机上（约 334×290 点）字会不会叠在一起：点亮的 17 号字对旁边 13 号字。"""
    W, H = 334, 290
    def w(t, size):
        return sum(size * (0.55 if ord(ch) < 128 else 1.0) for ch in t)
    cs = json.load(open(os.path.join(ROOT, "concepts", f"{tid}.json")))["concepts"]
    pts = [(c["id"], 22 + c["x"] * (W - 44), 14 + c["y"] * (H - 28)) for c in cs]
    out = []
    for i, (a, xa, ya) in enumerate(pts):
        for b, xb, yb in pts[i + 1:]:
            if abs(xa - xb) < (w(a, 17) + w(b, 13)) / 2 + 2 and abs(ya - yb) < 17:
                out.append(f"{a}/{b}")
    return out


def all_books():
    import specs_west, specs_china, specs_math
    return specs_west.BOOKS + specs_china.BOOKS + specs_math.BOOKS


def main(argv):
    want = argv[1] if len(argv) > 1 else ""
    done, weak = [], []
    jobs = [(b, t) for b in all_books() for t in b.ids]
    jobs.append((None, "lunyu-en"))
    for book, tid in jobs:
        if want not in tid:
            continue
        got, total, count = lunyu_en() if book is None else build(book, tid)
        done.append(tid)
        low = [k for k, v in count.items() if v < 3]
        print(f"{tid}: {got}/{total} ({100 * got // max(total, 1)}%)  " + " ".join(f"{k}{v}" for k, v in count.items()))
        for o in overlaps(tid):
            print(f"  注意 {tid}: 字会叠在一起 {o}")
        if low or got < total * 0.2:
            weak.append((tid, low, got, total))
    have = set(os.listdir(os.path.join(ROOT, "concepts")))
    missing = [f[:-5] for f in sorted(os.listdir(os.path.join(ROOT, "texts"))) if f not in have]
    print(f"\n{len(done)} 本已生成。没有星图的全文：{missing or '无'}")
    for tid, low, got, total in weak:
        print(f"  注意 {tid}: 很少出现的概念 {low}，覆盖 {got}/{total}")


if __name__ == "__main__":
    main(sys.argv)
