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
    """锚点：kant.py 里人工定位的段落对，加上至高级动画的德文题注。
    每个至高级场景（英文段号）都带一句德文原文短语，它在德文里可能出现好几次；
    把所有出现位置当候选，取一条英德段号都递增、总权重最大的链（越罕见的短语权重越高），
    假命中在链上自然被淘汰。"""
    src = open(f"{ROOT}/tools/anims/kant.py").read()
    hand = sorted({(int(e), int(d)) for d, e in re.findall(r"^K\((\d+), (\d+),", src, re.M)})
    cand = [(e, d, 50.0) for e, d in hand] + [(98, 8, 50.0)]   # 第二版序言开头（德文本没有第一版序言）
    norm = lambda s: re.sub(r"\s+", " ", s).lower()
    DN = [norm(p) for p in DE]
    for e, cap in supreme_caps():
        c = norm(cap)
        if len(c) < 6 or not re.search("[a-zäöüß]", c): continue
        hits = [j for j, p in enumerate(DN) if c in p]
        if 0 < len(hits) <= 8:
            cand += [(e, j, 1.0 / len(hits)) for j in hits]
    # 加权最长递增链（英德都严格递增）
    cand.sort()
    best, prev = [0.0] * len(cand), [-1] * len(cand)
    for i, (e, d, w) in enumerate(cand):
        best[i] = w
        for k in range(i):
            e2, d2, _ = cand[k]
            if e2 < e and d2 < d and best[k] + w > best[i]:
                best[i], prev[i] = best[k] + w, k
    i = max(range(len(cand)), key=best.__getitem__)
    chain = []
    while i >= 0:
        chain.append(cand[i][:2]); i = prev[i]
    return chain[::-1]

def supreme_caps():
    import sys
    sys.path[:0] = [f"{ROOT}/tools/anims", f"{ROOT}/tools"]
    argv, sys.argv = sys.argv, ["kant", "en"]
    from kant_supreme import SUPREME
    sys.argv = argv
    return [(int(s["en"]), s.get("cap") or "") for s in SUPREME]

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


# —— 第二步：词汇对齐 ——
# 锚点 + 长度只能大致对上；第一版序言（德文本没有）一带会整段错位。
# 用第一步的结果统计英德词语共现（Dice 系数），得到一张小词典（reason 太常见不收，freedom→freiheit、soul→seele 这类会收），
# 再按“长度相近 + 词典命中多”在锚点结果附近 ±60 段内重新做动态规划，迭代三次。
# 英文 0–97 段是目录和第一版序言，德文本从第二版序言（德文第 8 段）开始。
import collections
import numpy as np
W = re.compile(r"[a-zäöüß]{3,}")
LE = [set(W.findall(p.lower())) for p in EN]; LD = [set(W.findall(p.lower())) for p in DE]
fe = collections.Counter(w for s in LE for w in s); fd = collections.Counter(w for s in LD for w in s)
VE = [w for w, c in fe.items() if 3 <= c <= 0.25 * len(EN)]; VD = [w for w, c in fd.items() if 3 <= c <= 0.25 * len(DE)]
ie = {w: i for i, w in enumerate(VE)}; idd = {w: i for i, w in enumerate(VD)}
lcost = cost
def train(mp):
    pairs=collections.defaultdict(set)
    for e,d in enumerate(mp):
        if d is not None: pairs[d].add(e)
    P=list(pairs.items())
    Xe=np.zeros((len(P),len(VE)),np.float32); Xd=np.zeros((len(P),len(VD)),np.float32)
    for k,(d,es) in enumerate(P):
        for e in es:
            for w in LE[e]:
                if w in ie: Xe[k,ie[w]]=1
        for w in LD[d]:
            if w in idd: Xd[k,idd[w]]=1
    C=Xe.T@Xd; se=Xe.sum(0)[:,None]; sd=Xd.sum(0)[None,:]
    D=2*C/(se+sd+1e-9)
    lex={}
    for i,w in enumerate(VE):
        row=D[i]; top=np.argsort(row)[-3:]
        s={VD[j] for j in top if row[j]>=0.3 and C[i,j]>=3}
        if s: lex[w]=s
    return lex
