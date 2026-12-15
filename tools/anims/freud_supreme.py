"""弗洛伊德两本书的至高级段落：每段一个手写动画 + 形式化公式 + 分析。分文件写，这里汇总。"""
from freud_s1 import F1   # 梦的解析 第二章：释梦的方法、伊尔玛之梦
from freud_s2 import F2   # 梦的解析 第七章开头、（a）梦的遗忘

from freud_s3 import F3   # 梦的解析 第七章（b）退行
from freud_s4 import F4   # 梦的解析 第七章（c）愿望满足
from freud_s5 import F5   # 梦的解析 第七章（d）惊醒、梦的功能、焦虑梦
from freud_s6 import F6   # 梦的解析 第七章（e）初级过程与次级过程、压抑
from freud_s7 import F7   # 梦的解析 第七章（f）无意识与意识、梦的现实
DREAMS = F1 + F2 + F3 + F4 + F5 + F6 + F7
from freud_l1 import L1   # 精神分析引论 第二讲 失误动作
from freud_l2 import L2   # 精神分析引论 第三讲 失误动作（续）
from freud_l3 import L3   # 精神分析引论 第四讲 失误动作（完）
LECTURES = L1 + L2 + L3
