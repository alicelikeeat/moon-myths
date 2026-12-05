"""视觉母题库：two / stack / chain 不再是静态排版，而是带镜头调度的小剧场。
每个母题有几种变体，按标题文字的哈希挑选，避免相邻段落画面雷同。
母题返回 Motif（元素列表 + 每拍的位移 / 强调），由 kant_sx.S 合并进节拍。
颜色语义：gold 理性·无条件 / silver 经验·现象（渲染为蓝）/ violet 理念·假象 / red 谬误。
"""
import zlib
from kant_sx import *


class Motif(list):
    """元素列表，外加 moves = {拍: {"set": {...}, "pulse": [...], "hide": [...]}}"""
    def __init__(self, els, moves=None):
        super().__init__(els)
        self.moves = moves or {}


def _pick(key, n):
    return zlib.crc32(key.encode("utf-8")) % n


# ── 两项对照 ─────────────────────────────────────────────
def two(a, b, ca="silver", cb="gold", t=None, ct="violet"):
    v = _pick(a + "|" + b, 4)
    tx = [T("t", 0.5, 0.82, t, ct, 12, at=2)] if t else []
    if v == 0:
        # 天平：两端各放一项，第三拍胜出的一端沉下去
        els = [B("beam", 0.5, 0.47, "", 0.52, 0.012, "silver"),
               N("pv", 0.5, 0.52, "", "silver", 5),
               N("a", 0.24, 0.4, a, ca, 15), N("b", 0.76, 0.4, b, cb, 15, at=1)] + tx
        return Motif(els, {2: {"set": {"b": {"y": 0.47}, "a": {"y": 0.34}}, "pulse": ["b"]}})
    if v == 1:
        # 分离：两者先重叠在中间，再被拉开，中间留下一道裂隙
        els = [N("a", 0.5, 0.42, a, ca, 15), N("b", 0.52, 0.44, b, cb, 15, at=1),
               A("gap", "a", "b", "", "violet", at=2, dash=True)] + tx
        return Motif(els, {1: {"set": {"a": {"x": 0.26}, "b": {"x": 0.74, "y": 0.42}}},
                           2: {"pulse": ["b"]}})
    if v == 2:
        # 界门：一道竖直的界限隔开两边
        els = [Bar("wall", 0.5, 0.66, 0.42, "", 0.012, "violet"),
               N("a", 0.25, 0.42, a, ca, 15), N("b", 0.75, 0.42, b, cb, 15, at=1),
               R("halo", 0.75, 0.42, 34, "", cb, at=2)] + tx
        return Motif(els, {2: {"pulse": ["b", "halo"]}})
    # 跃迁：从前者推出后者，后者在光环中定格
    els = [N("a", 0.22, 0.46, a, ca, 15), N("b", 0.78, 0.38, b, cb, 16, at=1),
           A("ab", "a", "b", "", cb, at=1),
           P("glow", 0.78, 0.38, 40, 16, cb, at=2)] + tx
    return Motif(els, {2: {"pulse": ["b"]}})


# ── 一个核心 + 两行说明 ───────────────────────────────────
def stack(top, l1, l2, c="gold"):
    v = _pick(top + l1, 3)
    if v == 0:
        # 轨道：核心概念居中，第二拍升起并套上轨道环，第三拍微粒环绕
        els = [N("n", 0.5, 0.4, top, c, 16),
               R("orb", 0.5, 0.32, 44, "", c, at=1, dash=True),
               P("dust", 0.5, 0.32, 58, 18, c, at=2),
               T("t1", 0.5, 0.62, l1, "silver", 12, at=1),
               T("t2", 0.5, 0.76, l2, "violet", 12, at=2)]
        return Motif(els, {1: {"set": {"n": {"y": 0.32}}}, 2: {"pulse": ["n"]}})
    if v == 1:
        # 光带：两条说明像两道光带从两侧滑入
        els = [N("n", 0.5, 0.26, top, c, 16),
               B("b1", 0.08, 0.52, l1, 0.72, 0.085, "silver", at=1, size=12),
               B("b2", 0.92, 0.68, l2, 0.72, 0.085, "violet", at=2, size=12)]
        return Motif(els, {1: {"set": {"b1": {"x": 0.5}}}, 2: {"set": {"b2": {"x": 0.5}}, "pulse": ["n"]}})
    # 基座：核心概念从基座上升起
    els = [Bar("ped", 0.5, 0.7, 0.05, "", 0.34, "silver"),
           N("n", 0.5, 0.6, top, c, 16),
           T("t1", 0.5, 0.76, l1, "silver", 12, at=1),
           T("t2", 0.5, 0.86, l2, "violet", 12, at=2),
           R("crown", 0.5, 0.3, 30, "", c, at=2)]
    return Motif(els, {1: {"set": {"n": {"y": 0.3}}}, 2: {"pulse": ["n", "crown"]}})


# ── 链条 ────────────────────────────────────────────────
def chain(labels, t=None, cs=None):
    n = len(labels)
    v = _pick("".join(labels), 2)
    cols = cs or ["silver"] * n
    els, moves = [], {}
    for i, l in enumerate(labels):
        x = 0.14 + 0.72 * i / max(1, n - 1)
        if v == 0:
            y = 0.45
        else:
            # 拱形：中间高，两端低
            import math
            y = 0.56 - 0.2 * math.sin(math.pi * i / max(1, n - 1))
        at = min(2, i)
        # 新节点先从上一节点的位置出发，再滑到自己的位置
        sx = 0.14 + 0.72 * max(0, i - 1) / max(1, n - 1) if i else x
        els.append(N(f"c{i}", sx, y, l, cols[i], 13, at=at))
        if i:
            els.append(A(f"a{i}", f"c{i-1}", f"c{i}", "", "gold", at=at))
            moves.setdefault(at, {"set": {}})["set"][f"c{i}"] = {"x": x}
    els.append(R("end", 0.86, 0.45 if v == 0 else 0.56, 26, "", cols[-1], at=2))
    moves.setdefault(2, {"set": {}}).setdefault("pulse", []).append(f"c{n-1}")
    if t:
        els.append(T("t", 0.5, 0.82, t, "violet", 12, at=2))
    return Motif(els, moves)
