"""《梦的解析》动画：至高级段落（Brill 英译段号）+ 其余段落自动生成。
    python3 tools/anims/freud_dreams.py
德文第四版的段落另由 basic_all.py 自动生成普通动画（两版段落不一一对应）。"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from anim import *
from freud_supreme import DREAMS

for s_ in DREAMS:
    scene(s_["en"], s_["title"], s_["els"], s_["beats"], s_.get("cap"), formula=s_.get("formula"), steps=s_.get("steps"),
          analysis=s_.get("analysis"), symbols=s_.get("symbols"), tier="supreme")

save("freud-dreams-en")
