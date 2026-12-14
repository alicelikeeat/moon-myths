import SwiftUI
import UIKit
import Observation
import NaturalLanguage
import Translation

// MARK: - 点词逐字翻译
// 打开“逐字翻译”后，正文按词排开；点任意一个词：它所在的整句逐词浮出译文（Liquid Glass 小签），
// 被点的词上方展开一枚玻璃气泡，写着译文、来源语言，拉丁文还有词形分析。
// 中、德、英、法用 Apple 设备端翻译；拉丁文用 Whitaker 的 WORDS 词典（拉丁 → 英文释义，再译成目标语言）。

enum GlossLang: String, CaseIterable, Identifiable {
    case auto, zh, de, en, la, fr
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: "自动"
        case .zh: "中"
        case .de: "德"
        case .en: "英"
        case .la: "拉丁"
        case .fr: "法"
        }
    }
    var name: String {
        ["auto": "自动识别", "zh": "中文", "de": "德语", "en": "英语", "la": "拉丁语", "fr": "法语"][rawValue] ?? rawValue
    }
    static let targets: [GlossLang] = [.zh, .de, .en, .fr]

    var locale: Locale.Language {
        self == .zh ? Locale.Language(identifier: "zh-Hans") : Locale.Language(identifier: rawValue)
    }
}

struct Gloss: Equatable {
    let text: String            // 译文
    var grammar: String? = nil  // 拉丁文词形
    var from: GlossLang
}

/// 一个词元：词本身（带上紧跟的标点）、所在句子、是否是可翻译的词
struct GlossToken: Identifiable, Hashable {
    let id: Int
    let text: String
    let word: String            // 去掉标点后的词
    let sentence: Int
}

