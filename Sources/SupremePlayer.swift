import SwiftUI

// MARK: - 至高馆播放页
// 上方固定动画舞台，下面一条玻璃控制条（播放、节拍点、上一段 / 下一段），
// 公式条随节拍点亮；底部用分段标签切换“原文 / 数学 / 符号 / 评注”，左右滑动切段。
// Liquid Glass 只用在舞台、控制条、标签和关闭按钮这些浮动层上；正文区保持素净。

struct SupremePlayer: View {
    let book: Book
    let doc: HallDoc
    let items: [HallDoc.Item]
    @State var index: Int
    @State private var store = HallStore.shared
    @State private var forward = true
    @State private var immersive = false
    @AppStorage("animLang") private var lang = "zh"
    /// 译好的动画：记下它属于哪一段、哪种语言，切换后旧结果不会再冒出来
    @State private var translated: (key: String, scene: AnimScene)?
    @State private var busy = false
    private func trKey(_ i: Int) -> String { "\(items[i].p)|\(lang)" }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let it = items[index]
        ZStack {
            Backdrop()
            if let orig = store.scene(book.id, it) {
                let tr = lang == "zh" ? nil : translated.flatMap { $0.key == trKey(index) ? $0.scene : nil }
                let sc = tr ?? orig
                PlayerPage(book: book, item: it, scene: sc, text: store.paragraph(book.id, it.p) ?? orig.anchor,
                           chapter: doc.parts.flatMap(\.chapters).first { $0.contains(it.p) }?.title ?? "",
                           position: "\(index + 1) / \(items.count)",
                           immersive: $immersive,
                           hasPrev: index > 0, hasNext: index < items.count - 1,
                           go: go, close: { dismiss() }, langBusy: busy)
                    .id("\(it.p)|\(tr == nil ? "zh" : lang)")
                    .transition(.asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            } else {
                VStack(spacing: 16) {
                    ProgressView("正在载入动画…")
                    Button("关闭") { dismiss() }.buttonStyle(.glass).accessibilityIdentifier("player.close")
                }
            }
        }
        .task { await store.ensureAnims(book.id) }
        .task(id: "\(index)|\(lang)|\(store.anims[book.id] != nil)") {
            let key = trKey(index)
            if translated?.key != key { translated = nil }
            guard lang != "zh", let orig = store.scene(book.id, items[index]) else { busy = false; return }
            if translated?.key == key { busy = false; return }
            busy = true
            let r = await AnimTranslator.shared.translate(orig, to: AnimLang(rawValue: lang) ?? .en)
            // 翻译返回前用户可能已切回中文或换了段：过期的结果直接丢掉
            guard !Task.isCancelled, key == trKey(index) else { return }
            if let r { translated = (key, r) }
            busy = false
        }
        .onAppear { store.mark(book.id, it.p) }
        .onChange(of: index) { _, i in store.mark(book.id, items[i].p) }
        .statusBarHidden(immersive)
    }

    private func go(_ d: Int) {
        let n = index + d
        guard items.indices.contains(n) else { return }
        forward = d > 0
        withAnimation(.smooth(duration: 0.45)) { index = n }
    }
}

enum PlayerTab: String, CaseIterable, Identifiable {
    case text = "原文", math = "数学", symbols = "符号", notes = "评注", discuss = "讨论"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .text: "text.alignleft"
        case .math: "function"
        case .symbols: "character.book.closed"
        case .notes: "text.book.closed"
        case .discuss: "bubble.left.and.bubble.right"
        }
    }
}

struct PlayerPage: View {
    let book: Book
    let item: HallDoc.Item
    let scene: AnimScene
    let text: String
    let chapter: String
    let position: String
    @Binding var immersive: Bool
    let hasPrev: Bool
    let hasNext: Bool
    let go: (Int) -> Void
    let close: () -> Void
    var langBusy = false

