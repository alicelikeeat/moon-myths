import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from anim import *

# 《纯粹理性批判》精讲段落：德文原文与 Meiklejohn 英译各定位一次
# 用法：python3 kant.py de|en
LANG = sys.argv[1] if len(sys.argv) > 1 else "de"

import json as _json
from kant_supreme import SUPREME
_ALIGN = _json.load(open(os.path.join(ROOT, "tools", "align", "kant-en-de.json")))
_SUP_EN = {s["en"] for s in SUPREME}
_USED = set()
_PARAS = [p for s in _json.load(open(os.path.join(ROOT, "texts", f"kant-cpr-{LANG}.json")))["sections"] for p in s["paragraphs"]]

def K(de, en, title, els, beats, cap=None):
    if en in _SUP_EN:                 # 已升级为至高级
        return
    idx = de if LANG == "de" else en
    if idx is not None:
        _USED.add(idx)
        scene(idx, title, els, beats, cap)

# —— 序言与导论 ——
K(19, 108, "哥白尼式革命", [
    N("obj", 0.3, 0.45, "对象", "silver", 18), N("mind", 0.7, 0.45, "认识", "gold", 18),
    A("a", "mind", "obj", "符合", "dim", at=0), A("b", "obj", "mind", "符合", "gold", at=1)],
    [beat("以往：认识必须符合对象"), beat("试试反过来：对象必须符合我们的认识", hide=["a"]),
     beat("就像哥白尼让观察者绕着转", 7.5, set={"obj": {"x": 0.7, "y": 0.2, "r": 10}, "mind": {"x": 0.5}}, pulse=["mind"])],
    "思维方式的革命")
K(26, 118, "扬弃知识，为信仰留地盘", [
    R("know", 0.35, 0.48, 70, "知识（经验）", "silver"),
    R("faith", 0.68, 0.48, 70, "信仰", "gold", at=1, dash=True),
    T("t", 0.5, 0.86, "上帝 · 自由 · 不朽", "gold", 13, at=2)],
    [beat("理性想越过经验去认识上帝、自由、不朽"), beat("划定知识的界限", set={"know": {"r": 60}}),
     beat("界限之外，为信仰留出位置", 7.5, pulse=["faith"])], "Ich mußte das Wissen aufheben")
K(33, 129, "一切知识始于经验", [
    P("sense", 0.25, 0.48, 50, 30, "silver", label="经验"),
    N("know", 0.7, 0.48, "知识", "gold", 16, at=1),
    A("a", "sense", "know", "开始", "gold", at=1),
    T("t", 0.5, 0.84, "但并非都出于经验", "violet", 14, at=2)],
    [beat("经验唤醒认识"), beat("时间上，一切知识都从经验开始"), beat("开始于经验 ≠ 来源于经验", 7.5)], "mit der Erfahrung anfangen")
K(44, 141, "轻盈的鸽子", [
    N("dove", 0.3, 0.6, "鸽子", "silver", 12),
    T("air", 0.5, 0.86, "空气阻力", "dim", 12),
    R("vac", 0.7, 0.3, 50, "真空？", "violet", at=1, dash=True)],
    [beat("鸽子在空气中飞，感到阻力", set={"dove": {"x": 0.4, "y": 0.5}}),
     beat("它以为在真空里会飞得更好", set={"dove": {"x": 0.7, "y": 0.3}}),
     beat("没有空气，它根本飞不起来：柏拉图离开了经验", 7.5, set={"dove": {"y": 0.8, "color": "dim"}})], "Die leichte Taube")
K(45, 142, "分析判断与综合判断", [
    R("S", 0.3, 0.5, 60, "主词概念", "silver"),
    N("p1", 0.3, 0.5, "广延", "gold", 10, at=0),
    N("p2", 0.78, 0.5, "重量", "violet", 12, at=1)],
    [beat("分析判断：谓词已包含在主词中（物体都有广延）"), beat("综合判断：谓词在主词之外（物体有重量）"),
     beat("分析只是说明，综合才扩展知识", 7.5, set={"p2": {"x": 0.42, "y": 0.4}}, pulse=["p2"])], "Erläuterung · Erweiterung")