func glossTokens(_ text: String) -> [GlossToken] {
    let sent = NLTokenizer(unit: .sentence); sent.string = text
    var sentenceStarts: [String.Index] = []
    sent.enumerateTokens(in: text.startIndex..<text.endIndex) { r, _ in sentenceStarts.append(r.lowerBound); return true }
    func sentenceOf(_ i: String.Index) -> Int { max(0, (sentenceStarts.lastIndex { $0 <= i } ?? 0)) }

    let tok = NLTokenizer(unit: .word); tok.string = text
    var ranges: [Range<String.Index>] = []
    tok.enumerateTokens(in: text.startIndex..<text.endIndex) { r, _ in ranges.append(r); return true }
    var out: [GlossToken] = []
    var cursor = text.startIndex
    for (k, r) in ranges.enumerated() {
        // 词前的标点（如左引号）并到这个词前面；词后的标点和空格并到词后
        let lead = String(text[cursor..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let end = k + 1 < ranges.count ? ranges[k + 1].lowerBound : text.endIndex
        var tailEnd = r.upperBound
        while tailEnd < end, !text[tailEnd].isWhitespace, !text[tailEnd].isLetter { tailEnd = text.index(after: tailEnd) }
        // 前导标点只在开头或前一个词元后面有空格时才挂到本词前
        out.append(GlossToken(id: k, text: lead + String(text[r.lowerBound..<tailEnd]), word: String(text[r]), sentence: sentenceOf(r.lowerBound)))
        cursor = tailEnd
    }
    if cursor < text.endIndex, let last = out.popLast() {
        let rest = String(text[cursor...]).trimmingCharacters(in: .whitespacesAndNewlines)
        out.append(GlossToken(id: last.id, text: last.text + rest, word: last.word, sentence: last.sentence))
    }
    return out
}

// MARK: 拉丁文词典

struct LatinSense { let meaning: String; let grammar: String }

actor LatinLexicon {
    static let shared = LatinLexicon()
    private struct Data_: Decodable {
        let e: [[Cell]]
        let s: [String: [[Int]]]
        let i: [String: [[Cell]]]
        let u: [String: [[String]]]
    }
    private enum Cell: Decodable {
        case i(Int), s(String)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let v = try? c.decode(Int.self) { self = .i(v) } else { self = .s(try c.decode(String.self)) }
        }
        var int: Int { if case .i(let v) = self { v } else { 0 } }
        var str: String { if case .s(let v) = self { v } else { "" } }
    }
    private var data: Data_?
    private var loading: Task<Data_?, Never>?

    private static var file: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("dictionaries", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("latin-whitaker.json")
    }

    private func load() async -> Data_? {
        if let data { return data }
        if let loading { return await loading.value }
        let t = Task<Data_?, Never> {
            var raw = try? Data(contentsOf: Self.file)
            if raw == nil, let res = await Mirror.shared.fetch("dictionaries/latin-whitaker.json"), res.1 == 200 {
                try? res.0.write(to: Self.file, options: .atomic); raw = res.0
            }
            guard let raw else { return nil }
            return try? JSONDecoder().decode(Data_.self, from: raw)
        }
        loading = t
        data = await t.value
        loading = nil
        return data
    }

    private static func norm(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: "j", with: "i").replacingOccurrences(of: "v", with: "u")
    }
    private static func rank(_ f: String) -> Int { Int((f.unicodeScalars.first?.value ?? 67) - 65) }

    func lookup(_ word: String) async -> [LatinSense] {
        guard let d = await load() else { return [] }
        var w = Self.norm(word)
        var out: [(Int, LatinSense)] = []
        func search(_ w: String, extra: String?) {
            for u in d.u[w] ?? [] where u.count >= 2 { out.append((0, LatinSense(meaning: u[1], grammar: u[0]))) }
            let chars = Array(w)
            for k in 0...chars.count {
                let stem = String(chars[..<k]), end = String(chars[k...])
                guard let infl = d.i[end], let cands = d.s[stem] else { continue }
                for f in infl where f.count >= 6 {
                    let pos = f[0].str, decl = f[1].int, vr = f[2].int, key = f[3].int
                    for c in cands where c.count == 2 && c[1] == key {
                        let e = d.e[c[0]]
                        guard e.count >= 5 else { continue }
                        let ep = e[0].str
                        guard ep == pos || ((pos == "VPAR" || pos == "SUPINE") && ep == "V") else { continue }
                        guard decl == 0 || decl == e[1].int, vr == 0 || vr == e[2].int else { continue }
                        var g = f[4].str
                        if let extra { g += " + " + extra }
                        let penalty = (pos == "VPAR" || pos == "SUPINE" ? 3 : 0) + (g.contains("命令式") ? 2 : 0)
                        out.append((Self.rank(e[4].str) * 2 + Self.rank(f[5].str) + penalty, LatinSense(meaning: e[3].str, grammar: g)))
                    }
                }
            }
        }
        search(w, extra: nil)
        if out.isEmpty {
            for (suf, name) in [("que", "-que（和）"), ("ne", "-ne（疑问）"), ("ue", "-ve（或）")] where w.hasSuffix(suf) && w.count > suf.count + 1 {
                w = String(w.dropLast(suf.count)); search(w, extra: name); break
            }
        }
        var seen = Set<String>()
        return out.sorted { $0.0 < $1.0 }.map(\.1).filter { seen.insert($0.meaning).inserted }.prefix(3).map { $0 }
    }
}

// MARK: 翻译引擎

@Observable
@MainActor
final class GlossEngine {
    var source: GlossLang { didSet { UserDefaults.standard.set(source.rawValue, forKey: "glossSource"); reset() } }
    var target: GlossLang { didSet { UserDefaults.standard.set(target.rawValue, forKey: "glossTarget"); reset() } }
    /// 当前点开的：段落、句子、被点的词
    var active: (para: Int, sentence: Int, token: Int)?
    private(set) var activeLang: GlossLang = .en
    /// 底部释义卡：被点的词；几秒没有操作就自动收起（句中逐词译文保留）
    private(set) var cardWord: String?
    /// 长按词：请求阅读页打开详细翻译面板
    var detailRequest: TranslateRequest?
    /// 格物透镜：开着时点字会在字上放一块放大镜；拖动镜子，松手处的字给出字义
    var lensOn = false
    var lens: (para: Int, at: CGPoint)?
    private var cardTimer: Task<Void, Never>?

