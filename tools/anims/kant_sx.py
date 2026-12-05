"""至高级段落的写法：S(en段号, 标题, 元素, 节拍, 题注, 公式, 分步, 数学分析, 符号读法)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from anim import N, B, R, T, A, P, Bar, beat   # noqa: F401


def S(en, title, els, beats, cap, formula, steps, analysis, symbols=None, de=None):
    n = len(steps or [])
    for b in beats:                      # 节拍多于公式分段时，停在最后一段
        if "f" in b and n:
            b["f"] = min(b["f"], n - 1)
    moves = getattr(els, "moves", None)  # 母题自带的镜头调度：并入对应的节拍
    if moves and beats:
        for b, m in moves.items():
            bt = beats[min(b, len(beats) - 1)]
            for k, v in (m.get("set") or {}).items():
                bt.setdefault("set", {}).setdefault(k, {}).update(v)
            for k in ("pulse", "hide"):
                if m.get(k):
                    bt[k] = list(dict.fromkeys((bt.get(k) or []) + m[k]))
        els = list(els)
    for e in els:                        # 底部留给题注
        if e["kind"] == "text" and e.get("y", 0) > 0.88:
            e["y"] = 0.88
    d = dict(en=en, title=title, els=els, beats=beats, cap=cap, formula=formula, steps=steps,
             analysis=analysis, symbols=symbols)
    if de is not None:
        d["de"] = de
    return d
