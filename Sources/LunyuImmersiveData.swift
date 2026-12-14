import SwiftUI

// MARK: - 《论语》全屏沉浸模式：样章数据
//
// 先做五章样板：学而时习之、吾日三省、盍各言尔志、逝者如斯夫、在陈绝粮。
// 每章有场景、人物、按句分开的原文和白话，以及逐字逐词的字卡。
// 字卡只引公版古注：《说文解字》、何晏《集解》、朱熹《集注》、程颐语、汪中《释三九》；白话是本 App 自己写的。

enum LySetting { case apricot, lamplit, nightCourt, river, wilds }

enum LyPose { case bow, speak, gaze }

struct LyFigure {
    let name: String
    let robe: Color
    let trim: Color
    var beard = false
    var crown = false
    var sit = false
    var pose: LyPose = .bow
    /// 1 朝右，-1 朝左
    var face: CGFloat = 1
    /// 参考画布（393 × 852）里的位置：脚下中心与身高
    let x: CGFloat
    let foot: CGFloat
    let h: CGFloat
    var band: Color? = nil
    var dim = false
    var qin = false
}

struct LyLine {
    /// 说话的人（对应 LyFigure.name）；旁白为 nil
    let who: String?
    /// 显示在原文前的引语，如「子曰」
    let lead: String
    let text: String
    let plain: String
}

struct LyGloss {
    let word: String
    let pinyin: String
    var shuowen: String? = nil
    let meaning: String
    let here: String
    var zhu: String? = nil
    var zhuSource = "朱熹《集注》"
    /// 场景里联动的元素
    var link: String? = nil
}

struct LyView { let who: String; let say: String }
struct LyDebate { let question: String; let views: [LyView] }

struct LyCard { let key: String; let src: String; let plain: String; let link: String }

enum LyFeature {
    case swallow
    case cards([LyCard])
    case rings([String])
    case ripples
    case contrast
}

struct LyChapter {
    let p: Int
    let book: String
    let no: Int
    let title: String
    let place: String
    let setting: LySetting
    let lines: [LyLine]
    let glosses: [LyGloss]
    /// 破读与特别读音：显示在字上方
    let readings: [Character: String]
    let figures: [LyFigure]
    let feature: LyFeature
    var debate: LyDebate? = nil
    /// 第几句让人物说话时，场景元素跟着亮
    var lineLinks: [Int: String] = [:]

    var dark: Bool { setting != .apricot }
}

