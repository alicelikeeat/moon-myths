import SwiftUI
import AVFoundation

// MARK: - 《论语》全屏沉浸模式
//
// 整屏是一幅会动的场景：人物说话、眨眼、呼吸，花瓣、灯火、星光、水光各自在动；手机一斜，远景和人物前后错开。
// 液态玻璃只用在字幕板、按钮、对话气泡和字卡上，场景本身不盖玻璃。
// 字幕板上每个字都能点：读音与破读、《说文》、本义、本章里的意思、朱注；点到的字，场景里对应的东西会亮起来。

private let lyGold = Color(red: 0.95, green: 0.80, blue: 0.48)
private let lyGoldInk = Color(red: 0.58, green: 0.39, blue: 0.10)

struct LunyuImmersiveView: View {
    let close: () -> Void

    @State private var chapter: LyChapter
    @State private var line: Int
    @State private var playing: Bool
    @State private var card: LyGloss?
    @State private var debate: Bool
    @State private var pinned: String?
    @State private var lineStart = Date()
    @State private var born = Date()
    @AppStorage("lyShowPlain") private var showPlain = true
    @AppStorage("lyShowPinyin") private var showPinyin = true
    @State private var light = TiltLight.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(p: Int, line: Int = 0, tap: String? = nil, debate: Bool = false, paused: Bool = false, close: @escaping () -> Void) {
        let ch = lunyuImmersiveChapter(p) ?? lunyuImmersiveChapters[0]
        self.close = close
        _chapter = State(initialValue: ch)
        _line = State(initialValue: min(max(0, line), ch.lines.count - 1))
        _playing = State(initialValue: !paused)
        _card = State(initialValue: tap.flatMap { w in ch.glosses.first { $0.word == w } })
        _debate = State(initialValue: debate && ch.debate != nil)
    }

    private var still: Bool { reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled }
    private var current: LyLine { chapter.lines[line] }
    private var focus: String? { card?.link ?? pinned ?? chapter.lineLinks[line] }
    private var gold: Color { chapter.dark ? lyGold : lyGoldInk }

    private func duration(_ l: LyLine) -> Double { max(4.2, Double(l.text.count) * 0.42 + 2.6) }
    private func talkTime(_ l: LyLine) -> Double { l.who == nil ? 0 : Double(l.text.count) * 0.3 + 0.8 }

