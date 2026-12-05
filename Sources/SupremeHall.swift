import SwiftUI
import Observation

// MARK: - 至高馆
// 至高版的独立模块：按“部 → 章 → 段”浏览全书的至高动画，带全书结构图与学习进度。
// Liquid Glass 只用在浮在内容之上的控件（继续学习、随机一段、工具栏、搜索）；内容卡片保持素净。

struct HallDoc: Codable {
    struct Chapter: Codable, Hashable, Identifiable {
        let title: String
        let en: String
        let from: Int
        let to: Int
        var id: Int { from }
        func contains(_ p: Int) -> Bool { p >= from && p <= to }
    }
    struct Part: Codable, Hashable, Identifiable {
        let title: String
        let en: String
        let icon: String
        let chapters: [Chapter]
        var id: String { title }
        var from: Int { chapters.first?.from ?? 0 }
        var to: Int { chapters.last?.to ?? 0 }
        func contains(_ p: Int) -> Bool { p >= from && p <= to }
    }
    struct Item: Codable, Hashable, Identifiable {
        let p: Int      // 段号
        let s: Int      // 动画在 anims 文件中的序号
        let t: String   // 标题
        let f: String   // 公式
        var id: Int { p }
    }
    let book: String
    let text: String
    var total: Int? = nil
    let parts: [Part]
    let items: [Item]

    func items(in c: Chapter) -> [Item] { items.filter { c.contains($0.p) } }
    func items(in p: Part) -> [Item] { items.filter { p.contains($0.p) } }
}

/// 学习进度：看过哪些段、最后看到哪里
enum HallProgress {
    static func seen(_ book: String) -> Set<Int> {
        if book == "lunyu" { migrateLunyu() }
        return Set((UserDefaults.standard.array(forKey: "hallSeen-\(book)") as? [Int]) ?? [])
    }
    static func mark(_ book: String, _ p: Int) {
        var s = seen(book); s.insert(p)
        UserDefaults.standard.set(Array(s).sorted(), forKey: "hallSeen-\(book)")
        UserDefaults.standard.set(p, forKey: "hallLast-\(book)")
    }
    static func last(_ book: String) -> Int? {
        if book == "lunyu" { migrateLunyu() }
        return UserDefaults.standard.object(forKey: "hallLast-\(book)") as? Int
    }
}

@Observable
@MainActor
final class HallStore {
    static let shared = HallStore()
    private(set) var docs: [String: HallDoc] = [:]
    private(set) var anims: [String: AnimDoc] = [:]
    private(set) var failed: Set<String> = []
    /// 进度变化时递增，让界面刷新
    var rev = 0

    func load(_ book: String) async {
        guard docs[book] == nil, let tid = supremeBooks[book] else { return }
        failed.remove(book)
        async let hallData = Mirror.shared.fetch("anims/\(tid).hall.json")
        async let animDoc = AnimStore.shared.load(tid)
        if let h = await hallData, h.1 == 200, let d = try? JSONDecoder().decode(HallDoc.self, from: h.0) {
            docs[book] = d
        } else {
            failed.insert(book)
        }
        if let a = await animDoc { anims[book] = a }
        let ts = TextStore.shared
        ts.loadCached(tid)
        if case .missing = ts.states[tid] { await ts.download(tid) }
        if case .failed = ts.states[tid] { await ts.download(tid) }
        // 目录和全文段数对不上：说明设备上的全文是旧版，重新下载
        if let total = docs[book]?.total, case .ready(let doc)? = ts.states[tid],
           doc.sections.reduce(0, { $0 + $1.paragraphs.count }) != total {
            await ts.download(tid)
        }
        // 动画文件是旧版（目录里的标题对不上）：再取一次
        if let d = docs[book], let a = anims[book], !consistent(d, a) {
            if let fresh = await AnimStore.shared.reload(tid) { anims[book] = fresh }
        }
    }

    private func consistent(_ d: HallDoc, _ a: AnimDoc) -> Bool {
        d.items.prefix(40).allSatisfy { it in it.s < a.scenes.count && a.scenes[it.s].title == it.t }
    }

    func ensureAnims(_ book: String) async {
        guard anims[book] == nil, let tid = supremeBooks[book], let a = await AnimStore.shared.load(tid) else { return }
        anims[book] = a
    }