K(51, 148, "7 + 5 = 12 是综合的", [
    N("a", 0.25, 0.4, "7", "silver", 16), N("b", 0.45, 0.4, "5", "silver", 14),
    P("dots", 0.72, 0.42, 45, 12, "gold", at=1),
    N("c", 0.72, 0.42, "12", "gold", 18, at=2)],
    [beat("7 和 5 的概念里，找不到 12"), beat("必须借助直观：一个一个地数上去"),
     beat("所以数学判断是先天综合判断", 7.5, set={"dots": {"opacity": 0}}, pulse=["c"])], "anschaulich")
K(56, 152, "先天综合判断如何可能", [
    N("syn", 0.3, 0.45, "综合", "silver", 14), N("apr", 0.7, 0.45, "先天", "silver", 14),
    N("q", 0.5, 0.45, "?", "gold", 18, at=1)],
    [beat("既能扩展知识，又普遍必然"), beat("这样的判断如何可能？", set={"syn": {"x": 0.42}, "apr": {"x": 0.58}}),
     beat("整部《批判》的总问题", 7.5, pulse=["q"])], "Wie sind synthetische Urteile a priori möglich?")
K(73, 167, "两个枝干：感性与知性", [
    N("root", 0.5, 0.82, "共同的根（未知）", "dim", 12),
    N("s", 0.28, 0.35, "感性：对象被给予", "silver", 14, at=1), N("u", 0.72, 0.35, "知性：对象被思维", "gold", 14, at=1),
    A("a", "root", "s", "", "silver", at=1), A("b", "root", "u", "", "gold", at=1)],
    [beat("人类知识有两个枝干"), beat("感性给予对象，知性思维对象"), beat("它们或许出自一个我们不知道的共同根", 7.5, pulse=["root"])], "zwei Stämme")
# —— 先验感性论 ——
K(76, 170, "感性：接受表象的能力", [
    N("thing", 0.15, 0.45, "物", "dim", 14),
    N("me", 0.65, 0.45, "感性", "gold", 18),
    P("imp", 0.4, 0.45, 25, 15, "silver", at=1), T("tc", 0.4, 0.25, "刺激", "dim", 12, at=1)],
    [beat("对象刺激我们"), beat("我们以被动的方式接受表象", set={"imp": {"x": 0.6}}), beat("通过感性，对象被给予我们：直观", 7.5, pulse=["me"])], "Rezeptivität")
K(84, 178, "空间不是经验概念", [
    N("a", 0.3, 0.45, "A", "silver", 12), N("b", 0.7, 0.45, "B", "silver", 12),
    B("space", 0.5, 0.45, "空间", 0.8, 0.35, "gold", at=1)],
    [beat("要把事物表象为彼此并列、在我之外"), beat("必须先有空间表象作为基础"), beat("空间不是从经验中抽出来的", 7.5, pulse=["space"])], "kein empirischer Begriff")
K(85, 179, "空间是必然的表象", [
    B("space", 0.5, 0.48, "空间", 0.7, 0.45, "gold"),
    N("o", 0.5, 0.48, "物", "silver", 14)],
    [beat("空间里有物体"), beat("可以设想空间里什么都没有", set={"o": {"opacity": 0}}), beat("却无法设想没有空间", 7.5, set={"space": {"opacity": 1}}, pulse=["space"])], "notwendige Vorstellung a priori")