    var body: some View {
        GeometryReader { geo in
            let fit = LyFit(geo.size)
            let inset = immersiveSafeInsets(geo)
            let tx = still ? 0 : CGFloat(light.x), ty = still ? 0 : CGFloat(light.y)
            ZStack {
                Color.black
                LyBackLayer(p: chapter.p)
                    .equatable()
                    .offset(x: -tx * 6, y: -ty * 4)
                LyMovingLayers(p: chapter.p, focus: focus, speaker: playing && card == nil ? current.who : nil,
                               talkUntil: lineStart.addingTimeInterval(talkTime(current)),
                               paused: still, born: born, tx: tx, ty: ty)
                    .allowsHitTesting(false)
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 24).onEnded { v in
                        if v.translation.width < -40 { step(1) } else if v.translation.width > 40 { step(-1) }
                    })
                    .onTapGesture { withAnimation(.smooth) { card = nil; debate = false } }
                featureOverlay(fit, geo.size)
                bubble(fit)
                VStack(spacing: 0) {
                    topBar
                    Text("卡通示意，不代表真实相貌")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                        .padding(.top, 4)
                    if case .cards(let cards) = chapter.feature { threeCards(cards).padding(.top, 10) }
                    Spacer(minLength: 0)
                    if debate, let d = chapter.debate {
                        debateCard(d).transition(.move(edge: .bottom).combined(with: .opacity))
                    } else if let g = card {
                        wordCard(g).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    captionPlate
                }
                .padding(.horizontal, 12)
                .padding(.top, inset.top + 4)
                .padding(.bottom, max(10, inset.bottom))
                .frame(maxWidth: 620)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .environment(\.colorScheme, chapter.dark ? .dark : .light)
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear { light.retain() }
        .onDisappear { light.release(); LyVoice.shared.stop() }
        .task(id: "\(chapter.p)|\(line)|\(playing)|\(card == nil)|\(debate)") {
            guard playing, card == nil, !debate else { return }
            try? await Task.sleep(for: .seconds(duration(current)))
            guard !Task.isCancelled else { return }
            if line + 1 < chapter.lines.count { go(line + 1) } else { playing = false }
        }
    }

    // MARK: 播放

    private func go(_ i: Int) {
        withAnimation(.smooth(duration: 0.45)) {
            line = min(max(0, i), chapter.lines.count - 1)
            pinned = nil
            card = nil
        }
        lineStart = Date()
    }

    private func step(_ d: Int) {
        let i = line + d
        guard i >= 0, i < chapter.lines.count else { return }
        go(i)
    }

    private func open(_ ch: LyChapter) {
        withAnimation(.smooth(duration: 0.5)) {
            chapter = ch; line = 0; card = nil; debate = false; pinned = nil; playing = true
        }
        lineStart = Date(); born = Date()
    }

    // MARK: 顶部

    private var topBar: some View {
        HStack(spacing: 10) {
            Button(action: close) { Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 40, height: 40) }
                .buttonStyle(.glass)
                .accessibilityLabel("关闭")
                .accessibilityIdentifier("ly.close")
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Text(chapter.title).font(.system(size: 15, weight: .semibold, design: .serif))
                Text("· 沉浸模式 · \(chapter.place)").font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 14).frame(height: 40)
            .glassEffect(.regular, in: .capsule)
            Spacer(minLength: 0)
            Menu {
                Toggle("白话", isOn: $showPlain)
                Toggle("注音（破读）", isOn: $showPinyin)
                if chapter.debate != nil {
                    Button { withAnimation(.smooth) { card = nil; debate = true } } label: { Label("两家说法", systemImage: "text.bubble") }
                }
                Section("样板章") {
                    ForEach(lunyuImmersiveChapters, id: \.p) { ch in
                        Button { open(ch) } label: {
                            if ch.p == chapter.p { Label("\(ch.title) · \(ch.place)", systemImage: "checkmark") } else { Text("\(ch.title) · \(ch.place)") }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("ly.menu")
        }
    }

    // MARK: 字幕板

    private var captionPlate: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(chapter.book) · \(chapter.no)").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 5) {
                    ForEach(chapter.lines.indices, id: \.self) { i in
                        Capsule().fill(i == line ? gold : Color.secondary.opacity(0.35))
                            .frame(width: i == line ? 14 : 5, height: 5)
                    }
                }
            }
            FlowLayout(spacing: 0, lineSpacing: 2) {
                ForEach(lyTokens(current.lead, chapter.glosses, offset: 0)) { tk in token(tk, lead: true) }
                if !current.lead.isEmpty { Text("：").font(.system(size: 20, design: .serif)).foregroundStyle(gold) }
                ForEach(lyTokens(current.text, chapter.glosses, offset: 1000)) { tk in token(tk, lead: false) }
            }
            .id("\(chapter.p)-\(line)")
            .transition(.opacity)
            if showPlain {
                Text(current.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 18) {
                Button { step(-1) } label: { Image(systemName: "backward.fill").frame(width: 44, height: 36) }
                    .disabled(line == 0)
                Button {
                    if !playing && line == chapter.lines.count - 1 { go(0) }
                    playing.toggle(); lineStart = Date()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.title3).frame(width: 54, height: 40)
                }
                .accessibilityIdentifier("ly.play")
                Button { step(1) } label: { Image(systemName: "forward.fill").frame(width: 44, height: 36) }
                    .disabled(line == chapter.lines.count - 1)
            }
            .buttonStyle(.glass)
            Text("点任意一个字，看读音、《说文》和注解").font(.system(size: 10)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12).padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    private func token(_ tk: LyToken, lead: Bool) -> some View {
        let chosen = card != nil && card?.word == tk.gloss?.word
        return Button {
            guard let g = tk.gloss else { return }
            withAnimation(.smooth(duration: 0.35)) { debate = false; card = chosen ? nil : g }
        } label: {
            HStack(spacing: 0) {
                ForEach(Array(tk.text.enumerated()), id: \.offset) { _, ch in
                    VStack(spacing: 0) {
                        Text(showPinyin ? (chapter.readings[ch] ?? " ") : " ")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(gold)
                        Text(String(ch))
                            .font(.system(size: lead ? 18 : 22, weight: lead ? .semibold : .regular, design: .serif))
                            .foregroundStyle(lead ? gold : .primary)
                    }
                }
            }
            .padding(.horizontal, 1).padding(.bottom, 3)
            .overlay(alignment: .bottom) {
                if tk.gloss != nil {
                    Capsule().fill(gold.opacity(chosen ? 0.9 : 0.35)).frame(height: chosen ? 2.5 : 1.2).padding(.horizontal, 2)
                }
            }
            .background {
                if chosen { RoundedRectangle(cornerRadius: 6).fill(gold.opacity(0.16)) }
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(tk.gloss != nil)
        .accessibilityLabel(tk.text)
    }

    // MARK: 字卡

    private func wordCard(_ g: LyGloss) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(g.word).font(.system(size: 44, weight: .medium, design: .serif))
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.pinyin).font(.system(size: 17, weight: .medium)).foregroundStyle(gold)
                    if let r = g.word.first.flatMap({ chapter.readings[$0] }), g.word.count == 1 {
                        Text("此处读 \(r)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { LyVoice.shared.say(g.word) } label: { Image(systemName: "speaker.wave.2.fill").font(.caption).frame(width: 28, height: 28) }
                    .buttonStyle(.glass)
                    .accessibilityLabel("听读音")
                Button { withAnimation(.smooth) { card = nil } } label: { Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 28, height: 28) }
                    .buttonStyle(.glass)
                    .accessibilityLabel("关闭字卡")
            }
            if let s = g.shuowen { row("说文", s, serif: true) }
            row("本义", g.meaning)
            row("本章", g.here)
            if let z = g.zhu { row("注", "\(z)（\(g.zhuSource)）", serif: true) }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.bottom, 10)
    }