    func scene(_ book: String, _ it: HallDoc.Item) -> AnimScene? {
        guard let a = anims[book] else { return nil }
        // 目录和动画文件可能来自不同时刻的缓存：序号对不上时按标题找，宁可不显示也不显示错的
        if it.s >= 0, it.s < a.scenes.count, a.scenes[it.s].title == it.t { return a.scenes[it.s] }
        return a.scenes.first { $0.title == it.t }
    }

    func paragraph(_ book: String, _ p: Int) -> String? {
        guard let tid = supremeBooks[book], case .ready(let doc)? = TextStore.shared.states[tid] else { return nil }
        var i = p
        for s in doc.sections {
            if i < s.paragraphs.count { return s.paragraphs[i] }
            i -= s.paragraphs.count
        }
        return nil
    }

    func mark(_ book: String, _ p: Int) { HallProgress.mark(book, p); rev += 1 }
}

/// 正在播放：一串段落与起点
struct HallPlay: Identifiable {
    let items: [HallDoc.Item]
    let start: Int
    var id: Int { items[start].p }
}

// MARK: 首页

struct SupremeHallView: View {
    let book: Book
    @State private var store = HallStore.shared
    @State private var q = ""
    @State private var playing: HallPlay?
    @State private var map = true

    var body: some View {
        ZStack {
            Backdrop()
            if let doc = store.docs[book.id] {
                content(doc)
            } else if store.failed.contains(book.id) {
                ContentUnavailableView {
                    Label("至高馆暂时打不开", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("目录需要联网下载一次。")
                } actions: {
                    Button("重试") { Task { await store.load(book.id) } }.buttonStyle(.glassProminent)
                }
            } else {
                ProgressView("正在打开至高馆…")
            }
        }
        .navigationTitle("至高馆")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜索标题或公式")
        .task { await store.load(book.id) }
        .fullScreenCover(item: $playing) { pl in
            if let doc = store.docs[book.id] { SupremePlayer(book: book, doc: doc, items: pl.items, index: pl.start) }
        }
    }

    @ViewBuilder
    private func content(_ doc: HallDoc) -> some View {
        let _ = store.rev
        let seen = HallProgress.seen(book.id)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                if !q.isEmpty {
                    searchResults(doc, seen: seen)
                } else {
                    hero(doc, seen: seen)
                    HStack {
                        Text(map ? "全书结构" : "目录").font(.system(size: 20, weight: .semibold, design: .serif))
                        Spacer()
                        Picker("视图", selection: $map) {
                            Image(systemName: "building.columns").tag(true)
                            Image(systemName: "list.bullet").tag(false)
                        }
                        .pickerStyle(.segmented).frame(width: 110)
                        .accessibilityIdentifier("hall.viewPicker")
                    }
                    if map { ArchitectureMap(doc: doc, book: book, seen: seen, play: play) }
                    ForEach(doc.parts) { part in partSection(doc, part, seen: seen) }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    // 顶部：书名、总进度环、继续学习
    private func hero(_ doc: HallDoc, seen: Set<Int>) -> some View {
        let done = doc.items.filter { seen.contains($0.p) }.count
        let lastItem = HallProgress.last(book.id).flatMap { l in doc.items.first { $0.p == l } }
        let next = lastItem.flatMap { li in doc.items.first { $0.p > li.p && !seen.contains($0.p) } }
            ?? doc.items.first { !seen.contains($0.p) } ?? doc.items.first
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                ProgressRing(value: Double(done) / Double(max(1, doc.items.count)), lineWidth: 7)
                    .frame(width: 74, height: 74)
                    .overlay {
                        VStack(spacing: 0) {
                            Image(systemName: "crown.fill").font(.system(size: 15)).foregroundStyle(Moon.gold)
                            Text("\(Int((Double(done) / Double(max(1, doc.items.count)) * 100).rounded()))%")
                                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        }
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text("《\(book.title)》").font(.system(size: 26, weight: .semibold, design: .serif))
                    Text("\(doc.items.count)\(doc.total.map { " / \($0)" } ?? "") 段至高动画 · 已学 \(done) 段")
                        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    Text("动画 · 分步公式 · 数学分析 · 音标 · \(supremeShelf.first { $0.book == book.id }?.notes ?? "评注")")
                        .font(.caption2).foregroundStyle(Color.primary.opacity(0.5))
                }
            }
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    if let next {
                        Button { play(next) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lastItem == nil ? "从头开始" : "继续学习").font(.caption.weight(.semibold))
                                Text(next.t).font(.subheadline.weight(.semibold)).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Moon.gold)
                        .accessibilityIdentifier("hall.continue")
                    }
                    Button { if let r = doc.items.randomElement() { play(r) } } label: {
                        Image(systemName: "shuffle").font(.title3).frame(width: 30, height: 34)
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("随机一段")
                }
            }
        }
    }

    private func partSection(_ doc: HallDoc, _ part: HallDoc.Part, seen: Set<Int>) -> some View {
        let items = doc.items(in: part)
        let done = items.filter { seen.contains($0.p) }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: part.icon).font(.body).foregroundStyle(Moon.gold).frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(part.title).font(.system(size: 19, weight: .semibold, design: .serif))
                    Text(part.en).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(done)/\(items.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(Array(part.chapters.enumerated()), id: \.element.id) { i, ch in
                    if i > 0 { Divider().padding(.leading, 14) }
                    NavigationLink {
                        HallChapterView(book: book, doc: doc, chapter: ch, part: part)
                    } label: {
                        chapterRow(doc, ch, seen: seen)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hall.chapter.\(ch.from)")
                }
            }
            .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.primary.opacity(0.07), lineWidth: 0.5))
        }
    }

    private func chapterRow(_ doc: HallDoc, _ ch: HallDoc.Chapter, seen: Set<Int>) -> some View {
        let items = doc.items(in: ch)
        let done = items.filter { seen.contains($0.p) }.count
        let f = Double(done) / Double(max(1, items.count))
        return HStack(spacing: 12) {
            ProgressRing(value: f, lineWidth: 3).frame(width: 22, height: 22)
                .overlay { if f >= 1 { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Moon.gold) } }
            VStack(alignment: .leading, spacing: 2) {
                Text(ch.title).font(.callout.weight(.medium)).foregroundStyle(Color.primary)
                Text(ch.en).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(items.count) 段").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Moon.dim)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .contentShape(.rect)
    }

    private func searchResults(_ doc: HallDoc, seen: Set<Int>) -> some View {
        let hits = doc.items.filter { $0.t.localizedCaseInsensitiveContains(q) || $0.f.localizedCaseInsensitiveContains(q) }
        return VStack(alignment: .leading, spacing: 8) {
            Text("找到 \(hits.count) 段").font(.caption).foregroundStyle(.secondary)
            ForEach(hits.prefix(200)) { it in
                Button { play(it) } label: { HallItemRow(item: it, seen: seen.contains(it.p), chapter: doc.parts.flatMap(\.chapters).first { $0.contains(it.p) }?.title) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func play(_ it: HallDoc.Item) {
        guard let doc = store.docs[book.id], let i = doc.items.firstIndex(of: it) else { return }
        playing = HallPlay(items: doc.items, start: i)
    }
}

// MARK: 全书结构图：六根立柱，柱身按学习进度灌注金色

struct ArchitectureMap: View {
    let doc: HallDoc
    let book: Book
    let seen: Set<Int>
    let play: (HallDoc.Item) -> Void
    @State private var appear = false

    var body: some View {
        if doc.parts.count < 4 { chapterColumns } else { partColumns }
    }

    /// 篇章多而部少的书（如《论语》二十篇）：每篇一根细柱，柱高按篇幅
    private var chapterColumns: some View {
        let chs = doc.parts.flatMap { p in p.chapters.map { (p, $0) } }
        let maxLen = chs.map { $0.1.to - $0.1.from + 1 }.max() ?? 1
        return VStack(spacing: 0) {
            Capsule().fill(LinearGradient(colors: [Moon.gold.opacity(0.55), Moon.gold.opacity(0.25)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 6).padding(.horizontal, 4)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(chs, id: \.1.id) { pc in
                    let part = pc.0, ch = pc.1
                    let items = doc.items(in: ch)
                    let len = ch.to - ch.from + 1
                    let done = items.filter { seen.contains($0.p) }.count
                    NavigationLink {
                        HallChapterView(book: book, doc: doc, chapter: ch, part: part)
                    } label: {
                        VStack(spacing: 4) {
                            Pillar(fill: appear ? Double(done) / Double(max(1, len)) : 0, ready: Double(items.count) / Double(max(1, len)))
                                .frame(height: 60 + 110 * Double(len) / Double(maxLen))
                            Text(String(ch.title.prefix(2))).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(Color.primary.opacity(0.75))
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.12)).frame(height: 5).padding(.top, 6)
            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.07)).frame(height: 5).padding(.horizontal, -6).padding(.top, 3)
        }
        .padding(.vertical, 6)
        .onAppear { withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(0.15)) { appear = true } }
        .accessibilityIdentifier("hall.map")
    }

    private var partColumns: some View {
        let maxN = doc.parts.map { doc.items(in: $0).count }.max() ?? 1
        return VStack(spacing: 0) {
            // 檐口
            Capsule().fill(LinearGradient(colors: [Moon.gold.opacity(0.55), Moon.gold.opacity(0.25)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 6).padding(.horizontal, 4)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(doc.parts) { part in
                    let items = doc.items(in: part)
                    let done = items.filter { seen.contains($0.p) }.count
                    let h = 70 + 120 * Double(items.count) / Double(maxN)
                    NavigationLink {
                        HallPartView(book: book, doc: doc, part: part)
                    } label: {
                        VStack(spacing: 6) {
                            Pillar(fill: appear ? Double(done) / Double(max(1, items.count)) : 0)
                                .frame(height: h)
                            Image(systemName: part.icon).font(.caption).foregroundStyle(Moon.gold)
                            Text(part.title.replacingOccurrences(of: "先验", with: ""))
                                .font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(Color.primary.opacity(0.75))
                            Text("\(items.count)").font(.system(size: 9).monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hall.pillar.\(part.from)")
                }
            }
            .padding(.top, 8)
            // 台基
            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.12)).frame(height: 5).padding(.top, 6)
            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.07)).frame(height: 5).padding(.horizontal, -6).padding(.top, 3)
        }
        .padding(.vertical, 6)
        .onAppear { withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(0.15)) { appear = true } }
        .accessibilityIdentifier("hall.map")
    }
}

/// 一根带凹槽的立柱，进度从底部升起
struct Pillar: View {
    let fill: Double
    /// 已至高化的比例（尚未完成的书）：柱身下段浅金表示已有动画
    var ready: Double = 1
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.06))
                if ready < 1 {
                    RoundedRectangle(cornerRadius: 5).fill(Moon.gold.opacity(0.14)).frame(height: g.size.height * ready)
                }
                RoundedRectangle(cornerRadius: 5)
                    .fill(LinearGradient(colors: [Moon.gold.opacity(0.85), Moon.gold.opacity(0.45)], startPoint: .bottom, endPoint: .top))
                    .frame(height: g.size.height * fill)
                // 凹槽
                HStack(spacing: g.size.width / 5) {
                    ForEach(0..<3, id: \.self) { _ in
                        Capsule().fill(Color.white.opacity(0.18)).frame(width: 1.2)
                    }
                }
                .padding(.vertical, 6)
                RoundedRectangle(cornerRadius: 5).stroke(Color.primary.opacity(0.12), lineWidth: 0.6)
            }
        }
    }
}

