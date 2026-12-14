import SwiftUI
import UIKit
import Observation

// MARK: - 数据

struct FullText: Identifiable {
    let id: String
    let label: String     // 例如 “Deutsch” “English” “第一卷”
    var lang: String {
        if id.hasSuffix("-zh") { return "zh" }
        if id.hasSuffix("-en") { return "en" }
        if id.hasSuffix("-la") { return "la" }
        if id.hasSuffix("-fr") { return "fr" }
        if id.hasSuffix("-ar") { return "ar" }
        return "de"
    }
}

/// 每本书可读的全文（只收公有领域版本）
var fullTexts: [String: [FullText]] { coreFullTexts.merging(thinkerFullTexts) { a, _ in a } }

private let coreFullTexts: [String: [FullText]] = [
    "kant-cpr": [FullText(id: "kant-cpr-de", label: "Deutsch"), FullText(id: "kant-cpr-en", label: "English")],
    "hegel-phen": [FullText(id: "hegel-phen-de", label: "Deutsch")],
    "hegel-logic": [FullText(id: "hegel-logic-1-de", label: "第一卷"), FullText(id: "hegel-logic-2-de", label: "第二卷")],
]

/// 原文段落跳转到全文时，用哪个文本（默认该书第一个）
private let passageTextOverride: [String: String] = ["hegel-logic:3": "hegel-logic-2-de",
                                                      "zhuziyulei:1": "zhuziyulei-71-zh"]

func textId(forPassage key: String, book: String) -> String? {
    passageTextOverride[key] ?? fullTexts[book]?.first?.id
}

struct FullDoc: Codable {
    struct Section: Codable {
        let title: String
        let paragraphs: [String]
    }
    let id: String
    let title: String
    let lang: String
    let source: String
    let sections: [Section]
}

/// 下载与缓存
@Observable
final class TextStore {
    static let shared = TextStore()

    enum State {
        case missing, downloading, ready(FullDoc), failed(String)
    }
    private(set) var states: [String: State] = [:]

    /// 段落编号改过的文本：设备上更早下载的旧版要作废重下（否则动画、进度会对错段）
    static let revisions: [String: Int] = ["lunyu-zh": 2, "lunyu-en": 2]
    private var outdated: Set<String> = []
    /// 旧版刚被作废、需要自动重新下载
    func needsRefresh(_ id: String) -> Bool { outdated.contains(id) }

    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("texts", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private func file(_ id: String) -> URL { dir.appendingPathComponent("\(id).json") }

    /// 离线版随 App 附带的全文
    static func bundled(_ folder: String, _ id: String) -> URL? {
        guard let base = Bundle.main.url(forResource: "Bundled", withExtension: nil) else { return nil }
        let u = base.appendingPathComponent(folder).appendingPathComponent("\(id).json")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    /// 读取已缓存的全文（在 .task 中调用，避免在绘制时修改状态）
    func loadCached(_ id: String) {
        if case .ready = states[id] { return }
        if case .downloading = states[id] { return }
        if let need = Self.revisions[id], UserDefaults.standard.integer(forKey: "textRev-\(id)") < need,
           FileManager.default.fileExists(atPath: file(id).path) {
            try? FileManager.default.removeItem(at: file(id))
            outdated.insert(id)
        }
        let src = FileManager.default.fileExists(atPath: file(id).path) ? file(id) : Self.bundled("texts", id)
        if let src, let data = try? Data(contentsOf: src), let doc = try? JSONDecoder().decode(FullDoc.self, from: data) {
            states[id] = .ready(doc)
        } else {
            states[id] = .missing
        }
    }

    /// 只读：不改状态，可在后台线程调用（首页全文搜索用）
    static func readDoc(_ id: String) -> FullDoc? {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("texts", isDirectory: true).appendingPathComponent("\(id).json")
        let src = FileManager.default.fileExists(atPath: d.path) ? d : bundled("texts", id)
        guard let src, let data = try? Data(contentsOf: src) else { return nil }
        return try? JSONDecoder().decode(FullDoc.self, from: data)
    }

    func isDownloaded(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: file(id).path) || Self.bundled("texts", id) != nil
    }

    @MainActor
    func download(_ id: String) async {
        states[id] = .downloading
        do {
            guard let res = await Mirror.shared.fetch("texts/\(id).json"), res.1 == 200 else { throw URLError(.badServerResponse) }
            let data = res.0
            let doc = try JSONDecoder().decode(FullDoc.self, from: data)
            try data.write(to: file(id), options: .atomic)
            UserDefaults.standard.set(Self.revisions[id] ?? 0, forKey: "textRev-\(id)")
            outdated.remove(id)
            states[id] = .ready(doc)
        } catch {
            states[id] = .failed("下载失败，请检查网络后重试。")
        }
    }

    func delete(_ id: String) {
        try? FileManager.default.removeItem(at: file(id))
        states[id] = .missing
    }
}

/// 书签与阅读位置（存在 UserDefaults）
enum ReaderPrefs {
    static func bookmarks(_ id: String) -> Set<Int> {
        if id.hasPrefix("lunyu") { HallProgress.migrateLunyu() }
        return Set((UserDefaults.standard.array(forKey: "bookmarks-\(id)") as? [Int]) ?? [])
    }
    static func setBookmarks(_ id: String, _ s: Set<Int>) {
        UserDefaults.standard.set(Array(s).sorted(), forKey: "bookmarks-\(id)")
    }
    static func lastPosition(_ id: String) -> Int? {
        if id.hasPrefix("lunyu") { HallProgress.migrateLunyu() }
        return UserDefaults.standard.object(forKey: "lastPos-\(id)") as? Int
    }
    static func setLastPosition(_ id: String, _ p: Int) {
        UserDefaults.standard.set(p, forKey: "lastPos-\(id)")
        if p > furthest(id) { UserDefaults.standard.set(p, forKey: "furthest-\(id)") }
    }
    /// 读到过的最远一段，全书结构图用来标“读过”
    static func furthest(_ id: String) -> Int {
        UserDefaults.standard.integer(forKey: "furthest-\(id)")
    }
    /// 最近读的书与版本，首页“继续阅读”用
    static func setLastRead(book: String, text: String) {
        let d = UserDefaults.standard
        if d.string(forKey: "lastBook") != book { d.set(book, forKey: "lastBook") }
        if d.string(forKey: "lastText") != text { d.set(text, forKey: "lastText") }
    }
}

private func normalize(_ s: String) -> String {
    s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
}

/// 从原文节选生成用于在全文里定位的片段
func anchor(from original: String) -> String {
    var s = original.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("…") { s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces) }
    if let r = s.range(of: "…") { s = String(s[..<r.lowerBound]) }
    if let r = s.range(of: "—") { s = String(s[..<r.lowerBound]) }
    s = s.replacingOccurrences(of: "^\\d+\\.\\s*", with: "", options: .regularExpression)
    return String(normalize(s).prefix(40)).trimmingCharacters(in: .whitespaces)
}