    func showCard(_ w: String) {
        cardWord = w
        cardTimer?.cancel()
        let wait = classical[w]?.bh != nil ? 10.0 : 6.0   // 有白话时多读几秒
        cardTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.4)) { self?.cardWord = nil }
        }
    }
    func dismiss() {
        cardTimer?.cancel()
        withAnimation(.smooth(duration: 0.4)) { active = nil; cardWord = nil }
    }
    private(set) var results: [String: Gloss] = [:]
    private(set) var notice: String?
    /// 文言字典：当前点开那一段的集注字义（字 → 条目）和出处
    private(set) var classical: [String: ClassicalEntry] = [:]
    private(set) var classicalSource = ""

    func setClassical(_ list: [ClassicalEntry], source: String) {
        classical = Dictionary(list.map { ($0.c, $0) }, uniquingKeysWith: { a, _ in a })
        classicalSource = source
    }

    var config: TranslationSession.Configuration?      // 原文语言 → 目标语言
    var enConfig: TranslationSession.Configuration?    // 英文释义 → 目标语言（拉丁文用）
    private var pending: [String: (word: String, lang: GlossLang)] = [:]
    private var pendingEn: [String: String] = [:]       // key → 英文释义
    private var latinGrammar: [String: String] = [:]
    private var pair: (GlossLang, GlossLang)?

    init() {
        source = GlossLang(rawValue: UserDefaults.standard.string(forKey: "glossSource") ?? "") ?? .auto
        target = GlossLang(rawValue: UserDefaults.standard.string(forKey: "glossTarget") ?? "") ?? .zh
    }

    private func reset() {
        results = [:]; pending = [:]; pendingEn = [:]; notice = nil
        config = nil; enConfig = nil; pair = nil
    }

    private func key(_ word: String, _ lang: GlossLang) -> String { "\(lang.rawValue)|\(target.rawValue)|\(word.lowercased())" }

    func gloss(_ word: String, _ lang: GlossLang) -> Gloss? { results[key(word, lang)] }

    /// 自动识别：先看整句，再参考这本书的语言
    func detect(_ sentence: String, docLang: String) -> GlossLang {
        if source != .auto { return source }
        if docLang == "la" { return .la }
        let r = NLLanguageRecognizer()
        r.languageConstraints = [.simplifiedChinese, .traditionalChinese, .german, .english, .french, .italian, .spanish]
        var hints: [NLLanguage: Double] = [.german: 0.15, .english: 0.15, .french: 0.15, .simplifiedChinese: 0.15]
        switch docLang {
        case "de": hints[.german] = 0.6
        case "en": hints[.english] = 0.6
        case "fr": hints[.french] = 0.6
        case "zh": hints[.simplifiedChinese] = 0.6
        default: break
        }
        r.languageHints = hints
        r.processString(sentence)
        let latinWords: Set<String> = ["est", "et", "non", "quod", "sed", "enim", "ut", "cum", "qui", "quae", "esse", "sunt", "atque", "autem", "nec", "ergo", "vel", "quia", "ab", "ex"]
        let hitsLa = sentence.lowercased().split { !$0.isLetter }.filter { latinWords.contains(String($0)) }.count
        switch r.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zh
        case .german: return .de
        case .english: return hitsLa >= 3 ? .la : .en
        case .french: return hitsLa >= 3 ? .la : .fr
        default: return hitsLa >= 2 ? .la : (GlossLang(rawValue: docLang) ?? .en)
        }
    }

    /// 点了一个词：整句的词都排进翻译队列
    func open(para: Int, tokens: [GlossToken], tapped: GlossToken, docLang: String) {
        if let a = active, a.para == para, a.token == tapped.id {
            dismiss()
            return
        }
        let words = tokens.filter { $0.sentence == tapped.sentence }
        let lang = detect(words.map(\.text).joined(separator: " "), docLang: docLang)
        activeLang = lang
        withAnimation(.smooth(duration: 0.5)) { active = (para, tapped.sentence, tapped.id); showCard(tapped.word) }
        notice = nil
        if lang == target {
            for w in words { results[key(w.word, lang)] = Gloss(text: w.word, from: lang) }
            return
        }
        let todo = words.map(\.word).filter { results[key($0, lang)] == nil }
        if TranslateMode.current == .online {
            Task { await online(todo, lang) }
            return
        }
        if lang == .la {
            Task { await latin(todo) }
            return
        }
        for w in todo { pending[key(w, lang)] = (w, lang) }
        ensure(lang, target, en: false)
    }

    /// 在线逐词翻译；拉丁文另外用词典补上词形分析。在线不通时退回离线方式
    private func online(_ words: [String], _ lang: GlossLang) async {
        guard !words.isEmpty else { return }
        let tgt = target
        if let r = await OnlineTranslator.shared.translate(words, from: lang.rawValue, to: tgt.rawValue), tgt == target {
            for (w, t) in zip(words, r) {
                var g = Gloss(text: tidy(t, source: w), from: lang)
                if lang == .la { g.grammar = await LatinLexicon.shared.lookup(w).first?.grammar }
                results[key(w, lang)] = g
            }
            return
        }
        if lang == .la { await latin(words); return }
        for w in words { pending[key(w, lang)] = (w, lang) }
        ensure(lang, target, en: false)
    }

    /// 单个词的译文：英、法目标语去掉机器翻译加的句首大写（原词本身大写时保留）
    private func tidy(_ t: String, source: String) -> String {
        var t = t.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard target == .en || target == .fr, let f = t.first, f.isUppercase,
              source.first?.isUppercase != true, !(t.count > 1 && t.dropFirst().first?.isUppercase == true) else { return t }
        t.replaceSubrange(t.startIndex...t.startIndex, with: String(f).lowercased())
        return t
    }

    private func latin(_ words: [String]) async {
        var any = false
        for w in words where results[key(w, .la)] == nil {
            let senses = await LatinLexicon.shared.lookup(w)
            any = any || !senses.isEmpty
            guard let s = senses.first else {
                results[key(w, .la)] = Gloss(text: "—", grammar: "词典中未找到", from: .la)
                continue
            }
            let k = key(w, .la)
            latinGrammar[k] = s.grammar
            let short = s.meaning.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespaces) ?? s.meaning
            if target == .en {
                results[k] = Gloss(text: short, grammar: s.grammar, from: .la)
            } else {
                pendingEn[k] = short
            }
        }
        if !any && words.count > 0 && results.isEmpty { notice = "拉丁文词典还没下载好，请联网后再试。" }
        if !pendingEn.isEmpty { ensure(.en, target, en: true) }
    }

    private func ensure(_ from: GlossLang, _ to: GlossLang, en: Bool) {
        let c = TranslationSession.Configuration(source: from.locale, target: to.locale)
        if en {
            if enConfig == nil || enConfig?.target != c.target { enConfig = c } else { enConfig?.invalidate() }
        } else {
            if let p = pair, p == (from, to), config != nil { config?.invalidate() } else { pair = (from, to); config = c }
        }
    }

    func run(_ session: TranslationSession) async {
        let batch = pending
        pending = [:]
        guard !batch.isEmpty else { return }
        let reqs = batch.map { TranslationSession.Request(sourceText: $0.value.word, clientIdentifier: $0.key) }
        do {
            for r in try await session.translations(from: reqs) {
                if let k = r.clientIdentifier, let b = batch[k] { results[k] = Gloss(text: tidy(r.targetText, source: b.word), from: b.lang) }
            }
        } catch {
            notice = "需要先在系统中下载对应的离线语言包（只需一次），然后再点一次。"
        }
    }

    func runEn(_ session: TranslationSession) async {
        let batch = pendingEn
        pendingEn = [:]
        guard !batch.isEmpty else { return }
        let reqs = batch.map { TranslationSession.Request(sourceText: $0.value, clientIdentifier: $0.key) }
        do {
            for r in try await session.translations(from: reqs) {
                if let k = r.clientIdentifier { results[k] = Gloss(text: r.targetText, grammar: latinGrammar[k], from: .la) }
            }
        } catch {
            for (k, v) in batch { results[k] = Gloss(text: v, grammar: latinGrammar[k], from: .la) }   // 退回英文释义
        }
    }
}