    @State private var clock = PlaybackClock()
    @State private var runtime: SceneRuntime
    @State private var tab: PlayerTab = .text
    @State private var gloss = GlossEngine()
    @State private var translateReq: TranslateRequest?
    /// 原文下方的中文对照（和阅读器同一套：在线优先，失败退回 Apple 离线翻译，按书缓存）
    @State private var zh = Translator(target: "zh")
    @AppStorage("playerShowZh") private var showZh = true
    @State private var glossOn = false
    @State private var plainItem: PlainItem?
    @State private var plainLabel: String?
    /// 纯文字版：不放动画，把讲解、原文与译文、公式、分析、符号、评注排成一页文字
    @AppStorage("playerTextOnly") private var textOnly = false
    @State private var discussing: DiscussionTarget?
    private var discussTarget: DiscussionTarget {
        DiscussionTarget(textId: supremeBooks[book.id] ?? book.id, text: text, title: "\(book.title) · \(chapter)")
    }
    /// 《论语》样板章：沉浸按钮打开全屏沉浸模式
    @State private var lunyuFull = false
    private var lunyuImmersiveP: Int? { book.id == "lunyu" && lunyuImmersiveChapter(item.p) != nil ? item.p : nil }
    /// 《纯粹理性批判》样板段：沉浸按钮同样打开全屏沉浸模式
    @State private var kantFull = false
    private var kantImmersiveId: Int? { book.id == "kant-cpr" ? kantImmersiveSection(forPara: item.p)?.id : nil }
    @State private var notes: [(String, String)] = []
    @State private var notesInfo: [String: String] = [:]
    @Namespace private var ns

    init(book: Book, item: HallDoc.Item, scene: AnimScene, text: String, chapter: String, position: String,
         immersive: Binding<Bool>, hasPrev: Bool, hasNext: Bool, go: @escaping (Int) -> Void, close: @escaping () -> Void, langBusy: Bool = false) {
        self.book = book; self.item = item; self.scene = scene; self.text = text
        self.chapter = chapter; self.position = position; _immersive = immersive
        self.hasPrev = hasPrev; self.hasNext = hasNext; self.go = go; self.close = close; self.langBusy = langBusy
        _runtime = State(initialValue: SceneRuntime(scene))
    }

    private var durations: [Double] { runtime.durations }
    private var sceneKey: String { scene.title + "|" + (scene.beats.first?.headline ?? "") + "|" + (scene.caption ?? "") }
    private var docLang: String { supremeBooks[book.id].flatMap { $0.split(separator: "-").last.map(String.init) } ?? "en" }
    private var steps: [FormulaStep] { scene.steps ?? [] }

    private func beatIndex(_ t: Double) -> Int {
        let total = durations.reduce(0, +) + 2.5
        guard total > 0 else { return 0 }
        var u = fract(t / total) * total
        for (i, d) in durations.enumerated() { if u < d { return i }; u -= d }
        return max(0, durations.count - 1)
    }

    private func stepIndex(_ beat: Int) -> Int? {
        guard !steps.isEmpty else { return nil }
        if scene.beats.indices.contains(beat), let f = scene.beats[beat].f { return min(max(0, f), steps.count - 1) }
        return min(steps.count - 1, beat * steps.count / max(1, scene.beats.count))
    }

    /// 跳到第 i 拍的开头
    private func seek(_ i: Int) {
        let now = clock.time(Date().timeIntervalSinceReferenceDate)
        let total = durations.reduce(0, +) + 2.5
        let start = floor(now / total) * total + durations.prefix(i).reduce(0, +) + 0.05
        clock.jump(to: start)
    }

    var body: some View {
        Group {
            if textOnly { textPage.transition(.opacity) } else { animPage.transition(.opacity) }
        }
        .animation(.smooth(duration: 0.35), value: textOnly)
        .sheet(item: $translateReq) { r in TranslatePanel(req: r, engine: gloss) }
        .sheet(item: $discussing) { t in DiscussionView(target: t) }
        .translationTask(zh.config) { session in await zh.run(session) }
        .translationTask(gloss.config) { session in await gloss.run(session) }
        .translationTask(gloss.enConfig) { session in await gloss.runEn(session) }
        .onChange(of: gloss.detailRequest?.id) { _, _ in
            if let d = gloss.detailRequest { translateReq = d; gloss.detailRequest = nil }
        }
        // 换了语言（同一段）时，舞台按新文字重建
        .onChange(of: sceneKey) { _, _ in runtime = SceneRuntime(scene) }
        .task {
            if let tid = supremeBooks[book.id] {
                plainItem = await PlainStore.shared.item(tid, text: text)
                plainLabel = PlainStore.shared.label(tid)
            }
        }
        .task {
            if docLang != "zh", let tid = supremeBooks[book.id] {
                zh.setup(textId: tid, sourceLang: docLang)
                zh.request(item.p, text)
            }
        }
        .task {
            if let tid = supremeBooks[book.id], let c = await CommentStore.shared.load(tid) {
                notes = c.sources.compactMap { s in s.items[String(item.p)].map { (s.name, $0) } }
                notesInfo = Dictionary(c.sources.map { ($0.name, [$0.author, $0.note].compactMap { $0 }.joined(separator: "\n")) }) { a, _ in a }
            }
        }
    }