K(104, 197, "时间是内感官的形式", [
    B("line", 0.5, 0.55, "", 0.8, 0.015, "gold"),
    N("r1", 0.2, 0.55, "表象", "silver", 9), N("r2", 0.45, 0.55, "表象", "silver", 9, at=1), N("r3", 0.7, 0.55, "表象", "silver", 9, at=1),
    N("me", 0.5, 0.25, "内心", "gold", 14, at=2)],
    [beat("时间像一条线"), beat("一切内心状态都排列在其上"), beat("时间是我们直观自己的形式", 7.5, pulse=["me"])], "Form des inneren Sinnes")
K(128, 223, "思维无内容则空，直观无概念则盲", [
    N("c", 0.27, 0.45, "概念", "gold", 16), N("i", 0.73, 0.45, "直观", "silver", 16),
    T("e", 0.27, 0.65, "空", "dim", 15, at=1), T("b", 0.73, 0.65, "盲", "dim", 15, at=1),
    N("k", 0.5, 0.45, "知识", "gold", 20, at=2)],
    [beat("概念与直观"), beat("单有概念是空的，单有直观是盲的"),
     beat("两者结合，才有知识", 7.5, set={"c": {"x": 0.42, "opacity": 0.4}, "i": {"x": 0.58, "opacity": 0.4}}, hide=["e", "b"])],
    "Gedanken ohne Inhalt sind leer")
# —— 先验分析论 ——
K(160, 250, "判断表", [
    B("q", 0.27, 0.32, "量", 0.36, 0.1, "silver"), B("ql", 0.73, 0.32, "质", 0.36, 0.1, "silver"),
    B("r", 0.27, 0.6, "关系", 0.36, 0.1, "silver", at=1), B("m", 0.73, 0.6, "模态", 0.36, 0.1, "silver", at=1),
    T("t", 0.5, 0.82, "4 组 × 3 = 12 种判断形式", "gold", 13, at=2)],
    [beat("判断的形式：量、质"), beat("关系、模态"), beat("每组三项", 7.5)], "Funktion des Denkens")
K(176, 267, "范畴表", [
    B("q", 0.27, 0.3, "单一 · 多数 · 全体", 0.42, 0.1, "silver"), B("ql", 0.73, 0.3, "实在 · 否定 · 限制", 0.42, 0.1, "silver"),
    B("r", 0.27, 0.58, "实体 · 因果 · 交互", 0.42, 0.1, "gold", at=1), B("m", 0.73, 0.58, "可能 · 存在 · 必然", 0.42, 0.1, "silver", at=1),
    T("t", 0.5, 0.8, "第三项 = 前两项的结合", "gold", 13, at=2)],
    [beat("量的范畴与质的范畴"), beat("关系与模态的范畴"), beat("知性的十二个纯粹概念", 7.5, pulse=["r"])], "Tafel der Kategorien")
K(212, 304, "“我思”必须能够伴随我的一切表象", [
    N("i", 0.5, 0.3, "我思", "gold", 18),
    N("r1", 0.2, 0.68, "表象", "silver", 10), N("r2", 0.4, 0.75, "表象", "silver", 10), N("r3", 0.6, 0.75, "表象", "silver", 10), N("r4", 0.8, 0.68, "表象", "silver", 10),
    A("a1", "i", "r1", "", "gold", at=1), A("a2", "i", "r2", "", "gold", at=1), A("a3", "i", "r3", "", "gold", at=1), A("a4", "i", "r4", "", "gold", at=1)],
    [beat("许多表象"), beat("“我思”能够伴随每一个"), beat("否则它们就不是“我的”表象", 7.5, pulse=["i"])], "Ich denke")
K(215, 307, "统觉的必然统一", [
    P("many", 0.5, 0.5, 100, 40, "silver"),
    N("i", 0.5, 0.5, "统觉", "gold", 16, at=1)],
    [beat("直观中的杂多"), beat("被综合在一个自我意识里", set={"many": {"r": 35, "color": "gold"}}), beat("这是一切知识的最高原理", 7.5, pulse=["i"])], "synthetische Einheit der Apperzeption")