// MARK: - 书的全文入口（多个版本时可切换）

struct BookReaderView: View {
    let book: Book
    var initialText: String? = nil
    var query: String? = nil
    var paragraph: Int? = nil
    @State private var volume: String = ""
    @AppStorage("readerLang") private var langRaw = PassageLang.original.rawValue
    /// 截图用：`-readerQueryAny` 让 `-readerQuery` 在切到别的版本（如英译）时也生效
    private static let queryAnyVersion = ProcessInfo.processInfo.arguments.contains("-readerQueryAny")

    var body: some View {
        let texts = fullTexts[book.id] ?? []
        let origLang = texts.first?.lang ?? "en"
        let originals = texts.filter { $0.lang == origLang }
        let lang = PassageLang(rawValue: langRaw) ?? .original
        ZStack {
            Backdrop()
            VStack(spacing: 0) {
                Picker("语言", selection: $langRaw) {
                    ForEach(PassageLang.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                if originals.count > 1 {
                    Picker("卷", selection: $volume) {
                        ForEach(originals) { Text($0.label).tag($0.id) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }
                if !volume.isEmpty {
                    let plan = readingPlan(lang: lang, origLang: origLang, texts: texts)
                    ReaderView(textId: plan.textId, query: plan.textId == volume || Self.queryAnyVersion ? query : nil,
                               targets: plan.targets, hideOriginal: plan.hideOriginal,
                               paragraph: plan.textId == volume ? paragraph : nil)
                        .id("\(plan.textId)|\(langRaw)")
                        .padding(.top, 8)
                }
            }
        }
        .navigationTitle("《\(book.title)》全文")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)      // 阅读时收起首页标签栏，只留阅读页自己的底栏
        .onChange(of: volume) { _, v in
            if !v.isEmpty { ReaderPrefs.setLastRead(book: book.id, text: v) }
        }
        .onAppear {
            if volume.isEmpty {
                let start = initialText ?? texts.first?.id ?? ""
                volume = originals.contains { $0.id == start } ? start : (originals.first?.id ?? start)
                if initialText != nil, query != nil || paragraph != nil { langRaw = PassageLang.original.rawValue }
            }
        }
    }

    /// 选择要显示的文本与需要机器翻译的语言
    private func readingPlan(lang: PassageLang, origLang: String, texts: [FullText]) -> (textId: String, targets: [String], hideOriginal: Bool) {
        switch lang {
        case .original:
            return (volume, [], false)
        case .english:
            if origLang == "en" { return (volume, [], false) }
            if let en = texts.first(where: { $0.lang == "en" }) { return (en.id, [], false) }   // 优先用人工英译
            return (volume, ["en"], true)
        case .chinese:
            if origLang == "zh" { return (volume, [], false) }
            return (volume, ["zh"], true)
        case .all:
            return (volume, ["en", "zh"].filter { $0 != origLang }, false)
        }
    }
}

// MARK: - 阅读器

struct ReaderView: View {
    /// DEBUG：截图时把注疏直接展开（-openComments）
    static var debugOpenComments: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-openComments")
        #else
        false
        #endif
    }

    let textId: String
    var query: String? = nil
    var targets: [String] = []
    var hideOriginal = false
    var paragraph: Int? = nil
    private var store: TextStore { TextStore.shared }

    var body: some View {
        Group {
            switch store.states[textId] {
            case .none:
                ProgressView().frame(maxHeight: .infinity)
            case .some(let state):
                content(state)
            }
        }
        .task {
            store.loadCached(textId)
            if ProcessInfo.processInfo.arguments.contains("-autoDownload") || store.needsRefresh(textId),
               case .missing = store.states[textId] {
                await store.download(textId)
            }
        }
    }

    @ViewBuilder
    private func content(_ state: TextStore.State) -> some View {
        switch state {
        case .ready(let doc):
            ReaderContent(doc: doc, query: query, targets: targets, hideOriginal: hideOriginal, paragraph: paragraph)
        case .downloading:
            VStack(spacing: 14) {
                ProgressView()
                Text("正在下载全文……").font(.subheadline).foregroundStyle(Color.primary.opacity(0.7))
            }
            .padding(28)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            .frame(maxHeight: .infinity)
        case .failed(let msg):
            downloadCard(message: msg)
        case .missing:
            downloadCard(message: "下载一次后可离线阅读。")
        }
    }

    private func downloadCard(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "text.book.closed").font(.system(size: 40)).foregroundStyle(Color.primary.opacity(0.8))
            Text(message).font(.subheadline).foregroundStyle(Color.primary.opacity(0.75)).multilineTextAlignment(.center)
            Button {
                Task { await TextStore.shared.download(textId) }
            } label: {
                Label("下载全文", systemImage: "arrow.down.circle").padding(.horizontal, 6).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
        }
        .padding(28)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(24)
        .frame(maxHeight: .infinity)
    }
}

private struct Para: Identifiable {
    let id: Int
    let section: Int
    let text: String
}

private struct ReaderContent: View {
    let doc: FullDoc
    let query: String?
    let targets: [String]
    let hideOriginal: Bool
    var paragraph: Int? = nil

