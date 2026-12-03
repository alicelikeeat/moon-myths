"""《纯粹理性批判》至高级段落：每段一个手写动画 + 形式化公式 + 数学分析。
按 Meiklejohn 英译的段号写（en=…）；德文段号由 tools/align/kant-en-de.json 自动换算，必要时用 de=… 手动指定。
各部分分文件写，这里汇总。"""
from kant_s1 import S1   # 导论
from kant_s2 import S2   # 先验感性论

SUPREME = S1 + S2
