import SwiftUI
import UIKit

// MARK: - 《纯粹理性批判》全屏沉浸模式
//
// 和《论语》的做法一样：整屏是一幅会动的场景，液态玻璃只用在字幕板、按钮、术语卡和互动卡片上。
// 字幕板上是原文（英译或德文第二版），带下划线的术语能点开：德文、拉丁词源、康德原话与页码、白话、常见译名。
// 每一段有自己的互动层：哥白尼式的对调、判断四格表、时空镜片、十二盏范畴灯、正题与反题。

private let kiGold = Color(red: 0.95, green: 0.80, blue: 0.48)
/// 亮底（林荫道的黄昏天空）上也看得清的金色
private let kiGoldDeep = Color(red: 0.86, green: 0.58, blue: 0.16)

struct KantImmersiveView: View {
    let close: () -> Void

    @State private var section: KiSection
    @State private var line: Int
    @State private var playing: Bool
    @State private var card: KiTerm?
    @State private var pinned: String?
    @State private var lamp = (g: 2, k: 1)
    @State private var lineStart = Date()
    @State private var born = Date()
    @AppStorage("kiLang") private var lang = "en"
    @AppStorage("kiShowPlain") private var showPlain = true
    @State private var light = TiltLight.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(id: Int, line: Int = 0, tap: String? = nil, lang: String? = nil, paused: Bool = false, close: @escaping () -> Void) {
        let s = kantImmersiveSection(id) ?? kantImmersiveSections[0]
        self.close = close
        _section = State(initialValue: s)
        _line = State(initialValue: min(max(0, line), s.lines.count - 1))
        _playing = State(initialValue: !paused)
        _card = State(initialValue: tap.flatMap { t in s.terms.first { $0.id == t } })
        startLang = lang
    }

    private let startLang: String?

    private var still: Bool { reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled }
    private var current: KiLine { section.lines[line] }
    private var focus: String? { card?.link ?? pinned ?? current.link }
    private var runs: [KiRun] { lang == "de" ? current.de : current.en }

    private func duration(_ l: KiLine) -> Double {
        let words = (lang == "de" ? l.de : l.en).reduce(0) { $0 + $1.s.split(separator: " ").count }
        return max(5, Double(words) * 0.42 + 3)
    }
    private func talkTime(_ l: KiLine) -> Double { l.who == nil ? 0 : min(duration(l) - 1.5, 6) }