struct ProgressRing: View {
    let value: Double
    var lineWidth: CGFloat = 4
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(Moon.gold, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.6), value: value)
        }
    }
}

struct HallItemRow: View {
    let item: HallDoc.Item
    let seen: Bool
    var chapter: String? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(item.p + 1)")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(seen ? Moon.gold : Color.secondary)
                .frame(width: 36, alignment: .trailing)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.t).font(.callout.weight(.semibold)).foregroundStyle(Color.primary)
                if !item.f.isEmpty {
                    Text(item.f).font(.system(size: 13, design: .serif)).foregroundStyle(Moon.gold).lineLimit(1)
                }
                if let chapter { Text(chapter).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Image(systemName: seen ? "checkmark.circle.fill" : "play.circle")
                .font(.title3).foregroundStyle(seen ? Moon.gold : Color.primary.opacity(0.35))
        }
        .padding(.vertical, 10).padding(.horizontal, 12)
        .background(Color.primary.opacity(0.035), in: .rect(cornerRadius: 14))
        .contentShape(.rect)
    }
}

// MARK: 部、章

struct HallPartView: View {
    let book: Book
    let doc: HallDoc
    let part: HallDoc.Part
    @State private var store = HallStore.shared

    var body: some View {
        let _ = store.rev
        let seen = HallProgress.seen(book.id)
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Label(part.en, systemImage: part.icon).font(.footnote).foregroundStyle(Moon.gold)
                    ForEach(part.chapters) { ch in
                        let items = doc.items(in: ch)
                        let done = items.filter { seen.contains($0.p) }.count
                        NavigationLink {
                            HallChapterView(book: book, doc: doc, chapter: ch, part: part)
                        } label: {
                            HStack(spacing: 14) {
                                ProgressRing(value: Double(done) / Double(max(1, items.count)), lineWidth: 4).frame(width: 40, height: 40)
                                    .overlay { Text("\(items.count)").font(.system(size: 11, weight: .semibold).monospacedDigit()) }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ch.title).font(.system(size: 17, weight: .semibold, design: .serif)).foregroundStyle(Color.primary)
                                    Text(ch.en).font(.caption).foregroundStyle(.secondary)
                                    if let first = items.first {
                                        Text(first.f).font(.system(size: 12, design: .serif)).foregroundStyle(Moon.gold.opacity(0.9)).lineLimit(1)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Moon.dim)
                            }
                            .padding(14)
                            .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 18))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle(part.title)
        .navigationBarTitleDisplayMode(.large)
    }
}

