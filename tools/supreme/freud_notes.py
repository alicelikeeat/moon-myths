"""弗洛伊德两本书的评注：
  comments/freud-dreams-en.json   《精神分析引论》互注 + 评注要点（AI 解读）
  comments/freud-lectures-en.json 《梦的解析》互注 + 评注要点（AI 解读）
互注：每个至高段落，在另一本书里按主题限定章节，再用词频相似度挑出最接近的一段，摘录英译开头。
评注要点：至高动画里为本段写的分析。
    python3 tools/supreme/freud_notes.py
"""
import json, math, os, re, sys
from collections import Counter
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "tools")); sys.path.insert(0, os.path.join(ROOT, "tools", "anims"))
from freud_supreme import DREAMS, LECTURES

def load(tid):
    t = json.load(open(os.path.join(ROOT, "texts", f"{tid}.json")))
    paras, sec = [], []
    for k, s in enumerate(t["sections"]):
        for p in s["paragraphs"]:
            paras.append(p); sec.append(k)
    return paras, sec

LECT_ZH = ["序言", "第一讲 绪论", "第二讲 失误动作", "第三讲 失误动作（续）", "第四讲 失误动作（完）",
    "第五讲 梦：困难与初步探讨", "第六讲 释梦的前提与技术", "第七讲 显梦与隐念", "第八讲 儿童的梦", "第九讲 梦的稽查",
    "第十讲 梦的象征", "第十一讲 梦的工作", "第十二讲 梦例分析", "第十三讲 梦的古老特征与幼稚性", "第十四讲 愿望满足",
    "第十五讲 疑问与批评", "第十六讲 精神分析与精神病学", "第十七讲 症状的意义", "第十八讲 创伤的固着与无意识",
    "第十九讲 抵抗与压抑", "第二十讲 人类的性生活", "第二十一讲 力比多的发展与性组织", "第二十二讲 发展、退行与病因",
    "第二十三讲 症状形成的途径", "第二十四讲 普通的神经质", "第二十五讲 焦虑", "第二十六讲 力比多理论与自恋",
    "第二十七讲 移情", "第二十八讲 分析疗法"]
DREAM_ZH = {5: "第二章 释梦的方法", 6: "第二章 伊尔玛之梦", 7: "第二章 伊尔玛之梦的分析", 8: "第三章 梦是愿望的满足",
    9: "第四章 梦的伪装", 10: "第五章 梦的材料与来源", 11: "第五章（a）最近的与无关紧要的印象", 12: "第五章（b）幼年材料",
    13: "第五章（c）躯体来源", 14: "第五章（d）典型的梦", 15: "第六章 梦的工作", 16: "第六章（a）凝缩作用",
    17: "第六章（a）凝缩作用 · “美丽的梦”", 18: "第六章（b）移置作用", 19: "第六章（c）梦的表现手段",
    20: "第六章（d）对可表现性的考虑", 21: "第六章（e）例子", 22: "第六章（f）荒谬的梦", 23: "第六章（g）梦中的情感",
    24: "第六章（h）润饰作用", 25: "第七章 导言", 26: "第七章（a）梦的遗忘", 27: "第七章（b）退行", 28: "第七章（c）愿望满足",
    29: "第七章（d）惊醒、梦的功能、焦虑梦", 30: "第七章（e）初级过程与次级过程", 31: "第七章（f）无意识与意识"}

# 梦的解析至高段落 → 引论里对应主题的讲（节号 = texts 里的 section 序号）
D2L = [((251, 314), [6, 7, 12]), ((999, 1005), [15, 6]), ((1006, 1035), [7, 15, 11]), ((1036, 1070), [11, 13, 22]),
       ((1071, 1097), [8, 14]), ((1098, 1124), [14, 25, 9]), ((1125, 1158), [19, 22, 23, 9]), ((1159, 1175), [18, 19, 26])]
L2D = list(range(5, 32))     # 失误三讲 → 梦的解析第二至第七章

STOP = set("""a an the and or but if of to in on at by for with from as is are was were be been being it its this that these
those he she they we you i his her their our your my me him them us not no so than then there here which who whom whose what
when where why how all any some such one two also only very more most much many can could would should shall will may might
must do does did done have has had into out up down over under again once about after before because while through upon
own same other each few nor too just even itself himself themselves s""".split())
def words(t): return [w for w in re.findall(r"[a-z]+", t.lower()) if len(w) > 2 and w not in STOP]