    var body: some View {
        GeometryReader { geo in
            let fit = KiFit(geo.size)
            let tx = still ? 0 : CGFloat(light.x), ty = still ? 0 : CGFloat(light.y)
            let inset = immersiveSafeInsets(geo)
            let top = inset.top + 4 + 40 + 22
            ZStack {
                Color.black
                KiBackLayer(id: section.id)
                    .equatable()
                    .offset(x: -tx * 6, y: -ty * 4)
                KiMovingLayers(id: section.id, focus: focus, speaker: playing && card == nil ? current.who : nil,
                               talkUntil: lineStart.addingTimeInterval(talkTime(current)),
                               paused: still, born: born, tx: tx, ty: ty)
                    .allowsHitTesting(false)
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 24).onEnded { v in
                        if v.translation.width < -40 { step(1) } else if v.translation.width > 40 { step(-1) }
                    })
                    .onTapGesture { withAnimation(.smooth) { card = nil; pinned = nil } }
                if section.feature == .lamps {
                    KiLamps(top: top, width: geo.size.width, focus: focus, lamp: $lamp, paused: still, born: born, dim: card != nil)
                }
                if section.feature == .lens { lensChips(fit) }
                VStack(spacing: 0) {
                    topBar
                    HStack {
                        Spacer()
                        Text("卡通示意，不代表真实相貌").font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    .padding(.top, 4).padding(.trailing, 6)
                    Group {
                        if let t = card {
                            termCard(t).transition(.move(edge: .top).combined(with: .opacity))
                        } else {
                            topFeature.transition(.opacity)
                        }
                    }
                    .padding(.top, 6)
                    Spacer(minLength: 0)
                    captionPlate
                }
                .padding(.horizontal, 12)
                .padding(.top, inset.top + 4)
                .padding(.bottom, max(10, inset.bottom))
                .frame(maxWidth: 620)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .environment(\.colorScheme, .dark)
        }
        .ignoresSafeArea()
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            light.retain()
            if let startLang, startLang != lang { lang = startLang }
        }
        .onDisappear { light.release() }
        .task(id: "\(section.id)|\(line)|\(playing)|\(card == nil)|\(lang)") {
            guard playing, card == nil else { return }
            try? await Task.sleep(for: .seconds(duration(current)))
            guard !Task.isCancelled else { return }
            if line + 1 < section.lines.count { go(line + 1) } else { playing = false }
        }
    }

    // MARK: 播放

    private func go(_ i: Int) {
        withAnimation(.smooth(duration: 0.45)) {
            line = min(max(0, i), section.lines.count - 1)
            pinned = nil
            card = nil
        }
        lineStart = Date()
    }

    private func step(_ d: Int) {
        let i = line + d
        guard i >= 0, i < section.lines.count else { return }
        go(i)
    }

    private func open(_ s: KiSection) {
        withAnimation(.smooth(duration: 0.5)) {
            section = s; line = 0; card = nil; pinned = nil; playing = true
        }
        lineStart = Date(); born = Date()
    }

    // MARK: 顶部

    private var topBar: some View {
        HStack(spacing: 10) {
            Button(action: close) { Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 40, height: 40) }
                .buttonStyle(.glass)
                .accessibilityLabel("关闭")
                .accessibilityIdentifier("ki.close")
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text(section.title).font(.system(size: 15, weight: .semibold, design: .serif))
                Text("沉浸模式 · \(section.place)").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .padding(.horizontal, 16).frame(height: 40)
            .glassEffect(.regular, in: .capsule)
            Spacer(minLength: 0)
            Menu {
                Picker("原文", selection: $lang) {
                    Text("English（Meiklejohn 译）").tag("en")
                    Text("Deutsch（1787 年第二版）").tag("de")
                }
                Toggle("中文白话", isOn: $showPlain)
                Section("样板段") {
                    ForEach(kantImmersiveSections, id: \.id) { s in
                        Button { open(s) } label: {
                            if s.id == section.id { Label("\(s.title) · \(s.part)", systemImage: "checkmark") } else { Text("\(s.title) · \(s.part)") }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("ki.menu")
        }
    }

    // MARK: 字幕板

    private var captionPlate: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(section.part) · \(current.ref)").font(.caption2.weight(.semibold)).foregroundStyle(kiGold)
                Spacer()
                if let who = current.who { Text(who).font(.caption2).foregroundStyle(.secondary) }
                HStack(spacing: 5) {
                    ForEach(section.lines.indices, id: \.self) { i in
                        Capsule().fill(i == line ? kiGold : Color.secondary.opacity(0.35))
                            .frame(width: i == line ? 14 : 5, height: 5)
                    }
                }
            }
            FlowLayout(spacing: 4.5, lineSpacing: 3) {
                ForEach(kiWords(runs)) { w in word(w) }
            }
            .id("\(section.id)-\(line)-\(lang)")
            .transition(.opacity)
            if showPlain {
                Text(current.zh)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 18) {
                Button { step(-1) } label: { Image(systemName: "backward.fill").frame(width: 44, height: 36) }
                    .disabled(line == 0)
                Button {
                    if !playing && line == section.lines.count - 1 { go(0) }
                    playing.toggle(); lineStart = Date()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").font(.title3).frame(width: 54, height: 40)
                }
                .accessibilityIdentifier("ki.play")
                Button { step(1) } label: { Image(systemName: "forward.fill").frame(width: 44, height: 36) }
                    .disabled(line == section.lines.count - 1)
            }
            .buttonStyle(.glass)
            HStack(spacing: 4) {
                langButton("English", "en")
                Text("·").foregroundStyle(.tertiary)
                langButton("Deutsch", "de")
                Text("·").foregroundStyle(.tertiary)
                Button { withAnimation(.smooth) { showPlain.toggle() } } label: {
                    Text("中文").foregroundStyle(showPlain ? kiGold : .secondary)
                }
                .buttonStyle(.plain)
                Text("点带下划线的术语看德文、定义和译名").foregroundStyle(.tertiary).padding(.leading, 6)
            }
            .font(.system(size: 10, weight: .medium))
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    private func langButton(_ title: String, _ tag: String) -> some View {
        Button { withAnimation(.smooth) { lang = tag } } label: {
            Text(title).foregroundStyle(lang == tag ? kiGold : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ki.lang.\(tag)")
    }

    private func word(_ w: KiWord) -> some View {
        let term = w.term.flatMap { id in section.terms.first { $0.id == id } }
        let chosen = term != nil && card?.id == term?.id
        let lit = term != nil && term?.link == focus && !chosen
        let font = Font.system(size: 17, design: .serif)
        return Button {
            guard let term else { return }
            withAnimation(.smooth(duration: 0.35)) { card = chosen ? nil : term }
        } label: {
            HStack(spacing: 0) {
                if !w.pre.isEmpty { Text(w.pre).font(font) }
                Text(w.core)
                    .font(font)
                    .foregroundStyle(term == nil ? Color.primary : kiGold)
                    .overlay(alignment: .bottom) {
                        if term != nil {
                            Capsule().fill(kiGold.opacity(chosen ? 0.95 : (lit ? 0.7 : 0.45))).frame(height: chosen ? 2.2 : 1.1)
                                .offset(y: 2)
                        }
                    }
                    .background {
                        if chosen { RoundedRectangle(cornerRadius: 5).fill(kiGold.opacity(0.18)).padding(-2) }
                    }
                if !w.post.isEmpty { Text(w.post).font(font) }
            }
            .padding(.bottom, 2)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(term != nil)
    }

    // MARK: 术语卡

    private func termCard(_ t: KiTerm) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(t.en).font(.system(size: 26, weight: .semibold, design: .serif))
                Text(t.de).font(.system(size: 16, design: .serif).italic()).foregroundStyle(kiGold)
                Spacer()
                Button { withAnimation(.smooth) { card = nil } } label: { Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 28, height: 28) }
                    .buttonStyle(.glass)
                    .accessibilityLabel("关闭术语卡")
            }
            if let l = t.latin { row("拉丁", l) }
            row("康德", "\(t.kant)  \(t.ref)", serif: true)
            row("白话", t.plain)
            row("译名", t.names)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func row(_ k: String, _ v: String, serif: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(k).font(.caption.weight(.semibold)).foregroundStyle(kiGold).frame(width: 30, alignment: .leading)
            Text(v).font(.system(size: 14, design: serif ? .serif : .default))
                .italic(serif)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 各段的互动层

    @ViewBuilder
    private var topFeature: some View {
        switch section.feature {
        case .shift: shiftCard
        case .judgments: judgmentGrid
        case .antinomy: antinomyCards
        case .lens, .lamps: EmptyView()
        }
    }

    /// 哥白尼式革命：把「认识 → 对象」对调过来
    private var shiftCard: some View {
        let before = focus == "before"
        let after = focus == "after" || focus == "orbit"
        return VStack(spacing: 10) {
            shiftRow("以前", "认识", "对象", note: "走不通", on: before, struck: !before)
            shiftRow("现在", "对象", "认识", note: focus == "orbit" ? "像哥白尼：让观者转动" : "试一试", on: after, struck: false)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .animation(.smooth, value: focus)
        .onTapGesture { withAnimation(.smooth) { pinned = pinned == "after" ? "before" : "after" } }
    }

    private func shiftRow(_ label: String, _ a: String, _ b: String, note: String, on: Bool, struck: Bool) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(on ? kiGold : .secondary).frame(width: 30, alignment: .leading)
            Text(a).font(.system(size: on ? 20 : 16, weight: .semibold, design: .serif))
            Text("→ 要符合 →").font(.caption).foregroundStyle(.secondary)
            Text(b).font(.system(size: on ? 20 : 16, weight: .semibold, design: .serif))
            Spacer(minLength: 4)
            Text(note).font(.system(size: 11)).foregroundStyle(on ? kiGold : .secondary).multilineTextAlignment(.trailing)
        }
        .strikethrough(struck && !on, color: .secondary)
        .opacity(on ? 1 : 0.6)
    }

    /// 分析与综合 × 先天与后天的四格表
    private var judgmentGrid: some View {
        let cells: [(String, String, String?)] = [
            ("物体都有广延", "不出概念 · 只解释", "grid"), ("7 + 5 = 12", "先天综合判断", "synthetic"),
            ("—", "分析的都是先天的", nil), ("这块石头很重", "靠经验 · 增加知识", nil)
        ]
        return VStack(spacing: 8) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 34, height: 1)
                    Text("分析").font(.caption.weight(.semibold)).frame(maxWidth: .infinity)
                    Text("综合").font(.caption.weight(.semibold)).frame(maxWidth: .infinity)
                }
                ForEach(0..<2, id: \.self) { r in
                    HStack(spacing: 6) {
                        Text(r == 0 ? "先天" : "后天").font(.caption.weight(.semibold)).frame(width: 34)
                        ForEach(0..<2, id: \.self) { col in
                            let c = cells[r * 2 + col]
                            let on = c.2 != nil && (focus == c.2 || (c.2 == "synthetic" && focus == "sum"))
                            VStack(spacing: 2) {
                                Text(c.0).font(.system(size: 14, weight: on ? .semibold : .regular, design: .serif))
                                    .foregroundStyle(on ? kiGold : .primary)
                                Text(c.1).font(.system(size: 9.5)).foregroundStyle(on ? kiGold.opacity(0.9) : .secondary)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(on ? 0.1 : 0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(kiGold.opacity(on ? 0.8 : 0), lineWidth: 1.2))
                        }
                    }
                }
            }
            .padding(12)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            HStack(spacing: 8) {
                chip("休谟", "只是观念的关系？", on: focus == "sum")
                chip("康德", "「12」不在 7、5 里", on: focus == "synthetic")
            }
        }
        .animation(.smooth, value: focus)
    }

    /// 第三个二律背反：两边都能证明
    private var antinomyCards: some View {
        let both = focus == "both"
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                antinomyCard("正题", "Thesis", "自由", "除了自然因果，\n还有自由的因果", on: focus == "thesis" || both)
                antinomyCard("反题", "Antithesis", "必然", "没有自由，一切\n只按自然法则发生", on: focus == "antithesis" || both)
            }
            chip(nil, both ? "在同一个行动里并存，毫不矛盾" : "两边都能证明，也都驳不倒", on: both)
        }
        .animation(.smooth, value: focus)
    }

    private func antinomyCard(_ k: String, _ en: String, _ big: String, _ note: String, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(k).font(.caption.weight(.semibold)).foregroundStyle(kiGold)
                Text(en).font(.system(size: 10, design: .serif).italic()).foregroundStyle(.secondary)
            }
            Text(big).font(.system(size: 30, weight: .semibold, design: .serif))
            Text(note).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(on ? .regular.tint(kiGold.opacity(0.22)) : .regular, in: .rect(cornerRadius: 22))
        .opacity(on ? 1 : 0.72)
        .scaleEffect(on ? 1 : 0.97)
    }

    /// 时空镜片两侧的说明
    private func lensChips(_ fit: KiFit) -> some View {
        ZStack {
            chip("时间", "内感官的形式", on: focus == "time" || focus == "lens")
                .position(fit.point(CGPoint(x: 112, y: 300)))
            chip("空间", "外感官的形式", on: focus == "space" || focus == "lens")
                .position(fit.point(CGPoint(x: 296, y: 452)))
        }
        .opacity(card == nil ? 1 : 0.4)
        .animation(.smooth, value: focus)
    }

    private func chip(_ who: String?, _ s: String, on: Bool) -> some View {
        HStack(spacing: 6) {
            if let who { Text(who).font(.system(size: 12, weight: .bold)).foregroundStyle(kiGoldDeep) }
            Text(s).font(.system(size: 12.5, weight: .medium, design: .serif))
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glassEffect(on ? .regular.tint(kiGold.opacity(0.25)) : .regular, in: .capsule)
        .allowsHitTesting(false)
    }
}

