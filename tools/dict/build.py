"""文言字典：点《论语》原文里的字，弹出它在这一章的意思。

    python3 tools/dict/build.py

来源是朱熹《论语集注》在每一章下面给的训诂（tools/dict/jizhu.py 提取），只用于这一章。
不把别章的解释借过来：试过“全书出现不超过 3 章、集注只有一种解释”的字也借用，
人工核对 70 条里约一半在别章意思不同（如“攝”“貫”“權”“匡”），所以不做。
输出 dict/lunyu-zh.json，按段落指纹索引。
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from jizhu import ROOT, clean, fingerprint, glosses

rows = glosses()
items, n = {}, 0
for i, p, gs in rows:
    if gs:
        src = clean(p)
        items[fingerprint(p)] = sorted(({"c": c, "g": g} for c, g in gs), key=lambda e: src.find(e["c"]))
        n += len(gs)

out = {"textId": "lunyu-zh", "source": "朱熹《论语集注》", "count": len(items), "total": len(rows), "items": items}
os.makedirs(os.path.join(ROOT, "dict"), exist_ok=True)
json.dump(out, open(os.path.join(ROOT, "dict", "lunyu-zh.json"), "w"), ensure_ascii=False, separators=(",", ":"))
print(f"lunyu-zh: {len(items)} / {len(rows)} 章，{n} 条字义")