private func hex(_ s: String) -> Color {
    let v = UInt32(s, radix: 16) ?? 0
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

enum LyCast {
    static let kongzi = (robe: hex("EAE1D0"), trim: hex("6B4E3D"))
    static let zilu = (robe: hex("9C4B3B"), trim: hex("4A2219"))
    static let yanyuan = (robe: hex("93A6BA"), trim: hex("46566A"))
    static let zengzi = (robe: hex("B9A27E"), trim: hex("5C4A34"))
    static let hair = hex("2E2A2B")
}

let lunyuImmersiveChapters: [LyChapter] = [
    // 学而第一 · 1
    LyChapter(
        p: 0, book: "學而第一", no: 1, title: "學而時習之", place: "杏坛", setting: .apricot,
        lines: [
            LyLine(who: "孔子", lead: "子曰", text: "學而時習之，不亦說乎？", plain: "学了，又按时温习、常拿来用，不是很高兴吗？"),
            LyLine(who: "孔子", lead: "子曰", text: "有朋自遠方來，不亦樂乎？", plain: "有志同道合的朋友从远方来，不是很快乐吗？"),
            LyLine(who: "孔子", lead: "子曰", text: "人不知而不慍，不亦君子乎？", plain: "别人不了解我，我也不恼怒，不也是君子吗？")
        ],
        glosses: [
            LyGloss(word: "學", pinyin: "xué", shuowen: "斆，覺悟也。", meaning: "受教而明白事理", here: "学习，学做人，也学诗书礼乐", zhu: "學之為言效也。"),
            LyGloss(word: "時", pinyin: "shí", shuowen: "四時也。", meaning: "季节、时候", here: "按时，在适当的时候"),
            LyGloss(word: "習", pinyin: "xí", shuowen: "數飛也。", meaning: "小鸟一次又一次地练习飞", here: "学过的东西反复温习，常拿来用", zhu: "習，鳥數飛也。學之不已，如鳥數飛也。", link: "swallow"),
            LyGloss(word: "說", pinyin: "yuè", shuowen: "說釋也。一曰談說。", meaning: "解说；读 yuè 时同「悦」", here: "高兴，心里喜悦", zhu: "說，喜意也。"),
            LyGloss(word: "朋", pinyin: "péng", meaning: "同门、同类的人", here: "志同道合的朋友", zhu: "同門曰朋。", zhuSource: "包咸，见何晏《集解》", link: "friends"),
            LyGloss(word: "遠方", pinyin: "yuǎn fāng", meaning: "远处", here: "从很远的地方"),
            LyGloss(word: "樂", pinyin: "lè", shuowen: "五聲八音總名。", meaning: "音乐，读 yuè", here: "快乐，读 lè"),
            LyGloss(word: "知", pinyin: "zhī", meaning: "知道", here: "了解、理解（别人不了解我）"),
            LyGloss(word: "慍", pinyin: "yùn", shuowen: "怒也。", meaning: "生气", here: "心里恼怒、怨恨", zhu: "慍，含怒意。"),
            LyGloss(word: "君子", pinyin: "jūn zǐ", meaning: "贵族、在位的人", here: "有德行修养的人")
        ],
        readings: ["說": "yuè", "樂": "lè"],
        figures: [
            LyFigure(name: "孔子", robe: LyCast.kongzi.robe, trim: LyCast.kongzi.trim, beard: true, crown: true, sit: true, x: 200, foot: 598, h: 112),
            LyFigure(name: "弟子甲", robe: hex("8AA597"), trim: hex("3F5A4E"), sit: true, x: 82, foot: 676, h: 104),
            LyFigure(name: "弟子乙", robe: hex("C2A57A"), trim: hex("6A5131"), sit: true, face: -1, x: 318, foot: 676, h: 104)
        ],
        feature: .swallow,
        lineLinks: [0: "swallow", 1: "friends"]
    ),
    // 学而第一 · 4
    LyChapter(
        p: 3, book: "學而第一", no: 4, title: "吾日三省", place: "灯下", setting: .lamplit,
        lines: [
            LyLine(who: "曾子", lead: "曾子曰", text: "吾日三省吾身：", plain: "我每天多次反省自己："),
            LyLine(who: "曾子", lead: "曾子曰", text: "為人謀而不忠乎？", plain: "替别人办事，尽心尽力了吗？"),
            LyLine(who: "曾子", lead: "曾子曰", text: "與朋友交而不信乎？", plain: "和朋友交往，诚实守信了吗？"),
            LyLine(who: "曾子", lead: "曾子曰", text: "傳不習乎？", plain: "老师传授的，温习了吗？")
        ],
        glosses: [
            LyGloss(word: "曾子", pinyin: "zēng zǐ", meaning: "曾参，字子舆", here: "孔子晚年的弟子，以孝闻名"),
            LyGloss(word: "日", pinyin: "rì", meaning: "太阳；一天", here: "每天"),
            LyGloss(word: "三", pinyin: "sān", meaning: "数目三", here: "三件事；一说「多次」，见两家说法", link: "cards"),
            LyGloss(word: "省", pinyin: "xǐng", shuowen: "視也。", meaning: "察看", here: "反省，检查自己。读 xǐng，不读 shěng", zhu: "曾子以此三者日省其身。", link: "cards"),
            LyGloss(word: "身", pinyin: "shēn", meaning: "身体", here: "自己"),
            LyGloss(word: "謀", pinyin: "móu", shuowen: "慮難曰謀。", meaning: "考虑难事、出主意", here: "替人谋划、办事"),
            LyGloss(word: "忠", pinyin: "zhōng", shuowen: "敬也。", meaning: "恭敬尽心", here: "尽心尽力", zhu: "盡己之謂忠。", link: "card0"),
            LyGloss(word: "交", pinyin: "jiāo", meaning: "交叉、相接", here: "交往"),
            LyGloss(word: "信", pinyin: "xìn", shuowen: "誠也。", meaning: "诚实", here: "说话算数，诚实守信", zhu: "以實之謂信。", link: "card1"),
            LyGloss(word: "傳", pinyin: "chuán", meaning: "传递", here: "老师传授的学问", zhu: "傳，謂受之於師。", link: "card2"),
            LyGloss(word: "習", pinyin: "xí", shuowen: "數飛也。", meaning: "小鸟一次又一次地练习飞", here: "温习，练到熟", zhu: "習，謂熟之於己。", link: "card2")
        ],
        readings: ["省": "xǐng", "傳": "chuán"],
        figures: [
            LyFigure(name: "曾子", robe: LyCast.zengzi.robe, trim: LyCast.zengzi.trim, sit: true, x: 140, foot: 618, h: 178, band: LyCast.hair)
        ],
        feature: .cards([
            LyCard(key: "忠", src: "為人謀而不忠乎？", plain: "替人办事，尽心了吗？", link: "card0"),
            LyCard(key: "信", src: "與朋友交而不信乎？", plain: "对朋友，说话算数了吗？", link: "card1"),
            LyCard(key: "習", src: "傳不習乎？", plain: "老师教的，温习了吗？", link: "card2")
        ]),
        debate: LyDebate(question: "「三」是三件事，还是很多次？", views: [
            LyView(who: "朱熹《集注》", say: "「曾子以此三者日省其身。」三，就是下面说的忠、信、習三件事。"),
            LyView(who: "汪中《释三九》", say: "清代汪中认为，古书里的「三」「九」常是虚数，用来表示多。照这样读，「三省」就是「多次反省」。")
        ]),
        lineLinks: [0: "cards", 1: "card0", 2: "card1", 3: "card2"]
    ),
    // 公冶长第五 · 26
    LyChapter(
        p: 117, book: "公冶長第五", no: 26, title: "盍各言爾志", place: "夜坐", setting: .nightCourt,
        lines: [
            LyLine(who: nil, lead: "", text: "顏淵、季路侍。", plain: "颜渊、子路陪在孔子身边。"),
            LyLine(who: "孔子", lead: "子曰", text: "盍各言爾志？", plain: "何不各自说说你们的志向？"),
            LyLine(who: "子路", lead: "子路曰", text: "願車馬、衣輕裘，與朋友共，敝之而無憾。", plain: "我愿意把车马、衣服皮袍和朋友共用，用坏了也不遗憾。"),
            LyLine(who: "顏淵", lead: "顏淵曰", text: "願無伐善，無施勞。", plain: "我愿意不夸耀自己的长处，不表白自己的功劳。"),
            LyLine(who: "子路", lead: "子路曰", text: "願聞子之志。", plain: "想听听老师的志向。"),
            LyLine(who: "孔子", lead: "子曰", text: "老者安之，朋友信之，少者懷之。", plain: "让老人得到安养，朋友彼此信任，年轻人得到关怀。")
        ],
        glosses: [
            LyGloss(word: "顏淵", pinyin: "yán yuān", meaning: "颜回，字子渊", here: "孔子最器重的弟子"),
            LyGloss(word: "季路", pinyin: "jì lù", meaning: "仲由，字子路，又字季路", here: "就是子路，性子直、好勇"),
            LyGloss(word: "侍", pinyin: "shì", meaning: "在尊长身边陪着", here: "陪在老师身边"),
            LyGloss(word: "盍", pinyin: "hé", meaning: "「何不」的合音", here: "为什么不", zhu: "盍，何不也。"),
            LyGloss(word: "志", pinyin: "zhì", shuowen: "意也。", meaning: "心之所向", here: "志向，心里最想做的事"),
            LyGloss(word: "衣", pinyin: "yì", meaning: "衣服，读 yī", here: "动词，穿，读 yì"),
            LyGloss(word: "裘", pinyin: "qiú", shuowen: "皮衣也。", meaning: "皮衣", here: "皮袍"),
            LyGloss(word: "敝", pinyin: "bì", meaning: "破旧", here: "用坏"),
            LyGloss(word: "憾", pinyin: "hàn", meaning: "不满足", here: "遗憾，心里不痛快"),
            LyGloss(word: "伐", pinyin: "fá", shuowen: "擊也。", meaning: "砍、攻打", here: "夸耀", zhu: "伐，誇也。"),
            LyGloss(word: "善", pinyin: "shàn", meaning: "好", here: "自己的长处", zhu: "善，謂有能。"),
            LyGloss(word: "施勞", pinyin: "shī láo", meaning: "施：张扬；勞：功劳", here: "表白、张扬自己的功劳", zhu: "施，亦張大之意。勞，謂有功。"),
            LyGloss(word: "老者", pinyin: "lǎo zhě", meaning: "老人", here: "老人家", link: "ring0"),
            LyGloss(word: "安", pinyin: "ān", shuowen: "靜也。", meaning: "安定", here: "使老人安乐、得到安养", zhu: "老者養之以安。", link: "ring0"),
            LyGloss(word: "朋友", pinyin: "péng yǒu", meaning: "朋友", here: "同辈的朋友", link: "ring1"),
            LyGloss(word: "信", pinyin: "xìn", shuowen: "誠也。", meaning: "诚实", here: "使朋友彼此信任", zhu: "朋友與之以信。", link: "ring1"),
            LyGloss(word: "少者", pinyin: "shào zhě", meaning: "年轻人", here: "年轻人、孩子", link: "ring2"),
            LyGloss(word: "懷", pinyin: "huái", shuowen: "念思也。", meaning: "思念", here: "使年轻人得到关怀、心存感念", zhu: "少者懷之以恩。", link: "ring2")
        ],
        readings: ["盍": "hé", "衣": "yì", "少": "shào"],
        figures: [
            LyFigure(name: "孔子", robe: LyCast.kongzi.robe, trim: LyCast.kongzi.trim, beard: true, crown: true, sit: true, pose: .speak, x: 196, foot: 580, h: 120),
            LyFigure(name: "子路", robe: LyCast.zilu.robe, trim: LyCast.zilu.trim, sit: true, x: 70, foot: 650, h: 108, band: LyCast.hair),
            LyFigure(name: "顏淵", robe: LyCast.yanyuan.robe, trim: LyCast.yanyuan.trim, sit: true, face: -1, x: 324, foot: 650, h: 104)
        ],
        feature: .rings(["老者安之", "朋友信之", "少者懷之"]),
        lineLinks: [5: "rings"]
    ),
    // 子罕第九 · 17
    LyChapter(
        p: 225, book: "子罕第九", no: 17, title: "逝者如斯夫", place: "川上", setting: .river,
        lines: [
            LyLine(who: "孔子", lead: "子在川上曰", text: "逝者如斯夫！", plain: "消逝的一切，就像这河水啊！"),
            LyLine(who: "孔子", lead: "子在川上曰", text: "不舍晝夜。", plain: "白天黑夜，一刻也不停。")
        ],
        glosses: [
            LyGloss(word: "川", pinyin: "chuān", shuowen: "貫穿通流水也。", meaning: "河流", here: "河边（川上：河岸上）", link: "ripples"),
            LyGloss(word: "逝", pinyin: "shì", shuowen: "往也。", meaning: "离去", here: "过去、消逝的东西", zhu: "天地之化，往者過，來者續，無一息之停，乃道體之本然也。", link: "flow"),
            LyGloss(word: "斯", pinyin: "sī", meaning: "这", here: "指眼前的河水", link: "ripples"),
            LyGloss(word: "夫", pinyin: "fú", meaning: "句末语气词", here: "表示感叹，读 fú"),
            LyGloss(word: "舍", pinyin: "shě", meaning: "放下，同「捨」", here: "停下、止息"),
            LyGloss(word: "晝", pinyin: "zhòu", shuowen: "日之出入，與夜為界。", meaning: "白天", here: "白天", link: "sun"),
            LyGloss(word: "夜", pinyin: "yè", shuowen: "舍也，天下休舍也。", meaning: "夜晚", here: "黑夜", link: "stars")
        ],
        readings: ["夫": "fú", "舍": "shě"],
        figures: [
            LyFigure(name: "孔子", robe: LyCast.kongzi.robe, trim: LyCast.kongzi.trim, beard: true, crown: true, pose: .gaze, x: 108, foot: 648, h: 128)
        ],
        feature: .ripples,
        lineLinks: [0: "flow", 1: "flow"]
    ),
    // 卫灵公第十五 · 2
    LyChapter(
        p: 392, book: "衛靈公第十五", no: 2, title: "在陳絕糧", place: "荒野黄昏", setting: .wilds,
        lines: [
            LyLine(who: nil, lead: "", text: "在陳絕糧。從者病，莫能興。", plain: "在陈国断了粮，随行的弟子饿病了，起不来。"),
            LyLine(who: "子路", lead: "子路慍見曰", text: "君子亦有窮乎？", plain: "子路带着怒气来见孔子：君子也有走投无路的时候吗？"),
            LyLine(who: "孔子", lead: "子曰", text: "君子固窮，小人窮斯濫矣。", plain: "君子当然也会困窘，但守得住；小人一困窘，就像水漫出来一样，什么都做得出。")
        ],
        glosses: [
            LyGloss(word: "陳", pinyin: "chén", meaning: "陈国", here: "陈国，在今河南东部", link: "land"),
            LyGloss(word: "絕", pinyin: "jué", shuowen: "斷絲也。", meaning: "把丝弄断", here: "断绝", link: "pot"),
            LyGloss(word: "糧", pinyin: "liáng", shuowen: "穀也。", meaning: "粮食", here: "粮食", link: "pot"),
            LyGloss(word: "從者", pinyin: "cóng zhě", meaning: "跟随的人", here: "随行的弟子", zhu: "從者，弟子。", link: "followers"),
            LyGloss(word: "病", pinyin: "bìng", shuowen: "疾加也。", meaning: "病重", here: "饿得病倒", link: "followers"),
            LyGloss(word: "興", pinyin: "xīng", shuowen: "起也。", meaning: "起来", here: "起身", zhu: "興，起也。", link: "followers"),
            LyGloss(word: "慍", pinyin: "yùn", shuowen: "怒也。", meaning: "生气", here: "带着怒气"),
            LyGloss(word: "窮", pinyin: "qióng", shuowen: "極也。", meaning: "走到尽头", here: "困窘、走投无路，不是「没钱」"),
            LyGloss(word: "固", pinyin: "gù", shuowen: "四塞也。", meaning: "四面堵住，坚固", here: "本来、当然；一说「固守」，见两家说法", link: "left"),
            LyGloss(word: "小人", pinyin: "xiǎo rén", meaning: "地位低的人", here: "没有德行修养的人"),
            LyGloss(word: "濫", pinyin: "làn", shuowen: "氾也。", meaning: "水漫出来", here: "胡作非为，像水溢出堤岸", zhu: "濫，溢也。", zhuSource: "何晏，见朱熹《集注》", link: "right")
        ],
        readings: ["興": "xīng"],
        figures: [
            LyFigure(name: "弟子甲", robe: hex("6E7468"), trim: hex("3A3E36"), sit: true, x: 222, foot: 534, h: 80, dim: true),
            LyFigure(name: "弟子乙", robe: hex("7A6A5C"), trim: hex("3E342C"), sit: true, face: -1, x: 268, foot: 530, h: 74, dim: true),
            LyFigure(name: "子路", robe: LyCast.zilu.robe, trim: LyCast.zilu.trim, pose: .speak, x: 96, foot: 690, h: 150, band: LyCast.hair),
            LyFigure(name: "孔子", robe: LyCast.kongzi.robe, trim: LyCast.kongzi.trim, beard: true, crown: true, sit: true, face: -1, x: 292, foot: 690, h: 150, qin: true)
        ],
        feature: .contrast,
        debate: LyDebate(question: "「君子固窮」怎么讲？", views: [
            LyView(who: "何晏、朱熹", say: "「言君子固有窮時，不若小人窮則放溢為非。」固是「本来、当然」：君子本来也会困窘。"),
            LyView(who: "程颐", say: "「固窮者，固守其窮。」固是「固守」：君子困窘时守得住自己。朱熹说这样讲「亦通」。")
        ]),
        lineLinks: [0: "followers", 2: "contrast"]
    )
]

func lunyuImmersiveChapter(_ p: Int) -> LyChapter? { lunyuImmersiveChapters.first { $0.p == p } }