// MARK: - 十二盏范畴灯：「我思」在中间，光线流向每一盏灯

private struct KiLamps: View {
    let top: CGFloat
    let width: CGFloat
    let focus: String?
    @Binding var lamp: (g: Int, k: Int)
    let paused: Bool
    let born: Date
    let dim: Bool

    private let ch: CGFloat = 84
    private var cw: CGFloat { (min(width, 560) - 24 - 12) / 2 }
    private var x0: CGFloat { (width - (cw * 2 + 12)) / 2 }
    private var orb: CGPoint { CGPoint(x: width / 2, y: top + ch + 72) }
    private var row2: CGFloat { orb.y + 72 }

    private func cardRect(_ g: Int) -> CGRect {
        CGRect(x: x0 + CGFloat(g % 2) * (cw + 12), y: g < 2 ? top : row2, width: cw, height: ch)
    }
    private func lampPoint(_ g: Int, _ k: Int) -> CGPoint {
        let r = cardRect(g)
        return CGPoint(x: r.minX + r.width * (0.2 + 0.3 * CGFloat(k)), y: r.minY + 44)
    }

    var body: some View {
        let strong = focus == "orb"
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { tl in
                let t = paused ? 2.0 : tl.date.timeIntervalSince(born)
                Canvas { c, _ in
                    for g in 0..<4 {
                        for k in 0..<3 {
                            let p = lampPoint(g, k)
                            let sel = lamp.g == g && lamp.k == k
                            var path = Path(); path.move(to: orb); path.addLine(to: p)
                            c.stroke(path, with: .color(kiGold.opacity(strong || sel ? 0.7 : 0.32)), lineWidth: sel ? 1.8 : 1.1)
                            c.stroke(path, with: .color(.white.opacity(strong || sel ? 0.9 : 0.45)),
                                     style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [3, 14], dashPhase: CGFloat(-t * 22)))
                        }
                    }
                    let pulse = 0.5 + 0.5 * sin(t * 1.6)
                    let g = Gradient(stops: [.init(color: kiGold.opacity(strong ? 0.7 : 0.5), location: 0), .init(color: kiGold.opacity(0), location: 1)])
                    let r = 76 + 6 * pulse
                    c.fill(Path(ellipseIn: CGRect(x: orb.x - r, y: orb.y - r, width: r * 2, height: r * 2)),
                           with: .radialGradient(g, center: orb, startRadius: 0, endRadius: r))
                    c.fill(Path(ellipseIn: CGRect(x: orb.x - 30, y: orb.y - 30, width: 60, height: 60)), with: .color(Color(red: 1, green: 0.96, blue: 0.86)))
                    c.draw(Text("我思").font(.system(size: 15, weight: .bold)).foregroundColor(Color(red: 0.35, green: 0.24, blue: 0.12)), at: CGPoint(x: orb.x, y: orb.y - 6))
                    c.draw(Text("Ich denke").font(.system(size: 10.5, design: .serif).italic()).foregroundColor(Color(red: 0.47, green: 0.33, blue: 0.16)), at: CGPoint(x: orb.x, y: orb.y + 12))
                }
            }
            .allowsHitTesting(false)
            ForEach(0..<4, id: \.self) { g in groupCard(g) }
            let sel = kiCategoryGroups[lamp.g].items[lamp.k]
            HStack(spacing: 6) {
                Text("点亮").font(.system(size: 12, weight: .semibold)).foregroundStyle(kiGold)
                Text("\(sel.zh) · \(sel.de)").font(.system(size: 12.5, weight: .medium, design: .serif))
                Text("← \(sel.form)").font(.system(size: 10.5)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .glassEffect(.regular, in: .capsule)
            .position(x: width / 2, y: orb.y + 46)
            .allowsHitTesting(false)
        }
        .opacity(dim ? 0.35 : 1)
        .animation(.smooth, value: dim)
    }