// MARK: 界面

/// 左对齐的流式排版（逐词排开正文）
struct WordFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        let rows = arrange(w, subviews)
        return CGSize(width: w, height: rows.reduce(0) { $0 + $1.h } + lineSpacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for row in arrange(b.width, subviews) {
            var x = b.minX
            for i in row.items {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: .unspecified)
                x += s.width + spacing
            }
            y += row.h + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var w: CGFloat = 0; var h: CGFloat = 0 }
    private func arrange(_ maxW: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for (i, v) in subviews.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            let add = rows[rows.count - 1].items.isEmpty ? s.width : s.width + spacing
            if rows[rows.count - 1].w + add > maxW, !rows[rows.count - 1].items.isEmpty { rows.append(Row()) }
            let last = rows.count - 1
            rows[last].w += rows[last].items.isEmpty ? s.width : s.width + spacing
            rows[last].h = max(rows[last].h, s.height)
            rows[last].items.append(i)
        }
        return rows
    }
}

/// 逐词排开的一段正文：被点的那一句，每个词下方依次浮出一行小字译文（行间注），
/// 被点的词用金色下划线标出。正文里不加玻璃——玻璃只留给浮在上层的控件。
struct GlossParagraph: View {
    let para: Int
    let text: String
    let docLang: String
    let fontSize: CGFloat
    let engine: GlossEngine
    /// 书的 id：有文言字典的书（如《论语》）按字排开，点字先给集注字义
    var book: String? = nil
    @State private var tokens: [GlossToken] = []
    @State private var dict: (list: [ClassicalEntry], source: String) = ([], "")
    @State private var frames = GlossFrames()
    @State private var dragFrom: CGPoint?
    @Environment(\.glassStyle) private var style

