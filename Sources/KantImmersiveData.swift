import SwiftUI

// MARK: - 《纯粹理性批判》全屏沉浸模式：样板段数据
//
// 先做五段：哥白尼式革命、分析与综合、时空是镜片、范畴表、第三个二律背反。
// 原文用 Meiklejohn 英译与 1787 年第二版德文（都是公版），一句一句分开；中文白话是本 App 自己写的。
// 带下划线的术语能点开：德文、拉丁词源、康德原话与 A/B 版页码、白话说明、常见中文译名。

enum KiSetting { case rooftop, study, avenue, hall, split }

enum KiPose { case stand, walk, point, hold }

struct KiFigure {
    let name: String
    let coat: Color
    let trim: Color
    var vest = Color(red: 0.851, green: 0.788, blue: 0.627)
    /// 1 朝右，-1 朝左
    var face: CGFloat = 1
    /// 参考画布（393 × 852）里的位置：脚下中心与身高
    let x: CGFloat
    let foot: CGFloat
    let h: CGFloat
    var pose: KiPose = .stand
    var hat = false
    var cane = false
    var umbrella: Color? = nil
    var plump: CGFloat = 1
}

/// 原文的一小段：term 不为空时可以点开术语卡
struct KiRun: Hashable {
    let s: String
    var term: String? = nil
}

struct KiLine {
    let who: String?
    /// A/B 版页码
    let ref: String
    let en: [KiRun]
    let de: [KiRun]
    let zh: String
    /// 这一句播放时，场景里跟着亮的东西
    var link: String? = nil
}

struct KiTerm: Identifiable {
    let id: String
    let en: String
    let de: String
    var latin: String? = nil
    /// 康德原话（Meiklejohn 英译）
    let kant: String
    let ref: String
    let plain: String
    let names: String
    var link: String? = nil
}

enum KiFeature { case shift, judgments, lens, lamps, antinomy }

struct KiSection {
    /// 主段号（kant-cpr-en 的段号）
    let id: Int
    /// 阅读页里这些段能打开沉浸模式
    let paras: [Int]
    let title: String
    let place: String
    let part: String
    let setting: KiSetting
    let lines: [KiLine]
    let terms: [KiTerm]
    let figures: [KiFigure]
    let feature: KiFeature
}

/// 「[词]」或「[德文词|术语id]」标出可点的术语
func kiRuns(_ s: String) -> [KiRun] {
    var out: [KiRun] = []
    var buf = ""
    var i = s.startIndex
    while i < s.endIndex {
        let ch = s[i]
        if ch == "[", let close = s[i...].firstIndex(of: "]") {
            if !buf.isEmpty { out.append(KiRun(s: buf)); buf = "" }
            let inner = String(s[s.index(after: i)..<close])
            let parts = inner.split(separator: "|", maxSplits: 1).map(String.init)
            let text = parts[0]
            let id = parts.count > 1 ? parts[1] : text.lowercased()
            out.append(KiRun(s: text, term: id))
            i = s.index(after: close)
        } else {
            buf.append(ch)
            i = s.index(after: i)
        }
    }
    if !buf.isEmpty { out.append(KiRun(s: buf)) }
    return out
}