    @State private var zh = Translator(target: "zh")
    @State private var en = Translator(target: "en")
    private func translator(_ lang: String) -> Translator { lang == "zh" ? zh : en }

    @AppStorage("readerFont") private var fontSize = 18.0
    @State private var paras: [Para] = []
    @State private var sectionStart: [Int] = []
    @State private var bookmarks: Set<Int> = []
    @State private var highlight: Int?
    @State private var sheet: Sheet?
    @State private var pendingJump: Int?
    @State private var anims: [Int: AnimScene] = [:]
    @State private var animScores: [Int] = []
    @State private var basicAnims = false
    @State private var comments: CommentDoc?
    #if DEBUG
    struct DebugPara: Identifiable { let id: Int }
    @State private var debugCommentPara: DebugPara?
    #endif
    /// 白话版：段落指纹 → 白话译文与一句话要点
    @State private var plain: [Int: PlainItem] = [:]
    @AppStorage("plainMode") private var plainMode = "both"     // orig 原文 / both 对照 / plain 白话
    /// 德英对照：另一版本按段对齐的文字（段号 → 文字）
    @State private var parallel: [Int: String] = [:]
    @State private var parallelLang = ""
    @AppStorage("parallelOn") private var parallelOn = true
    @AppStorage("termsOn") private var termsOn = true
    @State private var termDoc: TermDoc?
    /// 这本书的概念星图（目录菜单里打开全书星图）
    @State private var conceptDoc: ConceptDoc?
    @State private var termOpen: KantTerm?
    @State private var plainLabel: String?
    @State private var playing: AnimPlay?
    @State private var gloss = GlossEngine()
    @State private var translateReq: TranslateRequest?
    @State private var eudicMissing = false
    @State private var glossOn = ProcessInfo.processInfo.arguments.contains("-gloss")
    @State private var discussing: DiscussionTarget?
    /// 点开了操作条的段落（动画 · 讨论 · 书签）
    @State private var active: Int?
    /// 大致读到的段落，用来显示底栏进度
    @State private var current = 0
    /// 往下读时收起底栏
    @State private var barHidden = false
    @State private var scrollMark: CGFloat = 0

    struct AnimPlay: Identifiable { let scene: AnimScene; let text: String; var id: String { scene.anchor + "|" + text.prefix(40) } }

    enum Sheet: String, Identifiable { case toc, search, bookmarks, supreme, reading, antinomy, structure, terms, concepts; var id: String { rawValue } }

