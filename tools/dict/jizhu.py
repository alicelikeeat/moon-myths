"""从朱熹《论语集注》提取“某，某也”“某之為言某也”“某某同”式字义（字会动和文言字典共用）。

只收原文里确实有的字词（不跨标点）；字义是集注原文片段（只加一个逗号断开），不改写。
自动提取会误切，DROP 里是人工逐条看过后剔除的。
"""
import hashlib, json, os, re, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PUNCT = "，。：；？！「」『』、 　"
BAD = set("聲反音曰謂矣辭")
BOUND = set("○也聲反同 ")
# 人工校对剔除（段号:字）
DROP = set("""
52:王孫 80:一 144:觚哉 151:不 162:齊 171:三人 189:葸 203:侗 218:齊衰 218:瞽 220:病 243:言似 243:復
247:沽 261:於 283:非吾 302:愛 304:片言 312:言 314:舉直 320:禮 320:好義 327:為邦 338:南人 347:憲
359:然 362:九 363:霸 363:被髮 363:莫之 365:仲叔 374:自 378:微生 385:磬 391:孔子 424:受 428:君
433:顓臾 433:周任 443:求其 443:達其 447:其 451:豈徒 464:朱 464:利口 470:惡徼 473:微 478:之
479:而 479:知 508:謂 16:居其 16:所 9:其諸 9:人 7:無 7:勿 7:重 55:科 25:觀 25:察 119:忠信 123:使
110:令尹 150:述 191:容貌 191:正顏 220:無 313:先事 359:公叔 371:與之 381:夫子 428:後 438:君子 447:遇諸
479:丈人
""".split())

def fingerprint(t):
    t = "".join(c for c in t if not (c in "\t\n\x0b\x0c\r\x85  " or unicodedata.category(c) == "Zs"))
    return hashlib.sha256(t.encode()).hexdigest()[:16]

def clean(t): return "".join(c for c in t if c not in PUNCT)

def extract(text, com):
    src = clean(text)
    found = {}
    for seg in com.split("○"):
        seg = seg.strip()
        cut = re.search(r"(程子|.氏|愚謂|或問|子曰|張子)曰?", seg)   # 引语之前才是朱熹自己的训诂
        head = seg[:cut.start()] if cut else seg
        k = 0
        while k < len(head):
            hit = None
            if (head[k-1] if k else " ") in BOUND:
                for L in (2, 1):
                    X = head[k:k+L]
                    if len(X) < L or X not in text: continue
                    rest = head[k+L:]
                    m = re.match(r"(者)?(之為言|猶)?([^也○]{1,8}?)也", rest)
                    if m and not (set(m.group(3)) & BAD):
                        cut_at = None if m.group(2) == "之為言" else L + len(m.group(1) or "")
                        hit = (X, cut_at, head[k:k+L+m.end()]); break
                    m = re.match(r"([^也○])同", rest)
                    if m and L == 1:
                        hit = (X, 1, head[k:k+L+m.end()]); break
            if hit:
                X, cut_at, span = hit
                if X not in found:
                    found[X] = span if cut_at is None else span[:cut_at] + "，" + span[cut_at:]
                k += len(span)
            else:
                k += 1
    return sorted(found.items(), key=lambda kv: src.find(kv[0]))


def paragraphs():
    doc = json.load(open(os.path.join(ROOT, "texts", "lunyu-zh.json")))
    return [(s["title"], j, p) for s in doc["sections"] for j, p in enumerate(s["paragraphs"])]

def glosses():
    """每章的字义：[(段号, 原文, [(字, 字义)])]，已剔除 DROP 和过长的误切"""
    com = json.load(open(os.path.join(ROOT, "comments", "lunyu-zh.json")))["sources"][0]["items"]
    out = []
    for i, (_, _, p) in enumerate(paragraphs()):
        gs = [(c, g) for c, g in extract(p, com.get(str(i), "")) if f"{i}:{c}" not in DROP and len(g.split("，")[-1]) <= 9]
        out.append((i, p, gs))
    return out


def baihua():
    """AI 撰写的白话解释（tools/dict/baihua.json），键是 (字, 集注原文)。"""
    d = json.load(open(os.path.join(ROOT, "tools", "dict", "baihua.json")))["items"]
    return {tuple(k.split("|", 1)): v for k, v in d.items()}