    // MARK: 动画版
    private var animPage: some View {
        GeometryReader { geo in
            VStack(spacing: 12) {
                header
                stage(height: immersive ? geo.size.height - 150 : min(380, geo.size.height * 0.40))
                TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
                    let b = beatIndex(clock.time(ctx.date.timeIntervalSinceReferenceDate))
                    VStack(spacing: 10) {
                        controlBar(beat: b)
                        if !immersive, let f = scene.formula { formulaStrip(f, step: stepIndex(b)) }
                    }
                    .sensoryFeedback(.selection, trigger: b)
                }
                if !immersive {
                    tabs
                    ScrollView {
                        tabContent
                            .padding(.horizontal, 18)
                            .padding(.bottom, 30)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(.top, 4)
        }
        .animation(.smooth(duration: 0.4), value: immersive)
    }

    // MARK: 纯文字版
    private var textPage: some View {
        VStack(spacing: 10) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // 1. 讲解：每一拍的说明按顺序排开
                    textSection("讲解", icon: "list.number") {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(scene.beats.enumerated()), id: \.offset) { i, b in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text("\(i + 1)").font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(Moon.gold)
                                    Text(b.headline).font(.system(size: 16, design: .serif)).foregroundStyle(Color.primary.opacity(0.88))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            if let c = scene.caption, !c.isEmpty {
                                Text(c).font(.system(size: 14, design: .serif)).italic().foregroundStyle(Moon.gold)
                            }
                        }
                    }
                    // 2. 原文与中文对照、逐字翻译
                    textSection("原文", icon: PlayerTab.text.icon) { content(for: .text) }
                    // 3. 公式与分步、数学分析
                    if scene.formula != nil || scene.analysis != nil {
                        textSection("数学", icon: PlayerTab.math.icon) { mathContent(live: false) }
                    }
                    // 4. 符号读法
                    if !symbolRows(for: scene).isEmpty {
                        textSection("符号", icon: PlayerTab.symbols.icon) { SymbolReadings(scene: scene) }
                    }
                    // 5. 评注
                    if !notes.isEmpty {
                        textSection("评注", icon: PlayerTab.notes.icon) { content(for: .notes) }
                    }
                    // 6. 全球讨论
                    textSection("讨论", icon: PlayerTab.discuss.icon) { content(for: .discuss) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 110)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height) * 2, abs(v.translation.width) > 80 else { return }
                go(v.translation.width < 0 ? 1 : -1)
            })
        }
        .padding(.top, 4)
        .overlay(alignment: .bottom) { textNav }
    }

    private func textSection<C: View>(_ title: String, icon: String, @ViewBuilder _ body: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Moon.gold)
            body()
        }
    }

    // 纯文字版底部：上一段 / 位置 / 下一段（浮动玻璃）
    private var textNav: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button { go(-1) } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 44, height: 40) }
                    .buttonStyle(.glass).disabled(!hasPrev)
                    .accessibilityIdentifier("player.text.prev")
                Text(position).font(.footnote.monospacedDigit().weight(.medium))
                    .padding(.horizontal, 16).frame(height: 40)
                    .glassEffect(.regular, in: .capsule)
                Button { go(1) } label: { Image(systemName: "chevron.right").font(.body.weight(.semibold)).frame(width: 44, height: 40) }
                    .buttonStyle(.glass).disabled(!hasNext)
                    .accessibilityIdentifier("player.text.next")
            }
        }
        .padding(.bottom, 14)
    }

    // 顶部：关闭、章节与位置、沉浸模式
    private var header: some View {
        HStack(spacing: 12) {
            Button(action: close) { Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 36, height: 36) }
                .buttonStyle(.glass)
                .accessibilityIdentifier("player.close")
            VStack(alignment: .leading, spacing: 1) {
                Text(scene.title).font(.system(size: 18, weight: .semibold, design: .serif)).lineLimit(1)
                Text("\(chapter) · 第 \(item.p + 1) 段 · \(position)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            AnimLangMenu(busy: langBusy)
            // 纯文字版 ↔ 动画版
            Button { textOnly.toggle(); if textOnly { immersive = false } } label: {
                Image(systemName: textOnly ? "play.rectangle" : "doc.plaintext")
                    .font(.body.weight(.semibold)).frame(width: 36, height: 36)
            }
            .buttonStyle(.glass)
            .accessibilityLabel(textOnly ? "动画版" : "纯文字版")
            .accessibilityIdentifier("player.textOnly")
            if !textOnly {
                Button {
                    if lunyuImmersiveP != nil { lunyuFull = true } else if kantImmersiveId != nil { kantFull = true } else { immersive.toggle() }
                } label: {
                    Image(systemName: immersive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.body.weight(.semibold)).frame(width: 36, height: 36)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("player.immersive")
                .fullScreenCover(isPresented: $lunyuFull) {
                    if let p = lunyuImmersiveP { LunyuImmersiveView(p: p) { lunyuFull = false } }
                }
                .fullScreenCover(isPresented: $kantFull) {
                    if let id = kantImmersiveId { KantImmersiveView(id: id) { kantFull = false } }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    // 舞台：左右滑动切段
    private func stage(height: CGFloat) -> some View {
        Stage(height: height) {
            LiveCanvas(clock: clock, surface: runtime, tier: .supreme) { ctx, size, t in
                runtime.draw(&ctx, size, t)
            }
        }
        .overlay(alignment: .topTrailing) { SupremeCrown().padding(10) }
        .padding(.horizontal, 14)
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            guard abs(v.translation.width) > abs(v.translation.height) * 1.5, abs(v.translation.width) > 60 else { return }
            go(v.translation.width < 0 ? 1 : -1)
        })
        .accessibilityIdentifier("player.stage")
    }

    // 玻璃控制条：上一段、播放、节拍点、下一段；上方是当前一拍的讲解
    private func controlBar(beat: Int) -> some View {
        VStack(spacing: 8) {
            Text(scene.beats.indices.contains(beat) ? scene.beats[beat].headline : "")
                .font(.system(size: 15, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.35), value: beat)
                .padding(.horizontal, 20)
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button { go(-1) } label: { Image(systemName: "chevron.left").frame(width: 34, height: 34) }
                        .buttonStyle(.glass).disabled(!hasPrev)
                        .accessibilityIdentifier("player.prev")
                    HStack(spacing: 6) {
                        Button { clock.toggle() } label: {
                            Image(systemName: clock.playing ? "pause.fill" : "play.fill").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("player.play")
                        ForEach(0..<scene.beats.count, id: \.self) { i in
                            Button { seek(i) } label: {
                                Capsule()
                                    .fill(i == beat ? Moon.gold : Color.primary.opacity(i < beat ? 0.45 : 0.18))
                                    .frame(width: i == beat ? 22 : 8, height: 8)
                                    .frame(height: 28)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("第 \(i + 1) 拍")
                        }
                    }
                    .animation(.smooth(duration: 0.35), value: beat)
                    .padding(.horizontal, 14).padding(.vertical, 4)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    Button { go(1) } label: { Image(systemName: "chevron.right").frame(width: 34, height: 34) }
                        .buttonStyle(.glass).disabled(!hasNext)
                        .accessibilityIdentifier("player.next")
                }
            }
        }
    }

    // 公式条：随节拍点亮，下方一行是这一步的说明
    private func formulaStrip(_ f: String, step: Int?) -> some View {
        let tokens = formulaTokens(f)
        let lit: Set<Int> = step.map { Set(stepTokenRanges(tokens, steps[$0].part)) } ?? []
        return VStack(spacing: 4) {
            FlowLayout(spacing: 3, lineSpacing: 6) {
                ForEach(Array(tokens.enumerated()), id: \.offset) { i, tok in
                    Text(tok)
                        .font(.system(size: 17, design: .serif))
                        .foregroundStyle(lit.isEmpty || lit.contains(i) ? Moon.gold : Color.primary.opacity(0.3))
                        .scaleEffect(lit.contains(i) ? 1.08 : 1)
                }
            }
            if let s = step {
                Text(steps[s].note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .contentTransition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.45), value: step)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .accessibilityIdentifier("player.formula")
    }

    // 分段标签：玻璃胶囊，选中项用金色玻璃，切换时形变
    private var tabs: some View {
        ScrollView(.horizontal) {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(PlayerTab.allCases) { t in
                    let on = t == tab
                    Button { withAnimation(.smooth(duration: 0.35)) { tab = t } } label: {
                        Label(t.rawValue, systemImage: t.icon)
                            .font(.footnote.weight(on ? .semibold : .regular))
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(on ? Moon.gold : Color.primary.opacity(0.75))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(on ? Glass.regular.tint(Moon.gold.opacity(0.22)).interactive() : Glass.regular.interactive(), in: .capsule)
                    .glassEffectID(t.rawValue, in: ns)
                    .accessibilityIdentifier("player.tab.\(t.rawValue)")
                }
            }
            .padding(.vertical, 2)
        }
        .padding(.horizontal, 14)
        }
        .scrollIndicators(.hidden)
    }

    private var tabContent: some View { content(for: tab) }

    @ViewBuilder
    private func content(for tab: PlayerTab) -> some View {
        switch tab {
        case .text:
            VStack(alignment: .leading, spacing: 12) {
                if glossOn {
                    GlossLanguageBar(engine: gloss) { withAnimation(.smooth) { glossOn = false; gloss.dismiss() } }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    // 逐字翻译：点任意词看释义，长按看详解
                    GlossParagraph(para: item.p, text: text, docLang: docLang, fontSize: 16, engine: gloss)
                } else {
                    SelectableText(text: text, size: 16, serif: docLang != "zh", opacity: 0.85, lineSpacing: 6,
                                   onTranslate: { sel in translateReq = TranslateRequest(text: sel, docLang: docLang, context: sel.count < 30 ? text : nil) },
                                   onEudic: { DictPiP.shared.show($0) })
                }
                // 白话版：给普通读者的现代汉语译文与一句话要点
                if let pl = plainItem { PlainBlock(item: pl, fontSize: 16, label: plainLabel) }
                // 中文对照：和阅读器一样直接排在原文下面
                if docLang != "zh" && showZh {
                    Group {
                        if let t = zh.text(for: item.p) {
                            SelectableText(text: t, size: 15, serif: false, opacity: 0.7, lineSpacing: 5,
                                           onTranslate: { sel in translateReq = TranslateRequest(text: sel, docLang: "zh") },
                                           onEudic: { DictPiP.shared.show($0) })
                        } else if let f = zh.failed {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(f).font(.caption).foregroundStyle(.secondary)
                                Button(zh.needsDownload ? "下载语言包" : "重试") { zh.retry(); zh.request(item.p, text) }
                                    .buttonStyle(.glass).font(.caption)
                            }
                        } else {
                            Text("译文加载中…").font(.system(size: 15)).foregroundStyle(Color.primary.opacity(0.35))
                        }
                    }
                    .padding(.top, 2)
                    .accessibilityIdentifier("player.zh")
                }
                HStack(spacing: 8) {
                    if docLang != "zh" {
                        Button { withAnimation(.smooth) { showZh.toggle() } } label: {
                            Label(showZh ? "隐藏译文" : "中文对照", systemImage: "text.below.photo")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.glass)
                        .accessibilityIdentifier("player.zhToggle")
                    }
                    Button { withAnimation(.smooth) { glossOn.toggle(); if !glossOn { gloss.dismiss() } } } label: {
                        Label("逐字翻译", systemImage: glossOn ? "character.bubble.fill" : "character.bubble")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .tint(glossOn ? Moon.gold : nil)
                    .accessibilityIdentifier("player.gloss")
                    Button { translateReq = TranslateRequest(text: text, docLang: docLang) } label: {
                        Label("整段", systemImage: "translate").font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                }
            }
        case .math:
            mathContent(live: true)
        case .symbols:
            SymbolReadings(scene: scene)
        case .discuss:
            DiscussPreview(target: discussTarget) { discussing = $0 }
        case .notes:
            if notes.isEmpty {
                Text("这一段暂无评注。").font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    // 评注也能逐字翻译：和原文共用同一个开关与释义语言
                    if glossOn && !textOnly {
                        GlossLanguageBar(engine: gloss) { withAnimation(.smooth) { glossOn = false; gloss.dismiss() } }
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Button { withAnimation(.smooth) { glossOn.toggle(); if !glossOn { gloss.dismiss() } } } label: {
                        Label("逐字翻译", systemImage: glossOn ? "character.bubble.fill" : "character.bubble")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .tint(glossOn ? Moon.gold : nil)
                    .accessibilityIdentifier("player.notes.gloss")
                    CommentaryBox(notes: notes, info: notesInfo, gloss: gloss, glossOn: glossOn, para: item.p,
                                  onTranslate: { translateReq = TranslateRequest(text: $0, docLang: docLang) },
                                  onEudic: { DictPiP.shared.show($0) }, startOpen: true)
                }
            }
        }
    }

    /// 数学：动画版随节拍点亮当前一步；纯文字版把公式与每一步静态列出
    @ViewBuilder
    private func mathContent(live: Bool) -> some View {
        if live {
            VStack(alignment: .leading, spacing: 16) {
                if let f = scene.formula {
                    TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                        let s = stepIndex(beatIndex(clock.time(ctx.date.timeIntervalSinceReferenceDate)))
                        VStack(alignment: .leading, spacing: 12) {
                            MathMotionStage(part: s.map { steps[$0].part } ?? f, stepID: s ?? -1)
                            ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text("\(i + 1)").font(.caption2.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(i == s ? Moon.gold : Color.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(st.part).font(.system(size: 15, design: .serif))
                                            .foregroundStyle(i == s ? Moon.gold : Color.primary.opacity(0.6))
                                        Text(st.note).font(.footnote).foregroundStyle(Color.primary.opacity(i == s ? 0.9 : 0.5))
                                    }
                                }
                                .onTapGesture { if let b = scene.beats.firstIndex(where: { $0.f == i }) { seek(b) } }
                            }
                        }
                        .animation(.smooth(duration: 0.4), value: s)
                    }
                }
                if let a = scene.analysis {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("数学分析", systemImage: "function").font(.caption.weight(.semibold)).foregroundStyle(Moon.gold)
                        SelectableText(text: a, size: 15, serif: false, opacity: 0.85, lineSpacing: 5,
                                       onTranslate: { translateReq = TranslateRequest(text: $0, docLang: "zh") },
                                       onEudic: { DictPiP.shared.show($0) })
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if let f = scene.formula {
                    Text(f).font(.system(size: 20, design: .serif)).foregroundStyle(Moon.gold)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1)").font(.caption2.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(st.part).font(.system(size: 15, design: .serif))
                                Text(st.note).font(.footnote).foregroundStyle(Color.primary.opacity(0.7))
                            }
                        }
                    }
                }
                if let a = scene.analysis {
                    SelectableText(text: a, size: 15, serif: false, opacity: 0.85, lineSpacing: 5,
                                   onTranslate: { translateReq = TranslateRequest(text: $0, docLang: "zh") },
                                   onEudic: { DictPiP.shared.show($0) })
                }
            }
        }
    }
}