struct HallChapterView: View {
    let book: Book
    let doc: HallDoc
    let chapter: HallDoc.Chapter
    let part: HallDoc.Part
    @State private var store = HallStore.shared
    @State private var playing: HallPlay?

    var body: some View {
        let _ = store.rev
        let seen = HallProgress.seen(book.id)
        let items = doc.items(in: chapter)
        let done = items.filter { seen.contains($0.p) }.count
        ZStack {
            Backdrop()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        ProgressRing(value: Double(done) / Double(max(1, items.count)), lineWidth: 5).frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(chapter.en).font(.caption).foregroundStyle(.secondary)
                            Text("\(part.title) · 已学 \(done) / \(items.count) 段").font(.footnote.monospacedDigit())
                        }
                    }
                    .padding(.bottom, 6)
                    ForEach(items) { it in
                        Button { play(it) } label: { HallItemRow(item: it, seen: seen.contains(it.p)) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("hall.item.\(it.p)")
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle(chapter.title)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let next = items.first(where: { !seen.contains($0.p) }) ?? items.first {
                    Button("播放本章", systemImage: "play.fill") { play(next) }
                }
            }
        }
        .fullScreenCover(item: $playing) { pl in
            SupremePlayer(book: book, doc: doc, items: pl.items, index: pl.start)
        }
    }

    private func play(_ it: HallDoc.Item) {
        let items = doc.items(in: chapter)
        guard let i = items.firstIndex(of: it) else { return }
        playing = HallPlay(items: items, start: i)
    }
}