    private var supremeItems: [SupremeItem] {
        anims.filter { $0.value.supreme }.map { SupremeItem(para: $0.key, scene: $0.value) }.sorted { $0.para < $1.para }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text(doc.title)
                        .font(.system(size: 26, weight: .semibold, design: .serif))
                        .foregroundStyle(Color.primary)
                    Text(doc.source).font(.caption).foregroundStyle(Color.primary.opacity(0.5))
                    if !supremeItems.isEmpty {
                        supremeHeader
                    }
                    if !targets.isEmpty {
                        let broken = targets.map { translator($0) }.first { $0.failed != nil }
                        VStack(alignment: .leading, spacing: 10) {
                            Label(broken?.failed ?? translationNote,
                                  systemImage: broken != nil ? "exclamationmark.triangle" : (targets.allSatisfy { translator($0).credit != nil } ? "book.closed" : "translate"))
                            if let t = broken, t.needsDownload {
                                Button {
                                    t.retry()
                                } label: {
                                    Label("下载语言包", systemImage: "arrow.down.circle").font(.callout.weight(.semibold))
                                }
                                .buttonStyle(.glassProminent)
                                Text("也可以在 设置 → App → 翻译 → 下载语言 中提前下载。")
                                    .font(.caption2)
                                    .foregroundStyle(Color.primary.opacity(0.5))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(Color.primary.opacity(0.7))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    }
                    ForEach(paras) { p in
                        if sectionStart.indices.contains(p.section), sectionStart[p.section] == p.id {
                            Text(doc.sections[p.section].title)
                                .font(.system(.title3, design: .serif).weight(.semibold))
                                .foregroundStyle(Moon.silver)
                                .padding(.top, 18)
                        }
                        paragraph(p)
                            .id(p.id)
                            .onAppear { ReaderPrefs.setLastPosition(doc.id, p.id); current = p.id }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 40)
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in
                // 往下读超过一小段就收起底栏，往回滑或回到页首再展开
                if y < 60 {
                    if barHidden { withAnimation(.smooth(duration: 0.3)) { barHidden = false } }
                    scrollMark = y
                } else if y - scrollMark > 40 {
                    if !barHidden { withAnimation(.smooth(duration: 0.3)) { barHidden = true } }
                    scrollMark = y
                } else if scrollMark - y > 40 {
                    if barHidden { withAnimation(.smooth(duration: 0.3)) { barHidden = false } }
                    scrollMark = y
                }
            }
            .onChange(of: pendingJump) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(target, anchor: .top) }
                highlight = target
                pendingJump = nil
                Task {
                    try? await Task.sleep(for: .seconds(2.5))
                    withAnimation { if highlight == target { highlight = nil } }
                }
                #if DEBUG
                // 截图用：跳到 -readerQuery 那段之后，再打开结构图，或把这一段的注疏滚进屏幕
                let dargs = ProcessInfo.processInfo.arguments
                if doc.id.hasPrefix("kant-cpr"), dargs.contains("-openStructure") {
                    Task { try? await Task.sleep(for: .seconds(1)); sheet = .structure }
                }
                if ReaderView.debugOpenComments {
                    Task {
                        try? await Task.sleep(for: .seconds(2.5))
                        proxy.scrollTo(target, anchor: .bottom)
                        try? await Task.sleep(for: .seconds(1))
                        proxy.scrollTo(target, anchor: .bottom)
                    }
                }
                #endif
            }
            .task {
                guard paras.isEmpty else { return }
                for lang in targets where !AlignedTexts.hasHuman(doc.id, target: lang) {
                    translator(lang).setup(textId: doc.id, sourceLang: doc.lang)
                }
                build()
                // 有人工译本（如《论语》的理雅各英译）就直接用，不再机器翻译
                for lang in targets where AlignedTexts.hasHuman(doc.id, target: lang) {
                    if let h = await AlignedTexts.human(for: doc.id, target: lang) {
                        translator(lang).useHuman(textId: doc.id, paragraphs: h.paras, credit: h.credit)
                    } else {
                        translator(lang).setup(textId: doc.id, sourceLang: doc.lang)
                    }
                }
                Task { await DiscussionStore.shared.loadBook(doc.id) }   // 全球讨论：每段的评论数
                bookmarks = ReaderPrefs.bookmarks(doc.id)
                try? await Task.sleep(for: .milliseconds(150))
                if let p = paragraph, p < paras.count {
                    pendingJump = p
                } else if let q = query, let hit = firstMatch(q) {
                    pendingJump = hit
                } else if let last = ReaderPrefs.lastPosition(doc.id), last > 0 {
                    proxy.scrollTo(last, anchor: .top)
                }
                #if DEBUG
                // 截图用：`-openAntinomy` 打开二律背反对照
                if doc.id.hasPrefix("kant-cpr"), ProcessInfo.processInfo.arguments.contains("-openAntinomy") { sheet = .antinomy }
                // 截图用：`-openStructure` 没有 -readerQuery 时直接打开；有的话等跳完再开（见 pendingJump）
                if doc.id.hasPrefix("kant-cpr"), ProcessInfo.processInfo.arguments.contains("-openStructure"), query == nil {
                    sheet = .structure
                }
                #endif
                if AlignedTexts.hasParallel(doc.id), let pa = await AlignedTexts.parallel(for: doc.id) {
                    parallelLang = pa.lang
                    parallel = Dictionary(uniqueKeysWithValues: pa.paras.enumerated().filter { !$0.element.isEmpty }.map { ($0.offset, $0.element) })
                }
                termDoc = await TermStore.shared.load(doc.id)
                #if DEBUG
                // 截图用：`-termCard <中文术语>` 打开术语卡，`-openTerms` 打开术语表
                let targs = ProcessInfo.processInfo.arguments
                if let i = targs.firstIndex(of: "-termCard"), targs.indices.contains(i + 1) {
                    try? await Task.sleep(for: .seconds(2))
                    termOpen = termDoc?.terms.first { $0.zh == targs[i + 1] }
                }
                if targs.contains("-openTerms"), termDoc != nil { sheet = .terms }
                #endif
                conceptDoc = await ConceptStore.shared.load(doc.id)
                #if DEBUG
                // 截图用：`-openConcepts` 打开全书概念星图
                if targs.contains("-openConcepts"), conceptDoc != nil {
                    try? await Task.sleep(for: .seconds(1.5))
                    sheet = .concepts
                }
                #endif
                comments = await CommentStore.shared.load(doc.id)
                #if DEBUG
                // 截图用：`-commentPreview <段号>` 把那一段的注疏单独展开在一页里
                if let i = targs.firstIndex(of: "-commentPreview"), targs.indices.contains(i + 1), let n = Int(targs[i + 1]) {
                    debugCommentPara = DebugPara(id: n)
                }
                #endif
                if let pd = await PlainStore.shared.load(doc.id) {
                    var m: [Int: PlainItem] = [:]
                    for p in paras { if let it = pd.items[Nostr.fingerprint(p.text)] { m[p.id] = it } }
                    plain = m
                    plainLabel = pd.label
                }
                if let ad = await AnimStore.shared.load(doc.id) {
                    var m: [Int: AnimScene] = [:]
                    for s in ad.scenes { if let i = firstMatch(s.anchor), m[i] == nil { m[i] = s } }
                    anims = m
                    animScores = ad.scores ?? []
                    basicAnims = ad.basic ?? false
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                // 底栏只留三样：目录（含搜索、书签、至高目录）、进度、阅读设置
                Menu {
                    Button("目录", systemImage: "list.bullet") { sheet = .toc }
                    Button("书内搜索", systemImage: "magnifyingglass") { sheet = .search }
                    Button("书签", systemImage: "bookmark") { sheet = .bookmarks }
                    if !supremeItems.isEmpty {
                        Button("至高目录", systemImage: "crown") { sheet = .supreme }
                    }
                    if conceptDoc != nil {
                        Button("概念星图", systemImage: "sparkles") { sheet = .concepts }
                    }
                    if doc.id.hasPrefix("kant-cpr") {
                        Button("全书结构", systemImage: "building.columns") { sheet = .structure }
                        if termDoc != nil {
                            Button("康德术语表", systemImage: "character.book.closed") { sheet = .terms }
                        }
                        Button("二律背反对照", systemImage: "arrow.left.arrow.right") { sheet = .antinomy }
                    }
                } label: {
                    Label("目录", systemImage: "list.bullet")
                }
                .accessibilityIdentifier("reader.nav")
                Spacer()
                progressLabel
                Spacer()
                Button("阅读设置", systemImage: "textformat.size") { sheet = .reading }
                    .accessibilityIdentifier("reader.aa")
            }
        }
        .toolbar(barHidden ? .hidden : .visible, for: .bottomBar)
        .onChange(of: glossOn) { _, on in if !on { gloss.dismiss(); gloss.lensOn = false; gloss.lens = nil } }
        .translationTask(zh.config) { session in await zh.run(session) }
        .translationTask(en.config) { session in await en.run(session) }
        .translationTask(gloss.config) { session in await gloss.run(session) }
        .translationTask(gloss.enConfig) { session in await gloss.runEn(session) }
        .safeAreaInset(edge: .top) {
            if glossOn {
                GlossLanguageBar(engine: gloss) { withAnimation(.smooth) { glossOn = false; gloss.dismiss() } }
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .safeAreaInset(edge: .bottom) {
            if glossOn { GlossCard(engine: gloss) }
        }
        .sheet(item: $translateReq) { r in TranslatePanel(req: r, engine: gloss) }
        .sheet(item: $discussing) { t in DiscussionView(target: t) }
        .sheet(item: $termOpen) { t in
            if let td = termDoc { TermCardView(term: t, doc: td, current: current) { p in termOpen = nil; jump(p) } }
        }
        .onChange(of: gloss.detailRequest?.id) { _, _ in
            if let d = gloss.detailRequest { translateReq = d; gloss.detailRequest = nil }
        }
        .alert("没有找到欧路词典", isPresented: $eudicMissing) { Button("好") {} } message: { Text("请先在 App Store 安装“欧路词典”，再从这里查词。") }
        .sheet(item: $playing) { a in
            ParagraphAnimSheet(scene: a.scene, text: a.text, lang: doc.lang, textId: doc.id)
        }
        #if DEBUG
        .sheet(item: $debugCommentPara) { d in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if paras.indices.contains(d.id) {
                            Text(paras[d.id].text.prefix(260) + "…")
                                .font(.system(size: 15, design: .serif)).foregroundStyle(.secondary)
                        }
                        if let c = comments {
                            let notes = c.sources.compactMap { s in s.items[String(d.id)].map { (s.name, $0) } }
                            CommentaryBox(notes: notes,
                                          info: Dictionary(c.sources.map { ($0.name, [$0.author, $0.note].compactMap { $0 }.joined(separator: "\n")) }) { a, _ in a },
                                          para: d.id, startOpen: true)
                        }
                    }
                    .padding(20)
                }
                .navigationTitle("第 \(d.id) 段的注疏")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        #endif
        .sheet(item: $sheet) { s in
            switch s {
            case .toc: TOCSheet(doc: doc, starts: sectionStart) { jump($0) }
            case .search: SearchSheet(paras: paras) { jump($0) }
            case .bookmarks: BookmarkSheet(paras: paras, marks: bookmarks) { jump($0) }
            case .antinomy: AntinomyCompareView(textId: doc.id) { jump($0) }
            case .structure: KantStructureView(textId: doc.id, total: paras.count, current: current) { jump($0) }
            case .terms:
                if let td = termDoc { TermGlossaryView(doc: td, current: current) { jump($0) } }
            case .concepts:
                if let cd = conceptDoc { BookConceptMapView(doc: cd, texts: paras.map(\.text), current: current) { jump($0) } }
            case .supreme: SupremeCatalogSheet(items: supremeItems, total: paras.count) { jump($0) }
            case .reading: ReadingSettingsSheet(fontSize: $fontSize, plainMode: $plainMode, hasPlain: !plain.isEmpty, glossOn: $glossOn,
                                                parallelOn: $parallelOn, termsOn: termDoc == nil ? nil : $termsOn,
                                                parallelName: parallel.isEmpty ? nil : (parallelLang == "de" ? "对照德文原文" : "对照 Meiklejohn 英译"))
            }
        }
    }