/// 符号读法：符号、英式读法与音标（可朗读）、中文说明
struct SymbolReadings: View {
    let scene: AnimScene
    var body: some View {
        let rows = symbolRows(for: scene)
        VStack(alignment: .leading, spacing: 14) {
            if rows.isEmpty { Text("这一段没有特殊符号。").font(.callout).foregroundStyle(.secondary) }
            ForEach(rows, id: \.0) { row in
                let ph = phonetic(row.0)
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(row.0).font(.system(size: 24, design: .serif)).frame(minWidth: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        if let ph {
                            Button { SymbolVoice.shared.say(ph.0) } label: {
                                HStack(spacing: 6) {
                                    Text(ph.0).font(.system(size: 15, design: .serif)).italic()
                                    Text(ph.1).font(.system(size: 15)).foregroundStyle(Moon.gold)
                                    Image(systemName: "speaker.wave.2.fill").font(.caption).foregroundStyle(Moon.gold.opacity(0.8))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        if !row.1.isEmpty && row.1 != row.0 { Text(row.1).font(.caption).foregroundStyle(.secondary) }
                        Text(row.2).font(.system(size: 15))
                    }
                }
            }
        }
    }
}

/// 剧本自带的读法优先；再补上公式里出现的、全局词表认识的符号
func symbolRows(for scene: AnimScene) -> [(String, String, String)] {
    var out: [(String, String, String)] = []
    var seen = Set<String>()
    for (k, v) in (scene.symbols ?? [:]).sorted(by: { $0.key < $1.key }) {
        let parts = v.components(separatedBy: "｜")
        out.append((k, parts.count > 1 ? parts[0] : "", parts.last ?? v)); seen.insert(k)
    }
    if let f = scene.formula {
        for tok in formulaTokens(f) where !seen.contains(tok) {
            if let g = symbolGlossary.first(where: { $0.0 == tok }) { out.append(g); seen.insert(tok) }
        }
    }
    return out
}
