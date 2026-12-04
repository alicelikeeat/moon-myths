from kant_sx import *

def two(a, b, ca="silver", cb="gold", t=None, ct="violet"):
    els = [N("a", 0.28, 0.42, a, ca, 14), N("b", 0.72, 0.42, b, cb, 14, at=1)]
    if t: els.append(T("t", 0.5, 0.8, t, ct, 12, at=2))
    return els

def stack(top, l1, l2, c="gold"):
    return [N("n", 0.5, 0.32, top, c, 15),
            T("t1", 0.5, 0.56, l1, "silver", 12, at=1),
            T("t2", 0.5, 0.72, l2, "violet", 12, at=2)]

def chain(labels, t=None, cs=None):
    n = len(labels); els = []
    for i, l in enumerate(labels):
        x = 0.14 + 0.72 * i / max(1, n - 1)
        els.append(N(f"c{i}", x, 0.45, l, (cs or ["silver"] * n)[i], 12, at=min(2, i)))
        if i: els.append(A(f"a{i}", f"c{i-1}", f"c{i}", "", "gold", at=min(2, i)))
    if t: els.append(T("t", 0.5, 0.8, t, "violet", 12, at=2))
    return els