    /// 至高版的书：页首金色横幅，显示进度，点开至高目录或跳到下一段至高
    private var supremeHeader: some View {
        let items = supremeItems
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "crown.fill").foregroundStyle(Moon.gold)
                    .frame(width: 34, height: 34)
                    .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.3)), in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text("至高版").font(.system(size: 17, weight: .semibold, design: .serif))
                    Text("\(items.count) / \(paras.count) 段：手写动画 · 公式 · 数学分析 · 评注")
                        .font(.caption.monospacedDigit()).foregroundStyle(Color.primary.opacity(0.6))
                }
            }
            ProgressView(value: Double(items.count), total: Double(max(1, paras.count))).tint(Moon.gold)
            HStack(spacing: 8) {
                Button { sheet = .supreme } label: { Label("至高目录", systemImage: "list.star") }
                    .buttonStyle(.glassProminent).tint(Moon.gold.opacity(0.85))
                if let first = items.first {
                    Button { jump(first.para) } label: { Label("从第一段至高读起", systemImage: "arrow.down.to.line") }
                        .buttonStyle(.glass)
                }
            }
            .font(.caption.weight(.semibold))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.15)), in: .rect(cornerRadius: 20))
        .accessibilityIdentifier("reader.supremeHeader")
    }

    /// 这一段有没有可以点开的普通 / 进阶动画（至高、精讲另有金色按钮）
    private func hasSideAnim(_ p: Para) -> Bool {
        if let s = anims[p.id] { return !s.isCore }
        return basicAnims
    }

    /// 点开时才生成普通动画
    private func sideScene(_ p: Para) -> AnimScene? {
        if let s = anims[p.id] { return s }
        guard basicAnims else { return nil }
        return basicScene(text: p.text, lang: doc.lang, score: animScores.indices.contains(p.id) ? animScores[p.id] : nil)
    }

    private func sideAnimLabel(_ p: Para) -> String {
        if let s = anims[p.id], s.isPlus {
            return "进阶 · \(s.caption ?? "动画")" + (s.score.map { " \($0)分" } ?? "")
        }
        let score = anims[p.id]?.score ?? (animScores.indices.contains(p.id) ? animScores[p.id] : nil)
        return "动画" + (score.map { " \($0)分" } ?? "")
    }

    /// 段尾小标记：◆ 进阶动画、▷ 普通动画、讨论数；点一下展开操作条
    private func marker(_ p: Para) -> some View {
        let open = active == p.id
        let plus = anims[p.id]?.isPlus == true
        let n = DiscussionStore.shared.count(DiscussionTarget(textId: doc.id, text: p.text, title: doc.title).anchor)
        return Button {
            withAnimation(.smooth(duration: 0.25)) { active = open ? nil : p.id }
        } label: {
            HStack(spacing: 8) {
                if plus {
                    Image(systemName: "diamond.fill").foregroundStyle(Moon.gold)
                } else if hasSideAnim(p) {
                    Image(systemName: "play.circle")
                }
                if n > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                        Text("\(n)")
                    }
                    .foregroundStyle(Moon.gold)
                }
                Image(systemName: open ? "chevron.up" : "ellipsis")
            }
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(Color.primary.opacity(open ? 0.7 : 0.35))
            .padding(.vertical, 4)
            .padding(.leading, 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel(open ? "收起这一段的操作" : "这一段的动画、讨论与书签")
        .accessibilityIdentifier("reader.paraMarker")
    }

    /// 点开段尾标记后浮出的玻璃操作条
    private func actionBar(_ p: Para) -> some View {
        let marked = bookmarks.contains(p.id)
        let target = DiscussionTarget(textId: doc.id, text: p.text, title: doc.title)
        let n = DiscussionStore.shared.count(target.anchor)
        return GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if hasSideAnim(p) {
                    Button {
                        if let s = sideScene(p) { playing = AnimPlay(scene: s, text: p.text) }
                    } label: {
                        Label(sideAnimLabel(p), systemImage: anims[p.id]?.isPlus == true ? "diamond.fill" : "play.circle")
                            .lineLimit(1)
                    }
                    .accessibilityIdentifier("reader.paraAnim")
                }
                Button { discussing = target } label: {
                    Label(n > 0 ? "讨论 \(n)" : "讨论", systemImage: "bubble.left.and.bubble.right")
                        .lineLimit(1)
                }
                .accessibilityIdentifier("discuss.open")
                Button {
                    if marked { bookmarks.remove(p.id) } else { bookmarks.insert(p.id) }
                    ReaderPrefs.setBookmarks(doc.id, bookmarks)
                } label: {
                    Label(marked ? "取消书签" : "书签", systemImage: marked ? "bookmark.fill" : "bookmark")
                        .lineLimit(1)
                }
            }
            .font(.caption.weight(.medium))
            .buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    /// 底栏中间：当前小节与阅读进度
    private var progressLabel: some View {
        let total = max(1, paras.count)
        let at = min(max(current, 0), total - 1)
        let section = paras.indices.contains(at) ? paras[at].section : 0
        let title = doc.sections.indices.contains(section) ? doc.sections[section].title : doc.title
        return VStack(spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: 150)
            ProgressView(value: Double(at + 1), total: Double(total))
                .tint(Moon.gold)
                .frame(width: 110)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，已读 \(Int(Double(at + 1) / Double(total) * 100))%")
    }

    private func paragraph(_ p: Para) -> some View {
        let marked = bookmarks.contains(p.id)
        let supreme = anims[p.id]?.supreme == true
        return HStack(alignment: .top, spacing: 8) {
            if marked {
                Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(Moon.gold).padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 8) {
                if glossOn {
                    GlossParagraph(para: p.id, text: hideOriginal ? (translator(targets.first ?? "zh").text(for: p.id) ?? p.text) : p.text,
                                   docLang: hideOriginal && translator(targets.first ?? "zh").text(for: p.id) != nil ? (targets.first ?? "zh") : doc.lang,
                                   fontSize: fontSize, engine: gloss, book: hideOriginal ? nil : doc.id)
                } else if !hideOriginal && !(plainMode == "plain" && plain[p.id] != nil) {
                    selectable(p.text, p: p, marked: marked, size: fontSize, serif: true, opacity: 0.9, spacing: fontSize * 0.35)
                }
                if plainMode != "orig", let pl = plain[p.id] {
                    PlainBlock(item: pl, fontSize: fontSize, alone: plainMode == "plain", label: plainLabel)
                }
                ForEach(targets, id: \.self) { lang in
                    let t = translator(lang).text(for: p.id)
                    let off = translator(lang).failed != nil
                    if !(t == nil && off && !hideOriginal) {
                        if let t, t.isEmpty {
                            // 人工译本里这一段没有对应（如德文原文里英译没有的段落）
                            EmptyView()
                        } else if let t, !glossOn || !hideOriginal {
                            selectable(t, p: p, marked: marked, size: hideOriginal ? fontSize : fontSize - 2, serif: lang != "zh",
                                       opacity: hideOriginal ? 0.9 : 0.65, spacing: fontSize * 0.3, lang: lang)
                        } else if t == nil {
                            Text(hideOriginal ? p.text : "翻译中…")
                                .font(.system(size: hideOriginal ? fontSize : fontSize - 2, design: lang == "zh" ? .default : .serif))
                                .foregroundStyle(Color.primary.opacity(0.35))
                                .lineSpacing(fontSize * 0.3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                // 康德术语卡：这段出现的关键术语
                if termsOn, let td = termDoc {
                    let ts = td.terms(at: p.id)
                    if !ts.isEmpty {
                        TermChips(terms: ts, english: doc.id.hasSuffix("-en")) { termOpen = $0 }
                    }
                }
                // 德英对照：英译下面是对应的德文原文，德文下面是对应的英译
                if parallelOn, !targets.contains(parallelLang), let other = parallel[p.id], !other.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(parallelLang == "de" ? "德文原文" : "Meiklejohn 英译")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Moon.gold.opacity(0.85))
                        selectable(other, p: p, marked: marked, size: fontSize - 2, serif: true,
                                   opacity: 0.62, spacing: fontSize * 0.3, lang: parallelLang)
                    }
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Moon.gold.opacity(0.35)).frame(width: 2)
                    }
                    .accessibilityIdentifier("reader.parallel")
                }
                if let c = comments {
                    let notes = c.sources.compactMap { s in s.items[String(p.id)].map { (s.name, $0) } }
                    if !notes.isEmpty {
                        CommentaryBox(notes: notes, info: Dictionary(c.sources.map { ($0.name, [$0.author, $0.note].compactMap { $0 }.joined(separator: "\n")) }) { a, _ in a },
                                      gloss: gloss, glossOn: glossOn, para: p.id,
                                      onTranslate: { sel in translateReq = TranslateRequest(text: sel, docLang: "en") },
                                      onEudic: { sel in DictPiP.shared.show(sel) },
                                      startOpen: ReaderView.debugOpenComments)
                    }
                }
                // 至高与精讲段落保留金色入口；其余段落的动画、讨论、书签收进段尾小标记，点开才出现
                if let s = anims[p.id], s.isCore {
                    Button {
                        playing = AnimPlay(scene: s, text: p.text)
                    } label: {
                        Label("\(s.supreme ? "至高" : "精讲") · \(s.title)", systemImage: s.supreme ? "crown.fill" : "sparkles")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Moon.gold.opacity(0.85))
                }
                marker(p)
                if active == p.id {
                    actionBar(p)
                }
            }
            .onAppear { for lang in targets { translator(lang).request(p.id, p.text) } }
        }
        .padding(highlight == p.id || supreme ? 12 : 0)
        .padding(.top, supreme ? 14 : 0)
        .background {
            if supreme {
                // 至高段落：一层清透的 Liquid Glass、细金边，右上角一枚静止的金色皇冠
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.clear)
                    .glassEffect(highlight == p.id ? Glass.regular.tint(Moon.gold.opacity(0.18)) : Glass.clear,
                                 in: .rect(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Moon.gold.opacity(0.3), lineWidth: 0.7))
                    // 只有正在读的那段有随手动的光；整本至高版每段都加会掉帧
                    .tiltSheen(RoundedRectangle(cornerRadius: 18, style: .continuous), strength: 0.5, enabled: highlight == p.id)
                    .overlay(alignment: .topTrailing) { SupremeCrown().padding(6) }
            } else if highlight == p.id {
                RoundedRectangle(cornerRadius: 16).fill(Color.clear)
                    .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.25)), in: .rect(cornerRadius: 16))
            }
        }
    }

    /// 可选中的正文：长按选词、拖动选长句；菜单里有翻译、欧路词典、书签
    private func selectable(_ text: String, p: Para, marked: Bool, size: CGFloat, serif: Bool, opacity: CGFloat,
                            spacing: CGFloat, lang: String? = nil) -> some View {
        SelectableText(text: text, size: size, serif: serif, opacity: opacity, lineSpacing: spacing,
                       onTranslate: { sel in translateReq = TranslateRequest(text: sel, docLang: lang ?? doc.lang,
                                                                              context: sel.count < 30 ? text : nil) },
                       onEudic: { sel in DictPiP.shared.show(sel) },
                       bookmark: (marked ? "移除书签" : "加入书签", {
                           if marked { bookmarks.remove(p.id) } else { bookmarks.insert(p.id) }
                           ReaderPrefs.setBookmarks(doc.id, bookmarks)
                       }))
    }

    /// 译文出处说明：人工译本写明译者，机器翻译提醒仅供参考
    private var translationNote: String {
        func name(_ l: String) -> String { l == "zh" ? "中文" : "English" }
        let human = targets.compactMap { l in translator(l).credit.map { "\(name(l)) 为\($0)" } }
        let machine = targets.filter { translator($0).credit == nil }
        var parts: [String] = []
        if !human.isEmpty { parts.append(human.joined(separator: "；") + "（人工翻译）。") }
        if !machine.isEmpty {
            parts.append("\(machine.map(name).joined(separator: "、")) 为 Apple 设备端机器翻译，读到哪里翻译到哪里，仅供参考。")
        }
        return parts.joined(separator: " ")
    }

    private func build() {
        var out: [Para] = []
        var starts: [Int] = []
        for (si, s) in doc.sections.enumerated() {
            starts.append(out.count)
            for t in s.paragraphs { out.append(Para(id: out.count, section: si, text: t)) }
        }
        paras = out
        sectionStart = starts
    }

    private func firstMatch(_ q: String) -> Int? {
        let needle = normalize(q)
        guard !needle.isEmpty else { return nil }
        if let hit = paras.first(where: { $0.text.contains(needle) }) { return hit.id }
        // 四库本等无标点文本：忽略标点再比较
        let bare = stripPunct(needle)
        guard bare.count >= 6 else { return nil }
        return paras.first { stripPunct($0.text).contains(bare) }?.id
    }

    private func stripPunct(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter {
            !CharacterSet.punctuationCharacters.contains($0) && !CharacterSet.symbols.contains($0)
                && !CharacterSet.whitespacesAndNewlines.contains($0)
        }))
    }

    private func jump(_ target: Int) {
        sheet = nil
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            pendingJump = target
        }
    }
}