    private var space: String { "gloss-\(para)" }
    private var lensHere: CGPoint? {
        guard style.lensOn, engine.lensOn, let l = engine.lens, l.para == para else { return nil }
        return l.at
    }

    private var cjk: Bool { docLang == "zh" || docLang == "ja" }
    private var classical: Bool { docLang == "zh" && book.map(ClassicalDictStore.books.contains) == true }

    var body: some View {
        let a = engine.active
        let here = a?.para == para
        WordFlow(spacing: cjk ? 0 : fontSize * 0.28, lineSpacing: fontSize * 0.42) {
            ForEach(tokens) { t in
                let inSentence = here && a?.sentence == t.sentence
                token(t, inSentence: inSentence, tapped: here && a?.token == t.id,
                      order: t.id - (tokens.first { $0.sentence == t.sentence }?.id ?? t.id))
            }
        }
        .coordinateSpace(.named(space))
        .modifier(GlassLensEffect(center: lensHere))
        .overlay(alignment: .topLeading) {
            GeometryReader { g in
                if let at = lensHere {
                    GlassLensRim()
                        .position(at)
                        .gesture(DragGesture(coordinateSpace: .named(space))
                            .onChanged { v in
                                let from = dragFrom ?? at
                                if dragFrom == nil { dragFrom = at }
                                let p = CGPoint(x: min(max(0, from.x + v.translation.width), g.size.width),
                                                y: min(max(0, from.y + v.translation.height), g.size.height))
                                engine.lens = (para, p)
                            }
                            .onEnded { _ in
                                dragFrom = nil
                                openUnderLens()
                            })
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: lensHere == nil)
        .task(id: text) {
            guard classical, let book else { tokens = glossTokens(text); return }
            tokens = classicalTokens(text, words: [])
            dict = await ClassicalDictStore.shared.entries(book: book, text: text)
            if dict.list.contains(where: { $0.c.count > 1 }) { tokens = classicalTokens(text, words: dict.list.map(\.c)) }
            #if DEBUG
            // 截图用：`-glossTap <段号> <字>` 打开后自动点这一段里的这个字
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-glossTap"), args.indices.contains(i + 2), Int(args[i + 1]) == para,
               let t = tokens.first(where: { $0.word == args[i + 2] }) {
                try? await Task.sleep(for: .seconds(2))
                engine.setClassical(dict.list, source: dict.source)
                engine.open(para: para, tokens: tokens, tapped: t, docLang: docLang)
            }
            // 截图用：`-lensDemo <段号> <字>` 打开后在这一段的这个字上放透镜
            if let i = args.firstIndex(of: "-lensDemo"), args.indices.contains(i + 2), Int(args[i + 1]) == para,
               let t = tokens.first(where: { $0.word == args[i + 2] }) {
                try? await Task.sleep(for: .seconds(2))
                engine.lensOn = true
                if let f = frames.box[t.id] { engine.lens = (para, CGPoint(x: f.midX, y: f.midY)) }
            }
            #endif
        }
    }

    /// 致知：镜心下的那个字，像点了它一样给出字义
    private func openUnderLens() {
        guard let at = engine.lens?.at,
              let id = frames.box.first(where: { $0.value.insetBy(dx: -3, dy: -3).contains(at) })?.key,
              let t = tokens.first(where: { $0.id == id }) else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        engine.setClassical(dict.list, source: dict.source)
        engine.open(para: para, tokens: tokens, tapped: t, docLang: docLang)
    }

    @ViewBuilder
    private func token(_ t: GlossToken, inSentence: Bool, tapped: Bool, order: Int) -> some View {
        let g = inSentence ? engine.gloss(t.word, engine.activeLang) : nil
        // 这一章集注解释过的字：句中小字给集注的解释，不给机器翻译
        let cg = inSentence ? engine.classical[t.word]?.meaning : nil
        VStack(alignment: .leading, spacing: 1) {
            Text(t.text)
                .font(.system(size: fontSize, design: .serif))
                .foregroundStyle(tapped ? Moon.gold : Color.primary.opacity(0.92))
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(tapped ? Moon.gold : Moon.gold.opacity(0.35))
                        .frame(height: tapped ? 1.6 : 0.8)
                        .offset(y: 2)
                        .opacity(inSentence ? 1 : 0)
                        .scaleEffect(x: inSentence ? 1 : 0.2, anchor: .leading)
                }
            if inSentence {
                // 文言按字切时，中文目标语给的就是原字本身，不重复显示
                let echo = classical && g?.text == t.word
                Text(cg ?? (echo ? "·" : g?.text ?? "·"))
                    .font(.system(size: max(10, fontSize * 0.56), design: cg == nil ? .default : .serif))
                    .foregroundStyle(tapped || cg != nil ? Moon.gold : Color.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: max(56, fontSize * 6), alignment: .leading)
                    .contentTransition(.opacity)
                    // 逐字：句中第 n 个词晚 n × 0.06 秒浮出
                    .transition(.asymmetric(
                        insertion: AnyTransition.opacity.combined(with: .offset(y: -6))
                            .animation(.smooth(duration: 0.4).delay(Double(min(order, 40)) * 0.06)),
                        removal: .opacity.animation(.easeOut(duration: 0.2))))
                    .animation(.smooth(duration: 0.3), value: g?.text)
            }
        }
        .contentShape(.rect)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { frames.box[t.id] = $0 }
        .onTapGesture {
            if style.lensOn, engine.lensOn, let f = frames.box[t.id] {
                engine.lens = (para, CGPoint(x: f.midX, y: f.midY))
            }
            engine.setClassical(dict.list, source: dict.source)
            engine.open(para: para, tokens: tokens, tapped: t, docLang: docLang)
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            let sentence = tokens.filter { $0.sentence == t.sentence }.map(\.text).joined(separator: cjk ? "" : " ")
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            engine.detailRequest = TranslateRequest(text: t.word, docLang: docLang, context: sentence)
        }
    }
}

/// 底部浮起的释义卡（唯一一块玻璃）：词、语言方向、译文、拉丁文词形；6 秒后自动收起
struct GlossCard: View {
    let engine: GlossEngine