// MARK: 至高馆书架

struct SupremeLibraryView: View {
    @State private var store = HallStore.shared
    var body: some View {
        let _ = store.rev
        ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("每一段都有手写动画、分步公式、数学分析、音标与经典评注。")
                        .font(.footnote).foregroundStyle(.secondary)
                    ForEach(supremeShelf, id: \.book) { entry in
                        if let b = findBook(entry.book) {
                            NavigationLink { SupremeHallView(book: b) } label: { shelfCard(b, notes: entry.notes) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("shelf.\(entry.book)")
                        }
                    }
                }
                .padding(18)
            }
        }
        .navigationTitle("至高馆")
        .navigationBarTitleDisplayMode(.large)
        .task { for e in supremeShelf { await store.load(e.book) } }
    }

    private func shelfCard(_ b: Book, notes: String) -> some View {
        let doc = store.docs[b.id]
        let seen = HallProgress.seen(b.id)
        let n = doc?.items.count ?? 0
        let done = doc?.items.filter { seen.contains($0.p) }.count ?? 0
        return HStack(spacing: 16) {
            ProgressRing(value: Double(done) / Double(max(1, n)), lineWidth: 5)
                .frame(width: 54, height: 54)
                .overlay { Image(systemName: "crown.fill").font(.system(size: 15)).foregroundStyle(Moon.gold) }
            VStack(alignment: .leading, spacing: 4) {
                Text("《\(b.title)》").font(.system(size: 21, weight: .semibold, design: .serif)).foregroundStyle(Color.primary)
                Text(b.original).font(.caption).foregroundStyle(.secondary)
                if let doc {
                    Text("\(n)\(doc.total.map { " / \($0)" } ?? "") 段至高 · 已学 \(done) · \(notes)")
                        .font(.caption2.monospacedDigit()).foregroundStyle(Color.primary.opacity(0.6))
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Moon.dim)
        }
        .padding(16)
        .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Moon.gold.opacity(0.18), lineWidth: 0.6))
    }
}