    private func row(_ k: String, _ v: String, serif: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(k).font(.caption.weight(.semibold)).foregroundStyle(gold).frame(width: 30, alignment: .leading)
            Text(v).font(.system(size: 15, design: serif ? .serif : .default))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 两家说法

    private func debateCard(_ d: LyDebate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(d.question).font(.system(size: 17, weight: .semibold, design: .serif))
                Spacer()
                Button { withAnimation(.smooth) { debate = false } } label: { Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 28, height: 28) }
                    .buttonStyle(.glass)
            }
            ForEach(d.views.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.views[i].who).font(.caption.weight(.semibold)).foregroundStyle(gold)
                    Text(d.views[i].say).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.primary.opacity(0.06)))
            }
            Text("两种讲法都有道理，读的时候可以都想一想。").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.bottom, 10)
    }

    private func debateChip(_ d: LyDebate) -> some View {
        Button { withAnimation(.smooth) { card = nil; debate.toggle() } } label: {
            Label(d.question, systemImage: "text.bubble").font(.caption.weight(.medium)).lineLimit(1)
        }
        .buttonStyle(.glass)
        .accessibilityIdentifier("ly.debate")
    }

    // MARK: 吾日三省：三张卡

    private func threeCards(_ cards: [LyCard]) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(cards.indices, id: \.self) { i in
                    let c = cards[i]
                    let on = focus == c.link || focus == "cards"
                    Button { withAnimation(.smooth) { pinned = pinned == c.link ? nil : c.link } } label: {
                        VStack(spacing: 4) {
                            Text(c.key).font(.system(size: 30, weight: .semibold, design: .serif)).foregroundStyle(on ? gold : .primary)
                            Text(c.src).font(.system(size: 10, design: .serif)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                            Text(c.plain).font(.system(size: 10)).lineLimit(2).multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 10).padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(on ? .regular.tint(gold.opacity(0.28)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 18))
                    .scaleEffect(focus == c.link ? 1.04 : 1)
                }
            }
            if let d = chapter.debate { debateChip(d) }
        }
        .animation(.smooth, value: focus)
    }

    // MARK: 各章的互动层

    @ViewBuilder
    private func featureOverlay(_ fit: LyFit, _ size: CGSize) -> some View {
        switch chapter.feature {
        case .swallow:
            if focus == "swallow" {
                chip("習：數飛也 · 小鸟一次次练飞").position(fit.point(CGPoint(x: 150, y: 268)))
            } else if focus == "friends" {
                chip("朋：同门、志同道合").position(fit.point(CGPoint(x: 110, y: 470)))
            }
        case .rings(let labels):
            // 推己及人：三句话由内到外，对应场景里由近到远的三圈光
            if focus == "rings" || focus?.hasPrefix("ring") == true {
                VStack(spacing: 6) {
                    Spacer().frame(height: size.height * 0.15)
                    HStack(spacing: 6) {
                        ForEach(labels.indices, id: \.self) { i in
                            VStack(spacing: 1) {
                                Text(labels[i]).font(.system(size: 15, weight: .semibold, design: .serif))
                                Text(["内圈 · 老人", "中圈 · 朋友", "外圈 · 年轻人"][min(i, 2)]).font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .glassEffect(.regular.tint(gold.opacity(focus == "ring\(i)" || focus == "rings" ? 0.25 : 0)), in: .rect(cornerRadius: 14))
                        }
                    }
                    Text("推己及人：由近及远").font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        case .ripples:
            if focus == "ripples" || focus == "flow" {
                chip("逝：往也 · 一去不回").position(fit.point(CGPoint(x: 262, y: 540)))
            }
        case .contrast:
            VStack {
                Spacer().frame(height: size.height * 0.16)
                if focus == "contrast" {
                    LyContrast(gold: gold, paused: still).transition(.opacity.combined(with: .scale(scale: 0.95)))
                }
                if let d = chapter.debate { debateChip(d).padding(.top, 6) }
                Spacer()
            }
            .padding(.horizontal, 16)
            .animation(.smooth, value: focus)
        case .cards:
            EmptyView()
        }
    }

    private func chip(_ s: String, on: Bool = true) -> some View {
        Text(s).font(.system(size: 13, weight: .medium, design: .serif))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .glassEffect(on ? .regular.tint(gold.opacity(0.25)) : .regular, in: .capsule)
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    // 说话的人头上的气泡：只放引语，原文在字幕板上
    @ViewBuilder
    private func bubble(_ fit: LyFit) -> some View {
        if playing, card == nil, !debate, let who = current.who, let f = chapter.figures.first(where: { $0.name == who }) {
            let head = CGPoint(x: f.x, y: f.foot + (f.sit ? -0.64 : -0.76) * f.h - 0.125 * f.h - 26)
            Text(current.lead.isEmpty ? "…" : current.lead)
                .font(.system(size: 14, weight: .semibold, design: .serif))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .glassEffect(.regular, in: .capsule)
                .position(fit.point(head))
                .allowsHitTesting(false)
                .id("bubble-\(chapter.p)-\(line)")
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
        }
    }
}

// MARK: - 图层

/// 后景只画一次：手机倾斜时整层平移，不重画
private struct LyBackLayer: View, Equatable {
    let p: Int
    var body: some View {
        Canvas { c, size in
            guard let ch = lunyuImmersiveChapter(p) else { return }
            var g = c
            LyFit(size).apply(&g)
            LyScenePainter(chapter: ch).back(&g)
        }
    }
}

/// 动态层与人物：每秒最多 30 帧；减弱动态效果或低电量时停在一帧
private struct LyMovingLayers: View {
    let p: Int
    let focus: String?
    let speaker: String?
    let talkUntil: Date
    let paused: Bool
    let born: Date
    let tx: CGFloat
    let ty: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { tl in
            let t = paused ? 3.0 : tl.date.timeIntervalSince(born)
            let talking = tl.date < talkUntil ? speaker : nil
            ZStack {
                Canvas { c, size in
                    guard let ch = lunyuImmersiveChapter(p) else { return }
                    var g = c
                    LyFit(size).apply(&g)
                    LyScenePainter(chapter: ch).live(&g, t: t, focus: focus)
                }
                .offset(x: -tx * 3, y: -ty * 2)
                Canvas { c, size in
                    guard let ch = lunyuImmersiveChapter(p) else { return }
                    var g = c
                    LyFit(size).apply(&g)
                    LyScenePainter(chapter: ch).front(&g, t: t, talking: talking, focus: focus)
                }
                .offset(x: tx * 8, y: ty * 5)
            }
        }
    }
}

/// 在陈绝粮：君子「固」像一碗静水，小人「濫」像水漫出来
private struct LyContrast: View {
    let gold: Color
    let paused: Bool

    var body: some View {
        HStack(spacing: 10) {
            panel("君子", "固", "穷，也守得住", overflow: false)
            panel("小人", "濫", "一穷，就漫出来", overflow: true)
        }
    }

    private func panel(_ who: String, _ key: String, _ note: String, overflow: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(who).font(.caption).foregroundStyle(.secondary)
                Text(key).font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(gold)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { tl in
                let t = paused ? 1.0 : tl.date.timeIntervalSinceReferenceDate
                Canvas { c, size in vessel(&c, size, t, overflow) }
            }
            .frame(height: 70)
            Text(note).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private func vessel(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double, _ overflow: Bool) {
        let w = min(size.width * 0.7, 120), cx = size.width / 2, top = size.height * 0.3, bot = size.height * 0.92
        var bowl = Path()
        bowl.move(to: CGPoint(x: cx - w / 2, y: top))
        bowl.addQuadCurve(to: CGPoint(x: cx + w / 2, y: top), control: CGPoint(x: cx, y: bot + (bot - top) * 0.7))
        let water = Color(red: 0.55, green: 0.74, blue: 0.92)
        if overflow {
            var surf = Path()
            surf.move(to: CGPoint(x: cx - w / 2 - 2, y: top))
            var x = cx - w / 2 - 2
            while x <= cx + w / 2 + 2 {
                surf.addLine(to: CGPoint(x: x, y: top - 4 + 3 * sin(x / 6 + t * 5))); x += 2
            }
            surf.addQuadCurve(to: CGPoint(x: cx - w / 2 - 2, y: top), control: CGPoint(x: cx, y: bot + (bot - top) * 0.7))
            c.fill(surf, with: .color(water.opacity(0.8)))
            for k in 0..<6 {
                let side: CGFloat = k % 2 == 0 ? -1 : 1
                let ph = (t * 0.9 + Double(k) * 0.37).truncatingRemainder(dividingBy: 1)
                let x0 = cx + side * (w / 2 + 2)
                let px = x0 + side * CGFloat(ph) * 12, py = top + CGFloat(ph * ph) * (size.height - top)
                c.fill(Path(ellipseIn: CGRect(x: px - 2, y: py - 3, width: 4, height: 6)), with: .color(water.opacity(1 - ph * 0.6)))
            }
        } else {
            var surf = Path()
            let lvl = top + (bot - top) * 0.28
            let half = w / 2 * 0.86
            surf.move(to: CGPoint(x: cx - half, y: lvl))
            surf.addLine(to: CGPoint(x: cx + half, y: lvl))
            surf.addQuadCurve(to: CGPoint(x: cx - half, y: lvl), control: CGPoint(x: cx, y: bot + (bot - top) * 0.5))
            c.fill(surf, with: .color(water.opacity(0.75)))
            let shine = 0.35 + 0.15 * sin(t * 0.8)
            c.fill(Path(CGRect(x: cx - half * 0.6, y: lvl + 1, width: half * 0.5, height: 1.2)), with: .color(.white.opacity(shine)))
        }
        c.stroke(bowl, with: .color(.primary.opacity(0.75)), lineWidth: 2)
        c.fill(Path(CGRect(x: cx - 10, y: bot - 1, width: 20, height: 3)), with: .color(.primary.opacity(0.6)))
    }
}

// MARK: - 分词：按字卡里最长的词切开

struct LyToken: Identifiable {
    let id: Int
    let text: String
    let gloss: LyGloss?
}

func lyTokens(_ s: String, _ glosses: [LyGloss], offset: Int) -> [LyToken] {
    let chars = Array(s)
    var out: [LyToken] = []
    var i = 0
    while i < chars.count {
        var best: LyGloss?
        for g in glosses {
            let w = Array(g.word)
            guard w.count > (best.map { $0.word.count } ?? 0), i + w.count <= chars.count else { continue }
            if Array(chars[i..<(i + w.count)]) == w { best = g }
        }
        let n = best?.word.count ?? 1
        out.append(LyToken(id: offset + i, text: String(chars[i..<(i + n)]), gloss: best))
        i += n
    }
    return out
}

@MainActor
final class LyVoice {
    static let shared = LyVoice()
    private let synth = AVSpeechSynthesizer()
    func say(_ s: String) {
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: s)
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = 0.38
        synth.speak(u)
    }
    func stop() { synth.stopSpeaking(at: .immediate) }
}

/// 截图与外部入口：`-lunyuImmersive <段号>`，可加 `-lyLine n`、`-lyTap 字`、`-lyDebate`、`-pausePlayback`
struct LunyuImmersiveLaunchView: View {
    let p: Int
    var body: some View {
        let args = ProcessInfo.processInfo.arguments
        func value(_ k: String) -> String? {
            guard let i = args.firstIndex(of: k), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        return LunyuImmersiveView(p: p, line: Int(value("-lyLine") ?? "0") ?? 0, tap: value("-lyTap"),
                                  debate: args.contains("-lyDebate"), paused: args.contains("-pausePlayback"), close: {})
    }
}