// MARK: - 阅读设置（Aa）

/// 字号、读法、逐字翻译、深浅色集中在一处，原来分散在底栏的几个按钮里
private struct ReadingSettingsSheet: View {
    @Binding var fontSize: Double
    @Binding var plainMode: String
    let hasPlain: Bool
    @Binding var glossOn: Bool
    @Binding var parallelOn: Bool
    var termsOn: Binding<Bool>?
    var parallelName: String?
    @AppStorage("appearance") private var appearance = "dark"

    var body: some View {
        NavigationStack {
            Form {
                Section("字号") {
                    HStack(spacing: 12) {
                        Image(systemName: "textformat.size.smaller")
                        Slider(value: $fontSize, in: 13...28, step: 1)
                            .accessibilityLabel("字号")
                        Image(systemName: "textformat.size.larger")
                    }
                    .foregroundStyle(Color.primary.opacity(0.7))
                }
                if hasPlain {
                    Section("读法") {
                        Picker("读法", selection: $plainMode) {
                            Text("原文").tag("orig")
                            Text("对照").tag("both")
                            Text("白话").tag("plain")
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("reader.plain")
                    }
                }
                if let parallelName {
                    Section {
                        Toggle(isOn: $parallelOn) { Label(parallelName, systemImage: "text.alignleft") }
                            .accessibilityIdentifier("reader.parallelToggle")
                    } footer: {
                        Text("每段下面显示另一个版本里对应的段落。英译把一些德文长段拆成了几段，对应关系是按段落自动算出来的。")
                    }
                }
                if let termsOn {
                    Section {
                        Toggle(isOn: termsOn) { Label("术语卡", systemImage: "character.book.closed") }
                    } footer: {
                        Text("每段末尾列出这段的康德术语，点开看通行译名和一句白话说明（AI 解读）。")
                    }
                }
                Section {
                    Toggle(isOn: $glossOn) { Label("逐字翻译", systemImage: "character.bubble") }
                        .accessibilityIdentifier("reader.gloss")
                } footer: {
                    Text("打开后点任意一个词就能看到翻译。")
                }
                Section("底色") {
                    Picker("底色", selection: $appearance) {
                        Text("深色").tag("dark")
                        Text("白底黑字").tag("light")
                        Text("跟随系统").tag("system")
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("阅读设置")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - 目录 / 搜索 / 书签

private struct TOCSheet: View {
    let doc: FullDoc
    let starts: [Int]
    let go: (Int) -> Void
    var body: some View {
        NavigationStack {
            List(Array(doc.sections.enumerated()), id: \.offset) { i, s in
                Button {
                    if starts.indices.contains(i) { go(starts[i]) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.body).foregroundStyle(Color.primary).lineLimit(2)
                        Text("\(s.paragraphs.count) 段").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("目录")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

private struct SearchSheet: View {
    let paras: [Para]
    let go: (Int) -> Void
    @State private var q = ""

    var body: some View {
        let needle = q.trimmingCharacters(in: .whitespaces)
        let hits = needle.count < 2 ? [] : Array(paras.filter { $0.text.localizedCaseInsensitiveContains(needle) }.prefix(200))
        NavigationStack {
            List {
                if needle.count >= 2 {
                    Section("\(hits.count >= 200 ? "200+" : "\(hits.count)") 处结果") {
                        ForEach(hits) { p in
                            Button { go(p.id) } label: {
                                Text(snippet(p.text, needle))
                                    .font(.callout).foregroundStyle(Color.primary).lineLimit(3)
                            }
                        }
                    }
                }
            }
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索全文")
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
    }

    private func snippet(_ text: String, _ needle: String) -> String {
        guard let r = text.range(of: needle, options: .caseInsensitive) else { return String(text.prefix(140)) }
        let start = text.index(r.lowerBound, offsetBy: -60, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(r.upperBound, offsetBy: 80, limitedBy: text.endIndex) ?? text.endIndex
        let head = start == text.startIndex ? "" : "…"
        let tail = end == text.endIndex ? "" : "…"
        return head + String(text[start..<end]) + tail
    }
}

private struct BookmarkSheet: View {
    let paras: [Para]
    let marks: Set<Int>
    let go: (Int) -> Void
    var body: some View {
        NavigationStack {
            List {
                if marks.isEmpty {
                    Text("长按任意段落即可加入书签。").foregroundStyle(.secondary)
                }
                ForEach(marks.sorted(), id: \.self) { i in
                    if paras.indices.contains(i) {
                        Button { go(i) } label: {
                            Text(paras[i].text).font(.callout).foregroundStyle(Color.primary).lineLimit(3)
                        }
                    }
                }
            }
            .navigationTitle("书签")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
