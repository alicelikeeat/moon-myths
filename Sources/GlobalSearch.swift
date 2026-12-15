import SwiftUI
import Observation

// MARK: - 至高版：哪些书参与“至高化”、进度多少

/// 参与至高化的书 → 用来统计进度的全文（英译段号最全）
let supremeBooks: [String: String] = ["kant-cpr": "kant-cpr-en", "lunyu": "lunyu-zh", "daodejing": "daodejing-zh",
                                       "freud-dreams": "freud-dreams-en", "freud-lectures": "freud-lectures-en"]
/// 至高馆书架的顺序与评注者
let supremeShelf: [(book: String, notes: String)] = [("kant-cpr", "Kemp Smith 评注"), ("lunyu", "朱熹《论语集注》"), ("daodejing", "王弼《老子注》"),
                                                        ("freud-dreams", "《精神分析引论》互注"), ("freud-lectures", "《梦的解析》互注")]

struct SupremeInfo {
    let count: Int          // 已升级为至高级的段落数
    let total: Int          // 全书段落数
    var fraction: Double { total == 0 ? 0 : Double(count) / Double(total) }
}

@Observable
@MainActor
final class SupremeStore {
    static let shared = SupremeStore()
    private(set) var info: [String: SupremeInfo] = [:]

    func load(_ bookId: String) async {
        guard let tid = supremeBooks[bookId], let doc = await AnimStore.shared.load(tid) else { return }
        let n = doc.scenes.filter(\.supreme).count
        info[bookId] = SupremeInfo(count: n, total: doc.scores?.count ?? max(n, 1))
    }
}

/// 书页顶部的至高版横幅
struct SupremeBanner: View {
    let book: Book
    private var store: SupremeStore { SupremeStore.shared }

    var body: some View {
        let i = store.info[book.id]
        NavigationLink {
            SupremeHallView(book: book)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill")
                        .font(.title3)
                        .foregroundStyle(Moon.gold)
                        .frame(width: 42, height: 42)
                        .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.3)), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("至高馆").font(.system(size: 20, weight: .semibold, design: .serif))
                        Text("逐段手写动画 · 随节拍点亮的公式 · 数学分析 · Kemp Smith 评注")
                            .font(.caption).foregroundStyle(Color.primary.opacity(0.65))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Moon.dim)
                }
                if let i {
                    ProgressView(value: i.fraction).tint(Moon.gold)
                    Text("已升级 \(i.count) / \(i.total) 段（\(Int((i.fraction * 100).rounded()))%）")
                        .font(.caption.monospacedDigit()).foregroundStyle(Color.primary.opacity(0.6))
                }
            }
            .foregroundStyle(Color.primary)
            .padding(16)
            .contentShape(.rect(cornerRadius: 24))
            .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.18)).interactive(), in: .rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("book.supreme")
        .task { await store.load(book.id) }
    }
}

// MARK: - 全文索引（只读已下载 / 随 App 附带的全文）

struct TextHit: Identifiable, Sendable {
    let bookId: String
    let textId: String
    let para: Int
    let text: String
    var id: String { "\(textId)#\(para)" }
}

actor TextIndex {
    static let shared = TextIndex()
    private var cache: [String: [String]] = [:]

    private func paras(_ id: String) -> [String]? {
        if let p = cache[id] { return p }
        guard let doc = TextStore.readDoc(id) else { return nil }
        let p = doc.sections.flatMap(\.paragraphs)
        cache[id] = p
        return p
    }

    func search(_ q: String, in ids: [(book: String, text: String)], limit: Int = 150) -> [TextHit] {
        var out: [TextHit] = []
        for (b, t) in ids {
            guard let ps = paras(t) else { continue }
            for (i, p) in ps.enumerated() where p.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                out.append(TextHit(bookId: b, textId: t, para: i, text: p))
                if out.count >= limit { return out }
            }
            if Task.isCancelled { return out }
        }
        return out
    }
}

// MARK: - 首页搜索

private struct ChapterHit: Identifiable {
    let book: Book
    let index: Int
    let chapter: Chapter
    var id: String { "\(book.id)#\(index)" }
}

private struct SceneHit: Identifiable {
    let bookId: String
    let scene: AnimScene
    var id: String { bookId + "|" + scene.anchor }
}

struct SupremeItem: Identifiable {
    let para: Int
    let scene: AnimScene
    var id: Int { para }
}

struct GlobalSearchView: View {
    var initial: String = ""
    /// 作为首页的搜索标签：输入框在底部，没有“完成”按钮
    var inTab = false
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @State private var hits: [TextHit] = []
    @State private var searching = false
    @State private var supremeDocs: [String: AnimDoc] = [:]
    @State private var downloading: (done: Int, total: Int)?
    @State private var refresh = 0

