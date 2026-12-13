"""《纯粹理性批判》英译（Meiklejohn）与德文原文的段落对齐。
以 tools/anims/kant.py 里人工定位过的段落对为锚点，锚点之间按段落长度做 Gale–Church 式动态规划。
输出 tools/align/kant-en-de.json：英文段号 → 德文段号（没有对应时为 null）；
同一份也写到 align/kant-cpr.json，App 的德英对照从这里下载。"""
import json, os, re, math
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

def paras(l):
    d = json.load(open(f"{ROOT}/texts/kant-cpr-{l}.json"))
    return [p for s in d["sections"] for p in s["paragraphs"]]

def anchors():
    src = open(f"{ROOT}/tools/anims/kant.py").read()
    out = [(int(e), int(d)) for d, e in re.findall(r"^K\((\d+), (\d+),", src, re.M)]
    return sorted(set(out))

EN, DE = paras("en"), paras("de")
RATIO = sum(len(p) for p in DE) / sum(len(p) for p in EN)

TOK = re.compile(r"§\s*\d+|\b\d+\b|\b[A-Z][a-z]{3,}\b")
STOP = set("This That There These Those Which When What With From Their They Such Thus Hence Since Now Here Only Even Every Book Part Chapter Section Note Footnote Dies Diese Dieser Dieses Denn Daher Also Wenn Wird Wir Sie Aber Allein Nun Doch Eine Einer Eines Der Die Das Den Dem Des Und Oder Nicht Auch Sein Seine Durch Nach".split())
def toks(p):
    return {re.sub(r"\s", "", t) for t in TOK.findall(p)} - STOP
TE = [toks(p) for p in EN]; TD = [toks(p) for p in DE]
# 只保留两边都出现过的专名 / 数字（Hume, Leibniz, Plato, § 26 …）
SHARED = set().union(*TE) & set().union(*TD)

def sim(i, j):
    a, b = TE[i] & SHARED, TD[j] & SHARED
    if not a or not b: return 0
    return len(a & b) / len(a | b)

def cost(le, ld):
    if le == 0 or ld == 0:
        return 4.5 + 0.0004 * (le + ld)            # 只有一边有：跳过的代价
    m = le * RATIO
    return abs(math.log((ld + 40) / (m + 40))) * 6

def seg(e0, e1, d0, d1):
    """把 EN[e0:e1] 对齐到 DE[d0:d1]；返回 {en: de}"""
    n, m = e1 - e0, d1 - d0
    INF = 1e18
    D = [[INF] * (m + 1) for _ in range(n + 1)]
    back = [[None] * (m + 1) for _ in range(n + 1)]
    D[0][0] = 0
    moves = [(1, 1, 0), (1, 0, 0), (0, 1, 0), (2, 1, 0.6), (1, 2, 0.6), (3, 1, 1.4), (1, 3, 1.4)]
    for i in range(n + 1):
        for j in range(m + 1):
            if D[i][j] >= INF: continue
            for a, b, pen in moves:
                if i + a > n or j + b > m: continue
                le = sum(len(EN[e0 + k]) for k in range(i, i + a))
                ld = sum(len(DE[d0 + k]) for k in range(j, j + b))
                c = D[i][j] + cost(le if a else 0, ld if b else 0) + pen
                if a and b: c -= 3 * sim(e0 + i, d0 + j)
                if c < D[i + a][j + b]:
                    D[i + a][j + b] = c; back[i + a][j + b] = (a, b)
    out, i, j = {}, n, m
    while i or j:
        a, b = back[i][j]
        for k in range(a):
            out[e0 + i - a + k] = d0 + j - b if b else None
        i -= a; j -= b
    return out

def align():
    A = [(-1, -1)] + anchors() + [(len(EN), len(DE))]
    res = {}
    for (e0, d0), (e1, d1) in zip(A, A[1:]):
        if e0 >= 0: res[e0] = d0
        res.update(seg(e0 + 1, e1, d0 + 1, d1))
    return [res.get(i) for i in range(len(EN))]

if __name__ == "__main__":
    m = align()
    json.dump(m, open(f"{ROOT}/tools/align/kant-en-de.json", "w"), separators=(",", ":"))
    # App 下载用的一份（德英对照）
    os.makedirs(f"{ROOT}/align", exist_ok=True)
    json.dump({"a": "kant-cpr-en", "b": "kant-cpr-de", "map": m}, open(f"{ROOT}/align/kant-cpr.json", "w"), separators=(",", ":"))
    print(f"对齐 {sum(x is not None for x in m)}/{len(EN)} 段")