def index(paras):
    df = Counter()
    vec = [Counter(words(p)) for p in paras]
    for v in vec: df.update(set(v))
    n = len(paras)
    out = []
    for v in vec:
        w = {k: c * math.log(n / df[k]) for k, c in v.items()}
        norm = math.sqrt(sum(x * x for x in w.values())) or 1
        out.append({k: x / norm for k, x in w.items()})
    return out

def best(t, qv, n=280):
    """在对应段里挑与本段最相关的一两句"""
    sents = [x.strip() for x in re.split(r"(?<=[.?!])\s+(?=[A-Z“\"])", re.sub(r"\s+", " ", t)) if x.strip()]
    def sc(x): return sum(qv.get(w, 0) for w in set(words(x)))
    k = max(range(len(sents)), key=lambda k: sc(sents[k]) + (0.6 * sc(sents[k + 1]) if k + 1 < len(sents) else 0))
    out = sents[k]
    if k + 1 < len(sents) and len(out) + len(sents[k + 1]) < n: out += " " + sents[k + 1]
    return ("… " if k else "") + excerpt(out, n)

def excerpt(t, n=260):
    t = re.sub(r"\s+", " ", t).strip()
    if len(t) <= n: return t
    cut = max(t.rfind(". ", 0, n), t.rfind("? ", 0, n), t.rfind("! ", 0, n))
    return t[:cut + 1] if cut > 120 else t[:n].rsplit(" ", 1)[0] + "…"

def cross(src, dst, scenes, targets, label, other):
    sp, _ = load(src); dp, dsec = load(dst)
    both = index(sp + dp); sv, dv = both[:len(sp)], both[len(sp):]
    items = {}
    for sc in scenes:
        i = sc["en"]
        allowed = targets(i)
        cand = [j for j in range(len(dp)) if dsec[j] in allowed and len(dp[j]) > 200]
        j = max(cand, key=lambda j: sum(x * dv[j].get(k, 0) for k, x in sv[i].items()))
        items[str(i)] = f"互见《{other}》{label(dsec[j])}（英译第 {j} 段）：{best(dp[j], sv[i])}"
    return items

def d_targets(i): return next(t for (a, b), t in D2L if a <= i <= b)
dreams = {"id": "freud-dreams-en", "sources": [
    {"name": "评注要点（AI 解读）", "note": "由 AI 为本段写的要点，不是弗洛伊德原话，以原文为准。目前覆盖第二章和第七章。",
     "items": {str(s["en"]): s["analysis"] for s in DREAMS}},
    {"name": "《精神分析引论》互注", "author": "弗洛伊德《精神分析引论》（1916–1917），1920 年英译",
     "note": "先按主题限定引论里讲同一问题的几讲，再按词频相似度自动挑出最接近的一段，摘录其中最相关的句子；对应可能不够精确，以两书原文为准。",
     "items": cross("freud-dreams-en", "freud-lectures-en", DREAMS, d_targets, lambda k: LECT_ZH[k], "精神分析引论")}]}
lectures = {"id": "freud-lectures-en", "sources": [
    {"name": "评注要点（AI 解读）", "note": "由 AI 为本段写的要点，不是弗洛伊德原话，以原文为准。目前覆盖第二至第四讲。",
     "items": {str(s["en"]): s["analysis"] for s in LECTURES}},
    {"name": "《梦的解析》互注", "author": "弗洛伊德《梦的解析》（1900），1913 年布里尔英译",
     "note": "在《梦的解析》第二至第七章里按词频相似度自动挑出最接近的一段，摘录其中最相关的句子；对应可能不够精确，以两书原文为准。",
     "items": cross("freud-lectures-en", "freud-dreams-en", LECTURES, lambda i: L2D, lambda k: DREAM_ZH[k], "梦的解析")}]}
for d in (dreams, lectures):
    json.dump(d, open(os.path.join(ROOT, "comments", f"{d['id']}.json"), "w"), ensure_ascii=False, separators=(",", ":"))
    print(d["id"], [(s["name"], len(s["items"])) for s in d["sources"]])