    private var allBooks: [Book] {
        var seen = Set<String>()
        return (library.flatMap(\.books) + thinkerWorks.values.flatMap { $0 }).filter { seen.insert($0.id).inserted }
    }
    private var allTexts: [(book: String, text: String)] {
        fullTexts.keys.sorted().flatMap { b in (fullTexts[b] ?? []).map { (book: b, text: $0.id) } }
    }
    private var needle: String { q.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func has(_ s: String) -> Bool {
        s.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if needle.isEmpty { intro } else { results }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $q, placement: inTab ? .automatic : .navigationBarDrawer(displayMode: .always), prompt: "人物、书名、章节、至高动画、全文")
            .toolbar {
                if !inTab {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完成", systemImage: "xmark") { dismiss() }
                    }
                }
            }
            .task {
                if q.isEmpty { q = initial }
                for (b, t) in supremeBooks {
                    if let d = await AnimStore.shared.load(t) { supremeDocs[b] = d }
                }
            }
            .task(id: "\(needle)|\(refresh)") {
                let n = needle
                guard n.count >= 2 else { hits = []; searching = false; return }
                searching = true
                try? await Task.sleep(for: .milliseconds(300))
                if Task.isCancelled { return }
                let ids = allTexts.filter { TextStore.shared.isDownloaded($0.text) }
                let r = await TextIndex.shared.search(n, in: ids)
                if !Task.isCancelled { hits = r; searching = false }
            }
        }
    }

    // 还没输入时：说明能搜什么、已下载多少全文
    private var intro: some View {
        let total = allTexts.count
        let have = allTexts.filter { TextStore.shared.isDownloaded($0.text) }.count
        return VStack(alignment: .leading, spacing: 12) {
            Label("一次搜遍全部内容", systemImage: "magnifyingglass")
                .font(.system(size: 22, weight: .semibold, design: .serif))
            Text("人物 · 书名 · 章节动画 · 至高段落的标题、公式与数学分析 · 已下载的全文")
                .font(.subheadline).foregroundStyle(Color.primary.opacity(0.7))
            VStack(alignment: .leading, spacing: 8) {
                Text("全文：已下载 \(have) / \(total) 部").font(.callout.weight(.semibold))
                if let d = downloading {
                    ProgressView(value: Double(d.done), total: Double(max(1, d.total))).tint(Moon.gold)
                    Text("正在下载 \(d.done) / \(d.total)…").font(.caption).foregroundStyle(.secondary)
                } else if have < total {
                    Text("未下载的书只能搜到书名与章节。全部下载约需几十 MB。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button {
                        Task { await downloadAll() }
                    } label: {
                        Label("下载全部全文", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.glassProminent)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
        }
        .accessibilityIdentifier("search.intro")
    }

    private func downloadAll() async {
        let missing = allTexts.filter { !TextStore.shared.isDownloaded($0.text) }
        downloading = (0, missing.count)
        for (i, t) in missing.enumerated() {
            await TextStore.shared.download(t.text)
            downloading = (i + 1, missing.count)
        }
        downloading = nil
        refresh += 1
    }

    @ViewBuilder
    private var results: some View {
        let people = thinkers.filter { has($0.name) || has(fullName($0)) || has($0.thesis) }.prefix(20)
        let books = allBooks.filter { has($0.title) || has($0.original) || has($0.summary) }.prefix(20)
        let chapters: [ChapterHit] = Array(allBooks.flatMap { b in b.chapters.enumerated().compactMap { pair in
            let c = pair.element
            return (has(c.title) || has(c.thesis) || has(c.formula)) ? ChapterHit(book: b, index: pair.offset, chapter: c) : nil } }.prefix(30))
        let supreme: [SceneHit] = Array(supremeDocs.keys.sorted().flatMap { bid in
            (supremeDocs[bid]?.scenes ?? []).filter { s in
                s.supreme && (has(s.title) || has(s.caption ?? "") || has(s.formula ?? "") || has(s.analysis ?? ""))
            }.map { SceneHit(bookId: bid, scene: $0) }
        }.prefix(40))

        if !people.isEmpty {
            header("人物", people.count)
            ForEach(Array(people)) { t in
                NavigationLink { ThinkerBooksView(thinker: t) } label: {
                    row(icon: "person.fill", title: t.name, sub: "\(fullName(t)) · \(t.thesis)")
                }.buttonStyle(.plain)
            }
        }
        if !books.isEmpty {
            header("书籍", books.count)
            ForEach(Array(books)) { b in
                NavigationLink { BookView(book: b) } label: {
                    row(icon: supremeBooks[b.id] != nil ? "crown.fill" : "book.closed", title: "《\(b.title)》",
                        sub: "\(b.original) · \(b.year)", gold: supremeBooks[b.id] != nil)
                }.buttonStyle(.plain)
            }
        }
        if !supreme.isEmpty {
            header("至高动画", supreme.count)
            ForEach(supreme) { h in
                if let b = findBook(h.bookId) {
                    NavigationLink {
                        BookReaderView(book: b, initialText: supremeBooks[h.bookId], query: h.scene.anchor)
                    } label: {
                        row(icon: "crown.fill", title: h.scene.title, sub: h.scene.formula ?? h.scene.caption ?? "", gold: true)
                    }.buttonStyle(.plain)
                }
            }
        }
        if !chapters.isEmpty {
            header("章节动画", chapters.count)
            ForEach(chapters) { h in
                NavigationLink { ChapterView(book: h.book, index: h.index) } label: {
                    row(icon: "sparkles", title: h.chapter.title, sub: "《\(h.book.title)》 · \(h.chapter.thesis)")
                }.buttonStyle(.plain)
            }
        }
        header(searching ? "全文（搜索中…）" : "全文", hits.count)
        if hits.isEmpty && !searching {
            Text(needle.count < 2 ? "输入两个字以上搜索全文" : "已下载的全文中没有找到")
                .font(.caption).foregroundStyle(.secondary)
        }
        ForEach(hits) { h in
            if let b = findBook(h.bookId) {
                NavigationLink {
                    BookReaderView(book: b, initialText: h.textId, paragraph: h.para)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("《\(b.title)》· \(fullTexts[h.bookId]?.first { $0.id == h.textId }?.label ?? "") · 第 \(h.para + 1) 段")
                            .font(.caption2).foregroundStyle(Moon.gold)
                        highlighted(h.text)
                            .font(.system(size: 15, design: .serif))
                            .foregroundStyle(Color.primary.opacity(0.85))
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect(cornerRadius: 18))
                    .glassEffect(Glass.regular.interactive(), in: .rect(cornerRadius: 18))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func header(_ title: String, _ n: Int) -> some View {
        HStack {
            Text(title).font(.footnote.weight(.semibold))
            Text("\(n)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
        }
        .foregroundStyle(Color.primary.opacity(0.7))
        .padding(.top, 12)
        .accessibilityIdentifier("search.section.\(title)")
    }

    private func row(icon: String, title: String, sub: String, gold: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.callout)
                .foregroundStyle(gold ? Moon.gold : Color.primary.opacity(0.85))
                .frame(width: 38, height: 38)
                .glassEffect(Glass.regular.tint(gold ? Moon.gold.opacity(0.28) : Color.primary.opacity(0.1)), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(1)
                Text(sub).font(.caption).foregroundStyle(Color.primary.opacity(0.6)).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Moon.dim)
        }
        .padding(12)
        .contentShape(.rect(cornerRadius: 20))
        .glassEffect(Glass.regular.interactive(), in: .rect(cornerRadius: 20))
    }

    /// 摘出命中处前后一段，并把命中的词标成金色
    private func highlighted(_ text: String) -> Text {
        let opts: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        guard let r = text.range(of: needle, options: opts) else { return Text(String(text.prefix(160))) }
        let start = text.index(r.lowerBound, offsetBy: -50, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(r.upperBound, offsetBy: 110, limitedBy: text.endIndex) ?? text.endIndex
        let head = (start == text.startIndex ? "" : "…") + String(text[start..<r.lowerBound])
        let tail = String(text[r.upperBound..<end]) + (end == text.endIndex ? "" : "…")
        return Text(head) + Text(String(text[r])).bold().foregroundColor(Moon.gold) + Text(tail)
    }
}

/// 搜索结果里的人物：列出名下的书
struct ThinkerBooksView: View {
    let thinker: Thinker
    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(thinker.name).font(.system(size: 32, weight: .semibold, design: .serif))
                    Text(fullName(thinker)).font(.footnote).foregroundStyle(.secondary)
                    Text(thinker.thesis).font(.subheadline).foregroundStyle(Color.primary.opacity(0.75)).padding(.bottom, 6)
                    let books = booksFor(thinker)
                    if books.isEmpty {
                        Text("暂缺可用的公有领域全文。").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(books) { b in
                        NavigationLink { BookView(book: b) } label: {
                            HStack {
                                Image(systemName: supremeBooks[b.id] != nil ? "crown.fill" : "book.closed")
                                    .foregroundStyle(supremeBooks[b.id] != nil ? Moon.gold : Color.primary)
                                Text("《\(b.title)》").font(.body.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Moon.dim)
                            }
                            .foregroundStyle(Color.primary)
                            .padding(16)
                            .contentShape(.rect(cornerRadius: 20))
                            .glassEffect(Glass.regular.interactive(), in: .rect(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 阅读页：至高目录

struct SupremeCatalogSheet: View {
    let items: [SupremeItem]
    let total: Int
    let go: (Int) -> Void
    @State private var q = ""

    var body: some View {
        let list = q.isEmpty ? items : items.filter { $0.scene.title.localizedCaseInsensitiveContains(q) || ($0.scene.formula ?? "").localizedCaseInsensitiveContains(q) }
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("至高版", systemImage: "crown.fill").font(.headline).foregroundStyle(Moon.gold)
                        ProgressView(value: Double(items.count), total: Double(max(1, total))).tint(Moon.gold)
                        Text("本书已升级 \(items.count) / \(total) 段").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                Section("按原文顺序") {
                    ForEach(list) { it in
                        Button { go(it.para) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text("\(it.para + 1)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                    Text(it.scene.title).font(.callout.weight(.semibold)).foregroundStyle(Color.primary)
                                }
                                if let f = it.scene.formula {
                                    Text(f).font(.system(size: 13, design: .serif)).foregroundStyle(Moon.gold).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $q, prompt: "搜索至高段落")
            .navigationTitle("至高目录")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