K(287, 377, "图型：隐藏在灵魂深处的技艺", [
    B("cat", 0.5, 0.2, "范畴", 0.3, 0.09, "gold"),
    B("sch", 0.5, 0.48, "图型（时间规定）", 0.42, 0.1, "violet", at=1),
    P("app", 0.5, 0.78, 60, 25, "silver", label=""),
    A("a", "cat", "sch", "", "gold", at=1), A("b", "sch", "app", "", "gold", at=2)],
    [beat("纯粹概念与感性直观完全异质"), beat("需要第三者：先验图型"), beat("想象力的这门技艺，藏在人类灵魂深处", 7.5, pulse=["sch"])], "verborgene Kunst")
K(321, 407, "经验可能性的条件，也是对象的条件", [
    R("exp", 0.35, 0.48, 70, "经验的条件", "gold"), R("obj", 0.65, 0.48, 70, "对象的条件", "silver", at=1)],
    [beat("经验之所以可能的条件"), beat("对象之所以可能的条件"), beat("二者是同一套条件：先天综合判断由此可能", 7.5, set={"exp": {"x": 0.5, "label": "经验的条件 = 对象的条件"}, "obj": {"x": 0.5, "label": ""}})], "oberster Grundsatz")
K(331, 419, "直观的公理：外延量", [
    Bar("b1", 0.25, 0.75, 0.15, "部分", 0.12, "silver"), Bar("b2", 0.45, 0.75, 0.3, "", 0.12, "silver", at=1), Bar("b3", 0.65, 0.75, 0.45, "整体", 0.12, "gold", at=2)],
    [beat("一切直观都是外延量"), beat("由部分逐次相加"), beat("部分的表象先于整体的表象", 7.5)], "extensive Größen")
K(338, 428, "知觉的预测：强度量", [
    N("s", 0.5, 0.45, "感觉", "gold", 4),
    T("t", 0.5, 0.82, "从 0 连续增加到任意程度", "primary", 12, at=1)],
    [beat("感觉有强度：一个度", set={"s": {"r": 10}}), beat("从无到有，连续变化", set={"s": {"r": 30}}), beat("中间可以无限细分", 7.5, set={"s": {"r": 18}})], "intensive Größe, d.i. einen Grad")
K(362, 453, "第一类比：实体常住", [
    N("sub", 0.5, 0.5, "实体", "gold", 18),
    N("a", 0.2, 0.3, "状态", "silver", 9), N("b", 0.8, 0.3, "状态", "violet", 9, at=1), N("c", 0.2, 0.75, "状态", "silver", 9, at=2)],
    [beat("现象在变化", set={"a": {"opacity": 0.3}}), beat("变的是状态", set={"b": {"opacity": 0.3}}), beat("实体常住，其量不增不减", 7.5, pulse=["sub"])], "beharrt die Substanz")
K(373, 466, "第二类比：因果律", [
    N("c", 0.25, 0.45, "原因", "gold", 15), N("e", 0.75, 0.45, "结果", "silver", 15, at=1),
    A("a", "c", "e", "按规则相继", "gold", at=1)],
    [beat("一个事件"), beat("必有某物在先，它按规则跟随其后"), beat("时间顺序的客观性来自因果律", 7.5)], "Ursache und Wirkung")
K(405, 497, "第三类比：交互作用", [
    N("a", 0.3, 0.4, "实体", "silver", 14), N("b", 0.7, 0.4, "实体", "silver", 14), N("c", 0.5, 0.72, "实体", "silver", 14),
    A("ab", "a", "b", "", "gold", at=1), A("ba", "b", "a", "", "gold", at=1), A("bc", "b", "c", "", "gold", at=2), A("ca", "c", "a", "", "gold", at=2)],
    [beat("同时存在的诸实体"), beat("彼此作用"), beat("处于普遍的交互作用之中", 7.5)], "Wechselwirkung")
