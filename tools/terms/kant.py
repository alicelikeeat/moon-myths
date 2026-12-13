"""《纯粹理性批判》术语卡：标准中文译名 + 德文 + Meiklejohn 英译用词 + 一句白话（AI 解读）。
中文译名以李秋零、邓晓芒两种通行译本为准，两家不同时写成“A（B）”。
每条带德文、英文正则，脚本逐段找出现的术语，写 terms/kant-cpr-{de,en}.json：
  {"terms": [{"zh","de","en","note","tier"}...], "paras": {段号: [术语序号...]}}
tier：1 = 康德特有、出现少的词（优先显示），2 = 重要但常见，3 = 到处都是（只在段里没有更具体的词时显示）。
用法：python3 tools/terms/kant.py
"""
import json, os, re, math
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# (中文, 德文, 英文, 白话说明, tier, 德文正则, 英文正则)
T = [
# —— 总纲 ——
("先天", "a priori", "a priori", "不依赖任何具体经验、却对一切经验都有效的。注意不是“天生的”，而是“逻辑上在经验之先”。", 2, r"\ba priori\b", r"\ba priori\b"),
("后天", "a posteriori", "a posteriori", "要靠具体经验才能知道的，比如“这块石头是重的”。", 2, r"\ba posteriori\b", r"\ba posteriori\b"),
("先验的", "transzendental", "transcendental", "不是讲对象本身，而是讲我们认识对象的先天条件“怎样使经验成为可能”。和“超验的”不是一回事。", 2, r"transzendental", r"transcendental"),
("超验的", "transzendent", "transcendent", "越出一切可能经验的界限，比如灵魂不朽、上帝。康德认为对这些不能有知识。", 1, r"\btranszendent(?!al)\w*", r"\btranscendent(?!al)\w*"),
("内在的", "immanent", "immanent", "使用范围停留在可能经验之内的，与“超验的”相对。", 1, r"\bimmanent\w*", r"\bimmanent\w*"),
("分析判断", "analytisches Urteil", "analytical judgement", "谓词已经包含在主词概念里，只是拆开说出来，比如“物体都有广延”。不增加知识。", 1, r"analytisch\w* Urteil|Urteile? .{0,20}analytisch", r"analytical judgement|analytical proposition"),
("综合判断", "synthetisches Urteil", "synthetical judgement", "谓词在主词概念之外，把新内容加上去，比如“物体都有重量”。能扩展知识。", 1, r"synthetisch\w* Urteil|synthetisch\w* Sätze|synthetisch\w* Satz", r"synthetical judgement|synthetical proposition"),
("先天综合判断", "synthetisches Urteil a priori", "synthetical judgement a priori", "既扩展知识、又普遍必然的判断，如“7+5=12”“凡事必有原因”。全书的问题就是：它们怎样可能？", 1, r"synthetisch\w*[^.]{0,40}a priori", r"synthetical[^.]{0,40}a priori"),
("哥白尼式革命", "Revolution der Denkart", "revolution in the mode of thinking", "不再让认识去符合对象，而让对象符合我们的认识方式，就像哥白尼让观察者转动起来。", 1, r"Revolution der Denkart|Kopernikus", r"Copernicus|revolution in (its|the) mode of thinking"),
("批判", "Kritik", "critique", "不是挑毛病，而是先审查理性本身：它能知道什么、界限在哪里。", 2, r"\bKritik\b", r"\bcritique\b|\bcriticism of pure reason"),
("纯粹的", "rein", "pure", "不掺杂任何经验成分的。“纯粹理性”就是只凭自己、不靠经验的理性。", 3, r"\brein(e|en|er|es)?\b", r"\bpure\b"),
("经验", "Erfahrung", "experience", "感官材料经过知性整理后形成的有规律的知识。康德说知识“始于经验，但不都出于经验”。", 3, r"Erfahrung", r"\bexperience"),
("形而上学", "Metaphysik", "metaphysics", "研究超出经验之物（灵魂、世界整体、上帝）的学问。康德想弄清它能不能成为科学。", 2, r"Metaphysik", r"metaphysic"),
("独断论", "Dogmatismus", "dogmatism", "不先审查理性的能力，就直接用纯粹理性去断言超感官的东西。", 1, r"Dogmatism|dogmatisch", r"dogmati"),
("怀疑论", "Skeptizismus", "scepticism", "因理性的失败而怀疑一切知识。康德认为它是休息站，不是住处。", 1, r"Skeptizism|Skeptik|skeptisch", r"sceptic"),
("经验论", "Empirismus", "empiricism", "认为一切知识都只来自经验，休谟是代表。", 1, r"Empirism|Empirist", r"empiricism|empiricist"),
# —— 先验感性论 ——
("感性", "Sinnlichkeit", "sensibility", "接受印象的能力：对象通过它被给予我们。只能被动接受，不能思考。", 2, r"Sinnlichkeit", r"\bsensibility\b"),
("直观", "Anschauung", "intuition", "直接面对个别对象的表象，比如眼前看到这张桌子。人只有感性直观。", 2, r"Anschauung", r"\bintuition"),
("纯直观", "reine Anschauung", "pure intuition", "直观里不含任何感觉材料的形式，就是空间和时间本身。", 1, r"rein\w* Anschauung", r"pure intuition"),
("智性直观", "intellektuelle Anschauung", "intellectual intuition", "不靠感官、凭思想直接把对象创造出来的直观。人没有，只能设想上帝有。", 1, r"intellektuell\w* Anschauung", r"intellectual intuition"),
("感觉", "Empfindung", "sensation", "对象刺激感官时产生的材料，是直观里经验的部分（颜色、冷热）。", 2, r"Empfindung", r"\bsensation"),
("现象", "Erscheinung", "phenomenon", "事物向我们显现的样子，也就是被空间、时间和范畴加工过的对象。我们只能认识现象。", 2, r"Erscheinung", r"\bphenomen"),
("物自体", "Ding an sich", "thing in itself", "事物不依赖我们认识方式的本来样子。可以思考，但不能认识。", 1, r"Ding(e)? an sich|Dinge an sich selbst", r"things? in (it|them)sel"),
("表象", "Vorstellung", "representation", "心中出现的一切内容的总称：感觉、直观、概念都是表象。", 3, r"Vorstellung", r"\brepresentation"),
("空间", "Raum", "space", "外感官的先天形式：我们把对象看作在彼此之外、在我们之外，全靠它。不是物本身的性质。", 2, r"\bRaum\w*|\bRäum", r"\bspace\b"),
("时间", "Zeit", "time", "内感官的先天形式：一切表象都按先后、同时排列在它里面。", 2, r"\bZeit\b", r"\btime\b"),
("外感官", "äußerer Sinn", "external sense", "让我们表象在外的对象的感官，形式是空间。", 1, r"äußer\w* Sinn", r"external sense"),
("内感官", "innerer Sinn", "internal sense", "让心灵直观自己内部状态的感官，形式是时间。", 1, r"inner\w* Sinn", r"internal sense"),
("先验观念性", "transzendentale Idealität", "transcendental ideality", "空间、时间离开我们的直观就什么也不是：它们不属于物自体。", 1, r"Idealität", r"ideality"),
("经验实在性", "empirische Realität", "empirical reality", "空间、时间对一切经验对象都客观有效，不是幻觉。和先验观念性同时成立。", 1, r"empirisch\w* Realität", r"empirical reality"),
("先验感性论", "transzendentale Ästhetik", "transcendental aesthetic", "研究感性先天原则（空间、时间）的部分。“感性论”和美学无关。", 1, r"Ästhetik", r"aesthetic"),
# —— 先验分析论 ——
("知性", "Verstand", "understanding", "用概念思维对象、作判断的能力。感性给材料，知性给规则。", 2, r"Verstand", r"\bunderstanding\b"),
("概念", "Begriff", "conception", "把许多表象统一在一个普遍规则下的表象，比如“狗”。Meiklejohn 常译作 conception。", 3, r"Begriff", r"\bconception|\bconcept\b"),
("纯粹知性概念", "reiner Verstandesbegriff", "pure conception of the understanding", "知性自己提供、不来自经验的概念，就是范畴。", 1, r"Verstandesbegriff", r"pure conceptions? of the understanding"),
("范畴", "Kategorie", "category", "十二个纯粹知性概念（如实体、因果），是把直观材料想成“对象”的基本格式。", 1, r"Kategori", r"categor"),
("判断", "Urteil", "judgement", "把表象联结起来、断定某物是什么的思维活动。康德从判断形式推出范畴。", 3, r"\bUrteil", r"judgement"),
("判断力", "Urteilskraft", "judgement (faculty)", "把具体情形归到普遍规则之下的能力。规则教不会，只能靠练习。", 1, r"Urteilskraft", r"faculty of judgement"),
("统觉", "Apperzeption", "apperception", "“我思”伴随我一切表象的那种自我意识。它把杂多统一起来，是知识的最高条件。", 1, r"Apperzeption", r"apperception"),
("我思", "Ich denke", "I think", "“我思”必须能够伴随我的一切表象，否则那些表象对我来说就什么也不是。", 1, r"Ich denke", r"\bI think\b"),
("综合", "Synthesis", "synthesis", "把不同表象放到一起、联结成一个整体的行动。没有综合，杂多只是一团乱。", 2, r"Synthesis|Synthes", r"\bsynthesis"),
("杂多", "Mannigfaltiges", "manifold", "直观里给出的许多尚未整理的成分，需要综合才成为一个对象。", 1, r"Mannigfaltig", r"\bmanifold"),
("先验演绎", "transzendentale Deduktion", "transcendental deduction", "证明范畴为什么对经验对象有效的论证。康德说这是全书最难的一章。", 1, r"Deduktion", r"deduction"),
("想象力", "Einbildungskraft", "imagination", "在对象不在场时也能表象它的能力，在感性和知性之间做综合。", 1, r"Einbildungskraft", r"imagination"),
("图型", "Schema", "schema", "范畴和直观之间的“中介”，本质上是时间规定，比如实体的图型是“在时间中持存”。", 1, r"Schema|Schemat", r"schema"),
("图型法", "Schematismus", "schematism", "知性运用图型的程序。康德说它是藏在灵魂深处的一门艺术。", 1, r"Schematism", r"schematism"),
("原理", "Grundsatz", "principle", "知性的先天规则，如“一切变化都有原因”，使自然科学可能。", 2, r"Grundsatz|Grundsätze", r"\bprinciple"),
("直观的公理", "Axiome der Anschauung", "axioms of intuition", "原理之一：一切直观都是广延的量，所以数学能用于经验。", 1, r"Axiom\w* der Anschauung", r"axioms of intuition"),
("知觉的预测", "Antizipationen der Wahrnehmung", "anticipations of perception", "原理之一：一切感觉都有强度的量（度），可以先天预知这一点。", 1, r"Antizipation", r"anticipation"),
("经验的类比", "Analogien der Erfahrung", "analogies of experience", "三条原理：实体持存、因果相继、交互共存，决定事物在时间中的关系。", 1, r"Analogie", r"analog(y|ies) of experience"),
("实体", "Substanz", "substance", "在一切变化中持存不变的东西；量既不增加也不减少。", 1, r"Substanz", r"\bsubstance"),
("因果性", "Kausalität", "causality", "一切发生的事都按规则跟在另一件事之后。康德用它回应休谟。", 2, r"Kausalität|Ursache", r"causality|\bcause\b"),
("交互作用", "Wechselwirkung", "community / reciprocity", "同时存在的实体彼此影响。", 1, r"Wechselwirkung|Gemeinschaft", r"reciprocity|community"),
("经验性思维的公设", "Postulate des empirischen Denkens", "postulates of empirical thought", "规定“可能、现实、必然”在经验中是什么意思的三条原理。", 1, r"Postulat", r"postulate"),
("驳斥唯心论", "Widerlegung des Idealismus", "refutation of idealism", "第二版新增：证明我对自己在时间中的意识，依赖外部持存之物的存在。", 1, r"Widerlegung des Idealism", r"refutation of idealism"),
("本体", "Noumenon", "noumenon", "只能被思维、不能被感性直观的对象。消极意义上就是“不是我们直观对象的物”。", 1, r"Noumen", r"noumen"),
("界限概念", "Grenzbegriff", "limitative conception", "本体概念的作用：标出感性的边界，提醒它别越界。", 1, r"Grenzbegriff", r"limitative conception"),
("反思概念的歧义", "Amphibolie der Reflexionsbegriffe", "amphiboly of conceptions of reflection", "把只属于知性的比较方式错用到现象上，莱布尼茨就犯了这种错。", 1, r"Amphibolie", r"amphiboly"),
# —— 先验辩证论 ——
("理性", "Vernunft", "reason", "追求无条件者、要把知识推到最完整统一的能力。它会自然越界。", 3, r"Vernunft", r"\breason\b"),
("理念", "Idee", "idea", "理性的概念，对象在经验里永远找不到，比如灵魂、世界整体、上帝。", 2, r"\bIdee", r"\bidea\b|\bideas\b"),
("无条件者", "das Unbedingte", "the unconditioned", "一切条件的总体、不再依赖别的条件的东西。理性总在追它。", 1, r"Unbedingt", r"unconditioned"),
("先验幻相", "transzendentaler Schein", "transcendental illusion", "理性自然产生、无法消除的错觉：把主观原则当成关于对象的知识。看穿了也仍会出现。", 1, r"Schein\b|Scheins", r"\billusion"),
("辩证论", "Dialektik", "dialectic", "康德用来指“幻相的逻辑”，揭露理性越界时的推理错误。", 1, r"Dialektik|dialektisch", r"dialectic"),
("谬误推理", "Paralogismus", "paralogism", "从“我思”推出灵魂是实体、单纯、人格同一的错误推理。", 1, r"Paralogism", r"paralogism"),
("理性心理学", "rationale Psychologie", "rational psychology", "想单凭“我思”就证明灵魂本性的学问。康德认为它没有根据。", 1, r"rational\w* Psychologie", r"rational psychology"),
("二律背反", "Antinomie", "antinomy", "关于世界整体的四组正反论题，双方都能“证明”。原因是把现象当成了物自体。", 1, r"Antinomie", r"antinom"),
("正题", "Thesis", "thesis", "二律背反中主张有限、有开端、有自由、有必然存在者的一方。", 1, r"\bThesis\b|Thesen\b", r"\bthesis\b"),
("反题", "Antithesis", "antithesis", "二律背反中主张无限、无开端、一切都按自然律、无必然存在者的一方。", 1, r"Antithesis", r"antithesis"),
("宇宙论理念", "kosmologische Idee", "cosmological idea", "关于世界整体的理念，引出二律背反。", 1, r"kosmologisch", r"cosmological"),
("自由", "Freiheit", "freedom", "不受自然因果决定、自己开始一个因果系列的能力。在现象中找不到，但可以无矛盾地思考。", 2, r"Freiheit", r"\bfreedom|\bliberty"),
("自然必然性", "Naturnotwendigkeit", "natural necessity", "一切现象都按自然律被前一状态决定。", 1, r"Naturnotwendigkeit|Naturgesetz", r"natural necessity|laws? of nature"),
("先验唯心论", "transzendentaler Idealismus", "transcendental idealism", "康德的立场：我们认识的只是现象，空间、时间只是直观形式。它是解开二律背反的钥匙。", 1, r"transzendental\w* Idealism", r"transcendental idealism"),
("调节性原理", "regulatives Prinzip", "regulative principle", "不告诉我们对象是什么，只指引研究该往哪里推进。理念只能这样用。", 1, r"regulativ", r"regulative"),
("构成性原理", "konstitutives Prinzip", "constitutive principle", "能规定对象、构成经验知识的原理，比如因果律。", 1, r"konstitutiv", r"constitutive"),
("纯粹理性的理想", "Ideal der reinen Vernunft", "ideal of pure reason", "被设想为一个个别存在者的理念，也就是作为一切实在总和的上帝。", 1, r"\bIdeal\b|Ideals\b", r"\bideal of pure reason|\bthe ideal\b"),
("最实在的存在者", "ens realissimum", "ens realissimum", "包含一切实在性的存在者，就是理性设想的上帝。", 1, r"realissimum|allerrealst", r"realissimum"),
("本体论证明", "ontologischer Beweis", "ontological proof", "从上帝的概念推出上帝存在。康德反驳：“存在”不是实在的谓词。", 1, r"ontologisch", r"ontological"),
("宇宙论证明", "kosmologischer Beweis", "cosmological proof", "从“有东西存在”推出必然存在者存在。康德说它暗中依靠本体论证明。", 1, r"kosmologisch\w* Beweis", r"cosmological (proof|argument)"),
("自然神学证明", "physikotheologischer Beweis", "physico-theological proof", "从世界的秩序与目的推出设计者。康德尊重它，但说它证明不了全能的上帝。", 1, r"physikotheolog", r"physico-theolog"),
("存在不是实在的谓词", "Sein ist kein reales Prädikat", "being is not a real predicate", "说一个东西“存在”，并没有给它的概念增加任何内容：一百个真实的塔勒和一百个想象的塔勒，概念一样。", 1, r"kein reales Prädikat", r"not a real predicate"),
("上帝", "Gott", "God", "理性神学的对象。康德认为思辨理性既不能证明、也不能否证上帝存在。", 2, r"\bGott", r"\bGod\b|\bSupreme Being"),
("灵魂", "Seele", "soul", "理性心理学的对象：被设想为单纯、持存的思维实体。", 2, r"\bSeele", r"\bsoul\b"),
("不朽", "Unsterblichkeit", "immortality", "灵魂在此生之后继续存在。理论上不能证明，实践上可以希望。", 1, r"Unsterblichkeit", r"immortality"),
# —— 方法论 ——
("理性的训练", "Disziplin der reinen Vernunft", "discipline of pure reason", "对理性越界倾向的约束，告诉它哪些方法在哲学里行不通。", 1, r"Disziplin", r"discipline"),
("法规", "Kanon", "canon", "一种能力正确使用的先天原理总和。纯粹理性的法规只在实践领域。", 1, r"\bKanon", r"\bcanon\b"),
("至善", "das höchste Gut", "summum bonum", "德行与幸福相配的结合，是道德希望的最终对象。", 1, r"höchste\w* Gut", r"summum bonum|supreme good"),
("建筑术", "Architektonik", "architectonic", "把知识组织成体系的技艺：按理念先有整体，再有部分。", 1, r"Architektonik", r"architectonic"),
("意见·知识·信念", "Meinen, Wissen, Glauben", "opinion, knowledge, belief", "认之为真的三个程度：主客观都不充分是意见，都充分是知识，只主观充分是信念。", 1, r"Meinen\b[^.]{0,120}Glauben|Glauben\b[^.]{0,120}Meinen", r"opinion[^.]{0,120}belief|belief[^.]{0,120}opinion"),
("扬弃知识，为信仰留地盘", "das Wissen aufheben, um zum Glauben Platz zu bekommen", "abolish knowledge, to make room for belief", "第二版序言名句：限制思辨理性的僭越，才给道德信念留出位置。", 1, r"Glauben Platz", r"room for belief|make room for"),
]