    private func groupCard(_ g: Int) -> some View {
        let grp = kiCategoryGroups[g]
        let r = cardRect(g)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20).fill(.clear)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
            HStack(spacing: 4) {
                Text(grp.zh).font(.system(size: 12, weight: .semibold)).foregroundStyle(kiGold)
                Text(grp.de).font(.system(size: 10, design: .serif).italic()).foregroundStyle(.secondary)
            }
            .padding(.leading, 12).padding(.top, 9)
            ForEach(0..<3, id: \.self) { k in
                let p = lampPoint(g, k)
                let on = lamp.g == g && lamp.k == k
                Button { withAnimation(.smooth) { lamp = (g, k) } } label: {
                    VStack(spacing: 5) {
                        Circle()
                            .fill(Color(red: 1, green: 0.85, blue: 0.55).opacity(on ? 1 : 0.75))
                            .frame(width: on ? 16 : 12, height: on ? 16 : 12)
                            .shadow(color: kiGold.opacity(on ? 1 : 0.6), radius: on ? 10 : 5)
                            .overlay(Circle().stroke(.white.opacity(on ? 0.9 : 0), lineWidth: 2).padding(-4))
                        Text(grp.items[k].zh).font(.system(size: 11, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? kiGold : .primary)
                    }
                    .frame(width: 48, height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .position(x: p.x - r.minX, y: p.y - r.minY + 9)
                .accessibilityLabel("\(grp.items[k].zh) \(grp.items[k].de)")
            }
        }
        .frame(width: r.width, height: r.height)
        .position(x: r.midX, y: r.midY)
    }
}

// MARK: - 图层

private struct KiBackLayer: View, Equatable {
    let id: Int
    var body: some View {
        Canvas { c, size in
            guard let s = kantImmersiveSection(id) else { return }
            var g = c
            KiFit(size).apply(&g)
            KiPainter(section: s).back(&g)
        }
    }
}

private struct KiMovingLayers: View {
    let id: Int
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
                    guard let s = kantImmersiveSection(id) else { return }
                    var g = c
                    KiFit(size).apply(&g)
                    KiPainter(section: s).live(&g, t: t, focus: focus)
                }
                .offset(x: -tx * 3, y: -ty * 2)
                Canvas { c, size in
                    guard let s = kantImmersiveSection(id) else { return }
                    var g = c
                    KiFit(size).apply(&g)
                    KiPainter(section: s).front(&g, t: t, talking: talking, focus: focus)
                }
                .offset(x: tx * 8, y: ty * 5)
            }
        }
    }
}

