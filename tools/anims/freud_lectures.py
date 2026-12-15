"""《精神分析引论》动画：至高级段落（1920 英译段号）+ 其余段落自动生成。
    python3 tools/anims/freud_lectures.py"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from anim import *
from freud_supreme import LECTURES

for s_ in LECTURES:
    scene(s_["en"], s_["title"], s_["els"], s_["beats"], s_.get("cap"), formula=s_.get("formula"), steps=s_.get("steps"),
          analysis=s_.get("analysis"), symbols=s_.get("symbols"), tier="supreme")

save("freud-lectures-en")