    var body: some View {
        if let w = engine.cardWord {
            let g = engine.gloss(w, engine.activeLang)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(w).font(.system(size: 17, weight: .semibold, design: .serif))
                        Text("\(engine.activeLang.name) → \(engine.target.name)").font(.caption2).foregroundStyle(.secondary)
                    }
                    if let c = engine.classical[w] {
                        // 文言字典：这一章的集注字义在前，机器翻译退到下面一行小字
                        Text(c.g)
                            .font(.system(size: 20, weight: .semibold, design: .serif))
                            .foregroundStyle(Moon.gold)
                            .fixedSize(horizontal: false, vertical: true)
                        if let bh = c.bh {
                            Text(bh)
                                .font(.subheadline)
                                .foregroundStyle(Color.primary.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Label(engine.classicalSource + " · 本章" + (c.bh != nil ? " · 白话为 AI 解释" : ""), systemImage: "book.closed")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let t = g?.text, t != w {
                            Text("机器翻译：\(t)").font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        Text(g?.text ?? "翻译中…")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Moon.gold)
                            .contentTransition(.opacity)
                            .animation(.smooth, value: g?.text)
                    }
                    if let gr = g?.grammar { Text(gr).font(.caption).foregroundStyle(.secondary) }
                    if let n = engine.notice { Text(n).font(.caption2).foregroundStyle(.orange) }
                }
                Spacer(minLength: 0)
                Button { engine.dismiss() } label: { Image(systemName: "xmark").font(.footnote.weight(.semibold)) }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityIdentifier("gloss.card")
        }
    }
}

/// 顶部语言选择：平时收成一枚小胶囊“自动 → 英”，点开展开成选择卡；选好或点了词后自动收起
struct GlossLanguageBar: View {
    @Bindable var engine: GlossEngine
    let close: () -> Void
    @Environment(\.glassStyle) private var style
    @State private var open = false
    @State private var collapse: Task<Void, Never>?
    @Namespace private var ns

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack {
                Spacer(minLength: 0)
                if open { card } else { pill }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .onChange(of: engine.active?.token) { _, v in if v != nil, open { withAnimation(.smooth) { open = false } } }
        .accessibilityIdentifier("gloss.bar")
    }

