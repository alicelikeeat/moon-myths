"""《纯粹理性批判》至高级段落：每段一个手写动画 + 形式化公式 + 数学分析。
按 Meiklejohn 英译的段号写（en=…）；德文段号由 tools/align/kant-en-de.json 自动换算，必要时用 de=… 手动指定。
各部分分文件写，这里汇总。"""
from kant_s1 import S1   # 导论
from kant_s2 import S2   # 先验感性论
from kant_s3 import S3   # 先验逻辑导言、概念分析论
from kant_s4 import S4   # 范畴表考察、先验演绎（上）
from kant_s5 import S5   # 先验演绎（下）、图型法、原理体系导言
from kant_s6 import S6   # 最高原理、公理、预测、类比（一、二）
from kant_s7 import S7   # 第三类比、公设、驳斥唯心论、现象与本体、反思概念
from kant_s8 import S8   # 辩证论导论、理念、谬误推理
from kant_s19 import S19  # 两版序言
from kant_s18 import S18  # 法规（下）、建筑术、历史
from kant_s17 import S17  # 训练（论战、假设、证明）、法规（上）
from kant_s16 import S16  # 附录（下）、方法论导言、训练（独断、论战开头）
from kant_s15 import S15  # 思辨神学批判、附录（上）
from kant_s14 import S14  # 三种证明：本体论、宇宙论、自然神学（上）
from kant_s13 import S13  # 自由的阐明、第四背反、理想、上帝证明导论
from kant_s12 import S12  # 批判的解决（下）、调节性原理、自由与自然
from kant_s11 import S11  # 理性的利益、怀疑的展示、先验唯心论、批判的解决（上）
from kant_s10 import S10  # 第二至第四冲突
from kant_s9 import S9   # 谬误推理（下）、宇宙论理念、反论、第一冲突

SUPREME = S1 + S2 + S3 + S4 + S5 + S6 + S7 + S8 + S9 + S10 + S11 + S12 + S13 + S14 + S15 + S16 + S17 + S18 + S19
