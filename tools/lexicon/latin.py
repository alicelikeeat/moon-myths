"""拉丁文词典：由 William Whitaker 的 WORDS（DICTLINE.GEN / INFLECTS.LAT / UNIQUES.LAT，作者声明可自由使用与分发）
整理成 App 用的紧凑 JSON：词干表 + 词尾表 + 不规则形式表。App 端做“词干 + 词尾”匹配，得到释义与语法形式。
用法：python3 latin.py <WORDS 数据目录>   →  dictionaries/latin-whitaker.json"""
import json, os, re, sys
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
src = sys.argv[1]
def norm(s): return s.lower().replace("j", "i").replace("v", "u")

ZH = {"NOM": "主格", "GEN": "属格", "DAT": "与格", "ACC": "宾格", "ABL": "夺格", "VOC": "呼格", "LOC": "方位格",
      "S": "单数", "P": "复数", "M": "阳性", "F": "阴性", "N": "中性", "C": "", "X": "",
      "PRES": "现在时", "IMPF": "未完成时", "FUT": "将来时", "PERF": "完成时", "PLUP": "过去完成时", "FUTP": "将来完成时",
      "ACTIVE": "主动", "PASSIVE": "被动", "IND": "直陈式", "SUB": "虚拟式", "IMP": "命令式", "INF": "不定式", "PPL": "分词",
      "POS": "", "COMP": "比较级", "SUPER": "最高级", "1": "第一人称", "2": "第二人称", "3": "第三人称", "0": ""}
POS = {"N": "名词", "ADJ": "形容词", "V": "动词", "VPAR": "分词", "SUPINE": "目的分词", "ADV": "副词", "PREP": "介词",
       "CONJ": "连词", "INTERJ": "感叹词", "PRON": "代词", "NUM": "数词"}

def desc(pos, toks):
    words = [ZH.get(t, "") for t in toks]
    return " ".join([POS.get(pos, pos)] + [w for w in words if w])

# 词条
entries, stems = [], {}
for line in open(os.path.join(src, "DICTLINE.GEN"), encoding="latin-1"):
    if len(line) < 111: continue
    ss = [line[i * 19:(i + 1) * 19].strip() for i in range(4)]
    head = line[76:110].split()
    pos = head[0]
    if pos == "PACK": continue
    decl = int(head[1]) if len(head) > 2 and head[1].isdigit() else 0
    var = int(head[2]) if len(head) > 2 and head[2].isdigit() else 0
    freq = head[-2] if len(head) >= 5 else "C"
    mean = line[110:].strip()
    idx = len(entries)
    entries.append([pos, decl, var, mean, freq, ss[0]])
    for k, s in enumerate(ss, 1):
        if s and s != "zzz":
            stems.setdefault(norm(s), []).append([idx, k])

# esse（WORDS 程序内置，不在 DICTLINE 里）：词干 s / 空 / fu / fut，第 5 变位
idx = len(entries)
entries.append(["V", 5, 1, "be; exist; (also used to form verb perfect passive tenses) with NOM PERF PPL", "A", "s"])
for k, s_ in enumerate(["s", "", "fu", "fut"], 1):
    stems.setdefault(s_, []).append([idx, k])

# 词尾
infl = {}
for line in open(os.path.join(src, "INFLECTS.LAT"), encoding="latin-1"):
    line = line.split("--")[0].strip()
    if not line: continue
    t = line.split()
    pos = t[0]
    if t[-3] == "0" and t[-4].isdigit():
        end, key, mid = "", int(t[-4]), t[1:-4]
    else:
        end, key, mid = norm(t[-3]), int(t[-5]), t[1:-5]
    decl = int(mid[0]) if mid and mid[0].isdigit() else 0
    var = int(mid[1]) if len(mid) > 1 and mid[1].isdigit() else 0
    gram = mid[2:] if decl or var else mid
    infl.setdefault(end, []).append([pos, decl, var, key, desc(pos, gram), t[-1]])

# 不规则形式
uniq = {}
L = open(os.path.join(src, "UNIQUES.LAT"), encoding="latin-1").read().split("\n")
i = 0
while i + 2 < len(L):
    w, g, m = L[i].strip(), L[i + 1].split(), L[i + 2].strip()
    if w and g and not w.startswith("--"):
        gram = [x for x in g[3:] if not re.fullmatch(r"[A-Z]_?[A-Z_]*", x) or x in ZH][:6]
        uniq.setdefault(norm(w), []).append([desc(g[0], gram), m])
        i += 3
    else:
        i += 1

out = {"source": "William Whitaker, WORDS (Latin–English dictionary), freely distributable",
       "e": entries, "s": stems, "i": infl, "u": uniq}
p = os.path.join(ROOT, "dictionaries", "latin-whitaker.json")
json.dump(out, open(p, "w"), ensure_ascii=False, separators=(",", ":"))
print(len(entries), "entries,", len(stems), "stems,", len(infl), "endings,", len(uniq), "uniques,", os.path.getsize(p) // 1024, "KB")