K(418, 509, "经验思维的公设", [
    B("p", 0.5, 0.3, "可能：合乎经验的形式条件", 0.7, 0.1, "silver"),
    B("w", 0.5, 0.5, "现实：与知觉相联系", 0.7, 0.1, "silver", at=1),
    B("n", 0.5, 0.7, "必然：按经验的普遍条件规定", 0.7, 0.1, "gold", at=2)],
    [beat("可能"), beat("现实"), beat("必然", 7.5, pulse=["n"])], "Postulate des empirischen Denkens")
K(432, 525, "驳斥唯心论", [
    N("me", 0.3, 0.45, "我在时间中的存在", "silver", 14),
    N("out", 0.72, 0.45, "空间中的外物", "gold", 14, at=1),
    A("a", "me", "out", "需要持存者", "gold", at=1)],
    [beat("我意识到自己在时间中的存在"), beat("这需要某种持存的东西"), beat("它只能在我之外：外物存在", 7.5, pulse=["out"])], "Widerlegung des Idealismus")
K(453, 543, "真理之岛", [
    N("isl", 0.5, 0.5, "真理之岛", "gold", 30),
    P("sea", 0.5, 0.5, 130, 40, "blue", at=1, label=""),
    T("t", 0.5, 0.86, "四周是幻相的大海", "violet", 13, at=1)],
    [beat("纯粹知性的领地：一座岛"), beat("被广阔而风暴般的海洋包围"), beat("雾堤与浮冰，都像新大陆的幻象", 7.5, pulse=["isl"])], "das Land der Wahrheit")
K(465, 554, "本体：消极意义", [
    R("ph", 0.5, 0.5, 70, "现象", "silver"),
    R("nm", 0.5, 0.5, 115, "本体（界限概念）", "gold", at=1, dash=True)],
    [beat("我们能认识的是现象"), beat("本体只是一个界限概念"), beat("限制感性的僭越，而非扩展知识", 7.5)], "Noumenon")
# —— 先验辩证论 ——
K(517, 606, "先验幻相", [
    N("r", 0.5, 0.6, "理性", "gold", 16),
    N("u", 0.5, 0.22, "无条件者", "violet", 14, at=1),
    A("a", "r", "u", "越过经验", "violet", at=1, dash=True)],
    [beat("理性追求越来越高的条件"), beat("误把主观原理当成客观的"), beat("这种幻相即使看穿了也不会消失", 7.5, pulse=["u"])], "transzendentaler Schein")
K(663, 751, "第一个二律背反：世界有无开端", [
    B("th", 0.27, 0.35, "正题：有开端、有界限", 0.44, 0.11, "silver"),
    B("an", 0.73, 0.35, "反题：无开端、无界限", 0.44, 0.11, "violet", at=1),
    T("t", 0.5, 0.75, "两边都能证明，两边都导致矛盾", "gold", 12, at=2)],
    [beat("世界在时间上有开端，空间上有界限"), beat("世界没有开端，也没有界限"), beat("理性和自己发生了冲突", 7.5)], "Antinomie")
K(683, 773, "第二个二律背反：单纯部分", [
    N("whole", 0.5, 0.45, "复合物", "silver", 30),
    N("p1", 0.4, 0.45, "", "gold", 6, at=1), N("p2", 0.6, 0.45, "", "gold", 6, at=1)],
    [beat("一切复合实体"), beat("正题：由单纯部分组成", set={"whole": {"opacity": 0.3}}), beat("反题：没有单纯的东西，可以无限分割", 7.5, set={"p1": {"r": 3}, "p2": {"r": 3}})], "einfache Teile")
K(697, 789, "第三个二律背反：自由与必然", [
    N("a", 0.2, 0.45, "", "silver", 10), N("b", 0.4, 0.45, "", "silver", 10), N("c", 0.6, 0.45, "", "silver", 10),
    A("ab", "a", "b"), A("bc", "b", "c"),
    N("f", 0.85, 0.45, "自由", "gold", 14, at=1)],
    [beat("反题：一切按自然法则发生"), beat("正题：还有出于自由的因果性", pulse=["f"]), beat("康德的解答：现象中必然，物自体中可能自由", 7.5)], "Kausalität durch Freiheit")