// MARK: - 分词：按空格切开，每个词记住它属于哪个术语

struct KiWord: Identifiable {
    let id: Int
    var pre = ""
    var core: String
    var post = ""
    var term: String?
}

/// 标点和引号贴在术语两边时不画下划线，也不和术语之间空一格
func kiWords(_ runs: [KiRun]) -> [KiWord] {
    var out: [KiWord] = []
    var started = false
    var spaceBefore = false
    for r in runs {
        defer { if !r.s.isEmpty { spaceBefore = r.s.hasSuffix(" ") } }
        for (i, c) in r.s.components(separatedBy: " ").enumerated() {
            guard !c.isEmpty else { continue }
            let glued = i == 0 && started && !spaceBefore
            started = true
            if glued, let last = out.last {
                if r.term == nil {
                    if last.term != nil { out[out.count - 1].post += c } else { out[out.count - 1].core += c }
                    continue
                }
                if last.term == nil {
                    out[out.count - 1] = KiWord(id: last.id, pre: last.pre + last.core + last.post, core: c, term: r.term)
                    continue
                }
            }
            out.append(KiWord(id: out.count, core: c, term: r.term))
        }
    }
    return out
}

/// 全屏沉浸页忽略了安全区，GeometryReader 读到的上下留白是 0；从窗口读真正的刘海与灵动岛高度
@MainActor
func immersiveSafeInsets(_ geo: GeometryProxy) -> EdgeInsets {
    let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows).first { $0.isKeyWindow }?.safeAreaInsets ?? .zero
    return EdgeInsets(top: max(geo.safeAreaInsets.top, w.top), leading: 0,
                      bottom: max(geo.safeAreaInsets.bottom, w.bottom), trailing: 0)
}

/// 截图与外部入口：`-kantImmersive <段号>`，可加 `-kiLine n`、`-kiTap 术语`、`-kiGerman`、`-pausePlayback`
struct KantImmersiveLaunchView: View {
    let id: Int
    init(id: Int) {
        self.id = id
        UserDefaults.standard.set(ProcessInfo.processInfo.arguments.contains("-kiGerman") ? "de" : "en", forKey: "kiLang")
    }
    var body: some View {
        let args = ProcessInfo.processInfo.arguments
        func value(_ k: String) -> String? {
            guard let i = args.firstIndex(of: k), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        return KantImmersiveView(id: id, line: Int(value("-kiLine") ?? "0") ?? 0, tap: value("-kiTap"),
                                 paused: args.contains("-pausePlayback"), close: {})
    }
}