def paras(l):
    d = json.load(open(f"{ROOT}/texts/kant-cpr-{l}.json"))
    return [p for s in d["sections"] for p in s["paragraphs"]]

def build(lang):
    P = paras(lang)
    pats = [re.compile(t[5 if lang == "de" else 6], re.I if lang == "en" else 0) for t in T]
    hits = [[i for i, rx in enumerate(pats) if rx.search(p)] for p in P]
    df = [sum(i in h for h in hits) for i in range(len(T))]
    out = {}
    for k, h in enumerate(hits):
        if not h: continue
        # 先按 tier，再按全书稀有程度排；每段最多 4 个
        h = sorted(h, key=lambda i: (T[i][4], df[i]))
        best = h[0]
        keep = [i for i in h if T[i][4] < 3 or T[best][4] == 3][:4]
        out[str(k)] = keep
    terms = [{"zh": z, "de": d, "en": e, "note": n, "tier": t} for z, d, e, n, t, *_ in T]
    json.dump({"textId": f"kant-cpr-{lang}", "label": "AI 解读", "terms": terms, "paras": out},
              open(f"{ROOT}/terms/kant-cpr-{lang}.json", "w"), ensure_ascii=False, separators=(",", ":"))
    unused = [T[i][0] for i in range(len(T)) if df[i] == 0]
    print(f"kant-cpr-{lang}: {len(T)} 个术语，{len(out)}/{len(P)} 段有术语；没出现过：{unused}")

if __name__ == "__main__":
    os.makedirs(f"{ROOT}/terms", exist_ok=True)
    build("de"); build("en")