K(710, 805, "第四个二律背反：必然存在者", [
    N("w", 0.5, 0.55, "世界", "silver", 20),
    N("n", 0.5, 0.2, "必然存在者？", "gold", 14, at=1),
    A("a", "w", "n", "", "gold", at=1, dash=True)],
    [beat("世界中的一切都是偶然的"), beat("正题：有绝对必然的存在者"), beat("反题：没有", 7.5, set={"n": {"opacity": 0.3}})], "schlechthin notwendiges Wesen")
K(927, 1016, "存在不是实在的谓词", [
    B("c1", 0.27, 0.45, "100 塔勒（想象）", 0.42, 0.13, "silver"),
    B("c2", 0.73, 0.45, "100 塔勒（现实）", 0.42, 0.13, "gold", at=1),
    T("t", 0.5, 0.75, "概念内容完全一样", "primary", 13, at=2)],
    [beat("想象中的一百塔勒"), beat("现实中的一百塔勒"), beat("“存在”没有给概念增加任何东西：本体论证明失败", 7.5)], "Sein ist offenbar kein reales Prädikat")
K(994, 1082, "理念的调节性使用：想象的焦点", [
    N("f", 0.5, 0.2, "焦点（理念）", "gold", 12),
    N("k1", 0.2, 0.75, "知识", "silver", 10), N("k2", 0.5, 0.8, "知识", "silver", 10), N("k3", 0.8, 0.75, "知识", "silver", 10),
    A("a", "k1", "f", "", "gold", at=1, dash=True), A("b", "k2", "f", "", "gold", at=1, dash=True), A("c", "k3", "f", "", "gold", at=1, dash=True)],
    [beat("理念不是构成对象的"), beat("它像一个想象的焦点"), beat("引导知识趋向最大的统一", 7.5, pulse=["f"])], "focus imaginarius")
# —— 方法论 ——
K(1181, None, "三个问题", [
    N("a", 0.2, 0.45, "我能知道什么？", "silver", 14), N("b", 0.5, 0.45, "我应当做什么？", "silver", 14, at=1),
    N("c", 0.8, 0.45, "我可以希望什么？", "gold", 14, at=2)],
    [beat("思辨的问题"), beat("实践的问题"), beat("既是实践的又是理论的", 7.5, pulse=["c"])], "Was kann ich wissen?")
K(1262, 1338, "唯有批判之路尚开", [
    N("dog", 0.2, 0.4, "独断论", "violet", 13), N("sk", 0.5, 0.4, "怀疑论", "silver", 13, at=1),
    N("cr", 0.8, 0.4, "批判", "gold", 16, at=2),
    A("a", "dog", "sk", "", "dim", at=1), A("b", "sk", "cr", "", "gold", at=2)],
    [beat("独断的道路"), beat("怀疑的道路"), beat("唯有批判的道路还开着", 7.5, pulse=["cr"])], "Der kritische Weg ist allein noch offen")

# —— 至高级：逐段手写的动画 + 公式 + 数学分析（按英译段号写，德文按对齐表定位）——
for s_ in SUPREME:
    idx = s_["en"] if LANG == "en" else s_.get("de", _ALIGN[s_["en"]])
    if idx is None or idx < 0 or idx in _USED or len(_PARAS[idx]) < 40:       # 德文段落比英译少，几段英译可能落在同一段德文上
        continue
    _USED.add(idx)
    scene(idx, s_["title"], s_["els"], s_["beats"], s_.get("cap"), formula=s_.get("formula"), steps=s_.get("steps"),
          analysis=s_.get("analysis"), symbols=s_.get("symbols"), tier="supreme")

save("kant-cpr-de" if LANG == "de" else "kant-cpr-en")