    private var pill: some View {
        HStack(spacing: 0) {
            Button { withAnimation(.smooth(duration: 0.35)) { open = true } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "character.bubble")
                    Text("\(engine.source.label) → \(engine.target.label)").font(.footnote.weight(.semibold))
                }
                .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 9)
            }
            .accessibilityIdentifier("gloss.pill")
            if style.lensOn {
                // 格物透镜：开着时点字，字上会放一块放大镜
                Button {
                    withAnimation(.smooth(duration: 0.3)) {
                        engine.lensOn.toggle()
                        if !engine.lensOn { engine.lens = nil }
                    }
                } label: {
                    Image(systemName: engine.lensOn ? "magnifyingglass.circle.fill" : "magnifyingglass")
                        .foregroundStyle(engine.lensOn ? Moon.gold : Color.primary)
                        .padding(.horizontal, 6).padding(.vertical, 9)
                }
                .accessibilityIdentifier("gloss.lens")
            }
            Button(action: close) { Image(systemName: "xmark").font(.caption.weight(.bold)).padding(.trailing, 12).padding(.leading, 4).padding(.vertical, 9) }
                .accessibilityIdentifier("gloss.close")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("gloss", in: ns)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("原文", GlossLang.allCases, $engine.source)
            row("译为", GlossLang.targets, $engine.target)
            Text("点正文里任意一个词，这一句会逐词显示译文").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .glassEffectID("gloss", in: ns)
    }

    private func row(_ title: String, _ options: [GlossLang], _ sel: Binding<GlossLang>) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary).frame(width: 30, alignment: .leading)
            ForEach(options) { o in
                let on = sel.wrappedValue == o
                Button(o.label) {
                    withAnimation(.smooth) { sel.wrappedValue = o }
                    collapse?.cancel()
                    collapse = Task {
                        try? await Task.sleep(for: .seconds(1.2))
                        guard !Task.isCancelled else { return }
                        withAnimation(.smooth(duration: 0.35)) { open = false }
                    }
                }
                .font(.footnote.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Moon.gold : Color.primary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(on ? Moon.gold.opacity(0.16) : .clear))
                .buttonStyle(.plain)
            }
        }
    }
}