private func hex(_ s: String) -> Color {
    let v = UInt32(s, radix: 16) ?? 0
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

enum KiCast {
    static let kantCoat = hex("5B4A3E"), kantTrim = hex("B8954A")
    static let humeCoat = hex("8C3B33"), humeTrim = hex("D9B568"), humeVest = hex("E8D8B0")
    static let lampeCoat = hex("3D4E73"), lampeTrim = hex("A23B32"), lampeVest = hex("E2D7BE")
    static let umbrella = hex("2B2F3A")
}

/// 范畴表：四组，每组三个
struct KiCategory { let zh: String; let de: String; let form: String }
let kiCategoryGroups: [(zh: String, de: String, items: [KiCategory])] = [
    ("量", "Quantität", [KiCategory(zh: "单一", de: "Einheit", form: "全称判断"), KiCategory(zh: "多数", de: "Vielheit", form: "特称判断"), KiCategory(zh: "全体", de: "Allheit", form: "单称判断")]),
    ("质", "Qualität", [KiCategory(zh: "实在", de: "Realität", form: "肯定判断"), KiCategory(zh: "否定", de: "Negation", form: "否定判断"), KiCategory(zh: "限制", de: "Limitation", form: "无限判断")]),
    ("关系", "Relation", [KiCategory(zh: "实体", de: "Substanz", form: "定言判断"), KiCategory(zh: "因果", de: "Kausalität", form: "假言判断"), KiCategory(zh: "共联", de: "Gemeinschaft", form: "选言判断")]),
    ("模态", "Modalität", [KiCategory(zh: "可能", de: "Möglichkeit", form: "或然判断"), KiCategory(zh: "存在", de: "Dasein", form: "实然判断"), KiCategory(zh: "必然", de: "Notwendigkeit", form: "必然判断")])
]

let kantImmersiveSections: [KiSection] = [
    // 第二版序言：哥白尼式革命
    KiSection(
        id: 108, paras: [108, 113], title: "哥白尼式革命", place: "柯尼斯堡的夜", part: "第二版序言", setting: .rooftop,
        lines: [
            KiLine(who: "康德", ref: "B xvi",
                   en: kiRuns("It has hitherto been assumed that our [cognition] must conform to the [objects] …"),
                   de: kiRuns("Bisher nahm man an, alle unsere [Erkenntnis|cognition] müsse sich nach den [Gegenständen|objects] richten …"),
                   zh: "向来人们都假定：我们的认识必须符合对象。可这样一来，什么都没法先天地知道。", link: "before"),
            KiLine(who: "康德", ref: "B xvi",
                   en: kiRuns("Let us then make the experiment whether we may not be more successful in [metaphysics], if we assume that the [objects] must conform to our [cognition]."),
                   de: kiRuns("Man versuche es daher einmal, ob wir nicht in den Aufgaben der [Metaphysik|metaphysics] damit besser fortkommen, daß wir annehmen, die [Gegenstände|objects] müssen sich nach unserem [Erkenntnis|cognition] richten."),
                   zh: "那就试一试：假定对象必须符合我们的认识，看看形而上学会不会更有进展。", link: "after"),
            KiLine(who: "康德", ref: "B xvi",
                   en: kiRuns("We here propose to do just what [Copernicus] did in attempting to explain the celestial movements."),
                   de: kiRuns("Es ist hiermit ebenso, als mit den ersten Gedanken des [Kopernikus|copernicus] bewandt."),
                   zh: "这就像哥白尼：让星星绕着观者转解释不通，他就试着让观者自己转起来。", link: "orbit")
        ],
        terms: [
            KiTerm(id: "cognition", en: "cognition", de: "Erkenntnis", latin: "cognitio：认识、知晓",
                   kant: "“…our cognition must conform to the objects…”", ref: "B xvi",
                   plain: "我们认识东西的活动，以及由此得到的知识。", names: "认识 · 知识（两种常见译法）", link: "before"),
            KiTerm(id: "objects", en: "object", de: "Gegenstand", latin: "obiectum：摆在面前的东西",
                   kant: "“…the objects must conform to our cognition.”", ref: "B xvi",
                   plain: "我们认识的东西。康德说，它们得先合乎我们认识的方式，才能被认识。", names: "对象", link: "after"),
            KiTerm(id: "metaphysics", en: "metaphysics", de: "Metaphysik", latin: "metaphysica：物理学之后",
                   kant: "“…whether we may not be more successful in metaphysics…”", ref: "B xvi",
                   plain: "追问经验之外问题的学问：灵魂、自由、上帝、世界整体。", names: "形而上学"),
            KiTerm(id: "copernicus", en: "Copernicus", de: "Kopernikus",
                   kant: "“…looking for the observed movements not in the heavenly bodies, but in the spectator.”", ref: "B xxii 注",
                   plain: "哥白尼把运动从星星挪到观察者身上；康德把这个思路搬到认识上。", names: "哥白尼", link: "orbit")
        ],
        figures: [
            KiFigure(name: "康德", coat: KiCast.kantCoat, trim: KiCast.kantTrim, x: 168, foot: 548, h: 150, pose: .point)
        ],
        feature: .shift),

    // 导言第五节：分析判断与综合判断
    KiSection(
        id: 148, paras: [142, 148], title: "分析判断与综合判断", place: "书房", part: "导言", setting: .study,
        lines: [
            KiLine(who: "康德", ref: "A7/B10",
                   en: kiRuns("[Analytical] judgements (affirmative) are therefore those in which the connection of the predicate with the subject is cogitated through identity; those in which this connection is cogitated without identity, are called [synthetical] judgements."),
                   de: kiRuns("[Analytische|analytical] Urteile (die bejahenden) sind also diejenigen, in welchen die Verknüpfung des Prädikats mit dem Subjekt durch Identität, diejenigen aber, in denen diese Verknüpfung ohne Identität gedacht wird, sollen [synthetische|synthetical] Urteile heißen."),
                   zh: "分析判断：谓语本来就含在主语里，只是讲出来；综合判断：谓语是新加上去的。", link: "grid"),
            KiLine(who: "康德", ref: "B 15",
                   en: kiRuns("We might, indeed at first suppose that the proposition 7 + 5 = 12 is a merely [analytical] proposition …"),
                   de: kiRuns("Man sollte anfänglich zwar denken: daß der Satz 7 + 5 = 12 ein bloß [analytischer|analytical] Satz sei …"),
                   zh: "乍一看，7 + 5 = 12 好像只是分析命题，从「7 与 5 之和」这个概念里就能推出来。", link: "sum"),
            KiLine(who: "康德", ref: "B 15",
                   en: kiRuns("The conception of twelve is by no means obtained by merely cogitating the union of seven and five …"),
                   de: kiRuns("Der Begriff von Zwölf ist keineswegs dadurch schon gedacht, daß ich mir bloß jene Vereinigung von Sieben und Fünf denke …"),
                   zh: "可「12」并不藏在「7 与 5 之和」里，得数一数才知道。所以它是先天综合判断。", link: "synthetic")
        ],
        terms: [
            KiTerm(id: "analytical", en: "analytical", de: "analytisch", latin: "希腊文 analysis：拆开",
                   kant: "“…cogitated through identity…”", ref: "A7/B10",
                   plain: "只把主语里已有的意思拆开说，不增加新知识。例：物体都有广延。", names: "分析的", link: "grid"),
            KiTerm(id: "synthetical", en: "synthetical", de: "synthetisch", latin: "希腊文 synthesis：放到一起",
                   kant: "“…cogitated without identity…”", ref: "A7/B10",
                   plain: "把主语里没有的东西加上去，扩展知识。例：这块石头很重。", names: "综合的", link: "synthetic")
        ],
        figures: [
            KiFigure(name: "休谟", coat: KiCast.humeCoat, trim: KiCast.humeTrim, vest: KiCast.humeVest, x: 96, foot: 552, h: 148, plump: 1.32),
            KiFigure(name: "康德", coat: KiCast.kantCoat, trim: KiCast.kantTrim, face: -1, x: 214, foot: 556, h: 150, pose: .point)
        ],
        feature: .judgments),

    // 先验感性论：时空是镜片
    KiSection(
        id: 186, paras: [170, 186, 197], title: "时空是镜片", place: "普列戈尔河边", part: "先验感性论", setting: .avenue,
        lines: [
            KiLine(who: "康德", ref: "A19/B33",
                   en: kiRuns("… the only manner in which it immediately relates to them is by means of an [intuition]."),
                   de: kiRuns("… es ist doch diejenige, wodurch sie sich auf dieselbe unmittelbar bezieht, … die [Anschauung|intuition]."),
                   zh: "认识要直接碰到对象，只有一条路：直观。", link: "lens"),
            KiLine(who: "康德", ref: "A26/B42",
                   en: kiRuns("[Space] is nothing else than the form of all phenomena of the external sense, that is, the subjective condition of the [sensibility], under which alone external [intuition] is possible."),
                   de: kiRuns("Der [Raum|space] ist nichts anderes, als nur die Form aller Erscheinungen äußerer Sinne, d.i. die subjektive Bedingung der [Sinnlichkeit|sensibility], unter der allein uns äußere [Anschauung|intuition] möglich ist."),
                   zh: "空间不是别的，只是外感官一切现象的形式，是感性的主观条件，只有在它之下外直观才可能。", link: "space"),
            KiLine(who: "康德", ref: "A33/B49",
                   en: kiRuns("[Time] is nothing else than the form of the internal sense, that is, of the intuitions of self and of our internal state."),
                   de: kiRuns("Die [Zeit|time] ist nichts anderes, als die Form des inneren Sinnes, d.i. des Anschauens unserer selbst und unseres inneren Zustandes."),
                   zh: "时间不是别的，只是内感官的形式，也就是我们直观自己、直观内心状态的形式。", link: "time")
        ],
        terms: [
            KiTerm(id: "intuition", en: "intuition", de: "Anschauung", latin: "intuitus：注视、看见",
                   kant: "“…the only manner in which it immediately relates to them is by means of an intuition.”", ref: "A19/B33",
                   plain: "认识直接碰到对象的那一下，就是直观。", names: "直观（邓晓芒、李秋零）· 直觉（牟宗三）", link: "lens"),
            KiTerm(id: "sensibility", en: "sensibility", de: "Sinnlichkeit", latin: "sensibilitas：能感觉",
                   kant: "“The capacity for receiving representations (receptivity) … is called sensibility.”", ref: "A19/B33",
                   plain: "被对象触动、接收印象的能力。对象只能通过感性给到我们。", names: "感性", link: "lens"),
            KiTerm(id: "space", en: "space", de: "Raum", latin: "spatium",
                   kant: "“…the form of all phenomena of the external sense…”", ref: "A26/B42",
                   plain: "不是外面的一个大容器，而是我们看外物时戴着的一副「镜片」。", names: "空间", link: "space"),
            KiTerm(id: "time", en: "time", de: "Zeit", latin: "tempus",
                   kant: "“…the form of the internal sense…”", ref: "A33/B49",
                   plain: "我们感受内心先后变化的形式，也是一副「镜片」。", names: "时间", link: "time")
        ],
        figures: [
            KiFigure(name: "兰珀", coat: KiCast.lampeCoat, trim: KiCast.lampeTrim, vest: KiCast.lampeVest, x: 76, foot: 552, h: 124, pose: .hold, hat: true, umbrella: KiCast.umbrella, plump: 1.15),
            KiFigure(name: "康德", coat: KiCast.kantCoat, trim: KiCast.kantTrim, x: 150, foot: 556, h: 134, pose: .walk, hat: true, cane: true)
        ],
        feature: .lens),

    // 先验分析论：范畴表与「我思」
    KiSection(
        id: 304, paras: [270, 304], title: "十二盏灯：范畴表", place: "夜里的讲堂", part: "先验分析论", setting: .hall,
        lines: [
            KiLine(who: "康德", ref: "A80/B106",
                   en: kiRuns("This, then, is a catalogue of all the originally pure conceptions of the synthesis which the [understanding] contains a priori …"),
                   de: kiRuns("Dieses ist nun die Verzeichnung aller ursprünglich reinen Begriffe der Synthesis, die der [Verstand|understanding] a priori in sich enthält …"),
                   zh: "这就是知性先天具有的、一切本源的纯粹综合概念的清单：十二个范畴。", link: "lamps"),
            KiLine(who: "康德", ref: "B131",
                   en: kiRuns("The “[I think]” must accompany all my [representations], for otherwise something would be represented in me which could not be thought."),
                   de: kiRuns("Das: [Ich denke|i think], muß alle meine [Vorstellungen|representations] begleiten können; denn sonst würde etwas in mir vorgestellt werden, was garnicht gedacht werden könnte."),
                   zh: "「我思」必须能够伴随我的一切表象，否则就会有无法被思维的东西在我之中被表象。", link: "orb")
        ],
        terms: [
            KiTerm(id: "understanding", en: "understanding", de: "Verstand", latin: "intellectus",
                   kant: "“Thoughts without content are void; intuitions without conceptions, blind.”", ref: "A51/B75",
                   plain: "用概念思考、下判断的能力。感性给材料，知性来整理。", names: "知性 · 悟性（旧译）", link: "lamps"),
            KiTerm(id: "i think", en: "I think", de: "Ich denke", latin: "cogito",
                   kant: "“The ‘I think’ must accompany all my representations…”", ref: "B131",
                   plain: "无论我看什么、想什么，前面都能加一句「我在想」。这个「我」把一切连成一个经验。", names: "我思", link: "orb"),
            KiTerm(id: "representations", en: "representation", de: "Vorstellung", latin: "repraesentatio",
                   kant: "“…something would be represented in me which could not be thought…”", ref: "B132",
                   plain: "心里出现的一切：感觉、直观、概念，都叫表象。", names: "表象", link: "orb")
        ],
        figures: [
            KiFigure(name: "康德", coat: KiCast.kantCoat, trim: KiCast.kantTrim, x: 150, foot: 572, h: 124, pose: .point)
        ],
        feature: .lamps),

    // 先验辩证论：第三个二律背反
    KiSection(
        id: 789, paras: [789, 794, 934], title: "自由与必然", place: "第三个二律背反", part: "先验辩证论", setting: .split,
        lines: [
            KiLine(who: "康德", ref: "A444/B472",
                   en: kiRuns("Causality according to the [laws of nature], is not the only causality operating to originate the phenomena of the world. A causality of [freedom] is also necessary to account fully for these phenomena."),
                   de: kiRuns("Die Kausalität nach [Gesetzen der Natur|laws of nature] ist nicht die einzige, aus welcher die Erscheinungen der Welt insgesamt abgeleitet werden können. Es ist noch eine Kausalität durch [Freiheit|freedom] zur Erklärung derselben anzunehmen notwendig."),
                   zh: "正题：自然因果不是唯一的因果。要完整说明世界上的现象，还必须假定一种出于自由的因果。", link: "thesis"),
            KiLine(who: "康德", ref: "A445/B473",
                   en: kiRuns("There is no such thing as [freedom], but everything in the world happens solely according to the [laws of nature]."),
                   de: kiRuns("Es ist keine [Freiheit|freedom], sondern alles in der Welt geschieht lediglich nach [Gesetzen der Natur|laws of nature]."),
                   zh: "反题：根本没有自由，世上一切都只按自然法则发生。", link: "antithesis"),
            KiLine(who: "康德", ref: "A541/B569",
                   en: kiRuns("And thus nature and [freedom], each in the complete and absolute signification of these terms, can exist, without contradiction or disagreement, in the same action."),
                   de: kiRuns("So würde denn [Freiheit|freedom] und Natur, jedes in seiner vollständigen Bedeutung, bei eben denselben Handlungen … zugleich und ohne allen Widerstreit angetroffen werden."),
                   zh: "所以，自由和自然，各按它们完整的意义，可以在同一个行动里并存，毫不矛盾。", link: "both")
        ],
        terms: [
            KiTerm(id: "freedom", en: "freedom", de: "Freiheit", latin: "libertas",
                   kant: "“…a faculty of the spontaneous origination of a state…”", ref: "A533/B561",
                   plain: "不被前面的原因推着走、能自己开一个头的能力。", names: "自由", link: "thesis"),
            KiTerm(id: "laws of nature", en: "laws of nature", de: "Gesetze der Natur", latin: "leges naturae",
                   kant: "“…everything in the world happens solely according to the laws of nature.”", ref: "A445/B473",
                   plain: "每件事都有前因，前因又有前因，一环扣一环，没有例外。", names: "自然法则 · 自然律", link: "antithesis")
        ],
        figures: [
            KiFigure(name: "康德", coat: KiCast.kantCoat, trim: KiCast.kantTrim, x: 196, foot: 556, h: 126)
        ],
        feature: .antinomy)
]

func kantImmersiveSection(_ id: Int) -> KiSection? { kantImmersiveSections.first { $0.id == id } }
/// 阅读或播放到这些段时，可以打开沉浸模式
func kantImmersiveSection(forPara p: Int) -> KiSection? { kantImmersiveSections.first { $0.paras.contains(p) || $0.id == p } }