def make_sim(lex):
    rev=collections.defaultdict(set)
    for a,bs in lex.items():
        for b in bs: rev[b].add(a)
    def sim(es,ds):
        A=set().union(*[LE[e] for e in es]); B=set().union(*[LD[d] for d in ds])
        a=[w for w in A if w in lex]; b=[w for w in B if w in rev]
        if len(a)<2 or len(b)<2: return 0.0
        x=sum(1 for w in a if lex[w]&B)/len(a); y=sum(1 for w in b if rev[w]&A)/len(b)
        return (x+y)/2
    return sim
def refine(prev,sim,band=60,K=14.0,start=(98,8)):
    n,m=len(EN),len(DE); S0,D0=start
    # expected de index per en from prev (interpolate)
    exp=[None]*n; known=[(e,d) for e,d in enumerate(prev) if d is not None]
    for e in range(n):
        if prev[e] is not None: exp[e]=prev[e]
    last=0
    for e in range(n):
        if exp[e] is None:
            nxt=next((d for e2,d in known if e2>e),m)
            exp[e]=(last+nxt)/2
        else: last=exp[e]
    INF=1e18
    D={}; back={}
    D[(S0,D0)]=0
    moves=[(1,1,0),(1,0,4.5),(0,1,4.5),(2,1,0.6),(1,2,0.6),(3,1,1.4),(1,3,1.4)]
    def inb(i,j):
        if i>=n: return abs(j-m)<=band*3 or j>=m-band
        return abs(j-exp[i])<=band
    order=sorted([(i,j) for i in range(S0,n+1) for j in range(D0,m+1) if inb(min(i,n-1),j) or (i==S0 and j==D0) or (i==n and j==m)])
    for (i,j) in order:
        if (i,j) not in D: continue
        c0=D[(i,j)]
        for a,b,pen in moves:
            if i+a>n or j+b>m: continue
            if not (inb(min(i+a,n-1),j+b) or (i+a==n and j+b==m)): continue
            if a and b:
                es=range(i,i+a); ds=range(j,j+b)
                le=sum(len(EN[k]) for k in es); ld=sum(len(DE[k]) for k in ds)
                c=c0+lcost(le,ld)+pen-K*sim(es,ds)
            else:
                c=c0+pen+0.0004*(sum(len(EN[k]) for k in range(i,i+a))+sum(len(DE[k]) for k in range(j,j+b)))
            key=(i+a,j+b)
            if c<D.get(key,INF): D[key]=c; back[key]=(a,b)
    out=[None]*n; i,j=n,m
    if (n,m) not in back: raise SystemExit('no path')
    while (i,j)!=(S0,D0):
        a,b=back[(i,j)]
        # 一段英文对两段以上德文：记较长的那段（多半是正文，短的常是 * * * 或小标题）
        pick=max(range(j-b,j),key=lambda k:len(DE[k])) if b else None
        for k in range(a): out[i-a+k]=pick
        i-=a; j-=b
    return out

def footnote_fix(mp, sim):
    """脚注在两版里插的位置不同：正文配到了脚注、脚注配到了正文时，在附近换成同类的一段。"""
    fe = lambda e: bool(re.match(r"\s*\[?\s*\**\s*(\[\d+\])?\s*Footnote", EN[e]))
    fd = lambda d: DE[d].lstrip().startswith("*")
    out = list(mp)
    for e, d in enumerate(mp):
        if d is None or fe(e) == fd(d): continue
        cands = [k for k in range(max(0, d - 4), min(len(DE), d + 5)) if fd(k) == fe(e)]
        if not cands: out[e] = None; continue
        out[e] = max(cands, key=lambda k: (sim([e], [k]), -abs(k - d)))
    return out

if __name__ == "__main__":
    m = align()
    for _ in range(3):
        sim_ = make_sim(train(m))
        m = refine(m, sim_)
    m = footnote_fix(m, sim_)
    json.dump(m, open(f"{ROOT}/tools/align/kant-en-de.json", "w"), separators=(",", ":"))
    # App 下载用的一份（德英对照）
    os.makedirs(f"{ROOT}/align", exist_ok=True)
    json.dump({"a": "kant-cpr-en", "b": "kant-cpr-de", "map": m}, open(f"{ROOT}/align/kant-cpr.json", "w"), separators=(",", ":"))
    print(f"对齐 {sum(x is not None for x in m)}/{len(EN)} 段")
