import SwiftUI

// MARK: - 首页视图的标题

struct HomeTitle: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Pure").font(.system(size: 34, weight: .semibold, design: .serif))
                Text(title).font(.system(size: 15, weight: .medium, design: .serif)).foregroundStyle(Color.primary.opacity(0.55))
                Spacer()
            }
            Text(subtitle).font(.caption).foregroundStyle(Color.primary.opacity(0.5))
        }
        .padding(.horizontal, 20)
    }
}

/// 一块“名牌”：所有视图共用，按分级换外观
struct FamePlate: View {
    let thinker: Thinker
    var compact = false
    var body: some View {
        let s = fameTotal(thinker)
        let tier = FameTier(s)
        VStack(spacing: 1) {
            CartoonAvatar(thinker: thinker, size: compact ? 16 : 22)
            Text(shortName(thinker))
                .font(.system(size: compact ? 11 : (tier == .pure ? 15 : 13), weight: .semibold, design: .serif))
                .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
            Text(s > 0 ? "\(s)" : "未评").font(.system(size: compact ? 9 : 10, weight: .medium).monospacedDigit())
                .foregroundStyle(tier.deep)
        }
        .foregroundStyle(Color.primary)
        .padding(.horizontal, 4)
    }
}

// MARK: - 金字塔
//
// 所有石块在同一个 GlassEffectContainer 里：系统一次取样整座塔，按下的石块（可交互玻璃）会和邻石短暂相融。
// 点一块石头，塔从这一层裂开，这块玻璃变形成一张名片；再点一次或点名片的关闭收回原位。

struct PyramidView: View {
    @State private var detail: Thinker?
    @State private var focus: Thinker?
    @State private var shown = false
    @State private var apexLit = false
    @Namespace private var glassNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.glassStyle) private var glassStyle
    private let rowSizes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 9, 7]
    private let cardHeight = 176.0

    var body: some View {
        let rows = makeRows()
        let openRow = focus.flatMap { f in rows.firstIndex { $0.contains { $0.id == f.id } } }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    HomeTitle(title: "金字塔", subtitle: "按总分分层：塔尖是得分最高者，越往下越宽；点一块石头展开").padding(.bottom, 18)
                    GeometryReader { g in
                        let W = g.size.width
                        ZStack(alignment: .top) {
                            PyramidBackdrop(apexLit: apexLit).frame(width: W, height: pyramidHeight(rows, open: openRow != nil))
                            GlassEffectContainer(spacing: 3) {
                                VStack(spacing: 6) {
                                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                                        let rowW = min(W - 16, 80 + Double(i) * (W - 96) / Double(rowSizes.count - 1))
                                        HStack(spacing: 4) {
                                            ForEach(row) { t in stone(t, width: (rowW - Double(row.count - 1) * 4) / Double(row.count), level: i) }
                                        }
                                        .frame(width: rowW)
                                        .opacity(shown ? 1 : 0)
                                        .offset(y: shown || reduceMotion ? 0 : 30)
                                        .animation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.6, bounce: 0.25).delay(Double(rows.count - i) * 0.06), value: shown)
                                        if openRow == i, let f = focus {
                                            card(f, width: min(W - 32, 360)).id("pyramid.card")
                                        }
                                    }
                                }
                            }
                            .padding(.top, 34)
                        }
                        .frame(width: W)
                    }
                    .frame(height: pyramidHeight(rows, open: openRow != nil))
                    legend.padding(.top, 14).padding(.bottom, 40)
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: focus?.id) { _, id in
                guard id != nil else { return }
                // 名片展开后让它停在屏幕中间
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    withAnimation(.smooth(duration: 0.45)) { proxy.scrollTo("pyramid.card", anchor: .center) }
                }
            }
        }
        .onAppear {
            shown = true
            // 各层落定后，塔尖的光亮起
            let settle = reduceMotion ? 0.3 : Double(rowSizes.count) * 0.06 + 0.7
            DispatchQueue.main.asyncAfter(deadline: .now() + settle) {
                withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 1.2)) { apexLit = true }
            }
            // 截图用：-pyramidFocus <人物 id> 入场后展开这个人的名片
            let a = ProcessInfo.processInfo.arguments
            if let k = a.firstIndex(of: "-pyramidFocus"), k + 1 < a.count, let t = thinkers.first(where: { $0.id == a[k + 1] }) {
                DispatchQueue.main.asyncAfter(deadline: .now() + settle + 0.4) { reveal(t) }
            }
        }
        .sheet(item: $detail) { FameSheet(thinker: $0) }
    }

    private func pyramidHeight(_ rows: [[Thinker]], open: Bool) -> Double { 34 + Double(rows.count) * 58 + 70 + (open ? cardHeight + 12 : 0) }

    private func makeRows() -> [[Thinker]] {
        var out: [[Thinker]] = []
        var i = 0
        for n in rowSizes where i < rankedThinkers.count {
            out.append(Array(rankedThinkers[i..<min(rankedThinkers.count, i + n)]))
            i += n
        }
        if i < rankedThinkers.count { out.append(Array(rankedThinkers[i...])) }
        return out
    }

    private func reveal(_ t: Thinker?) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : glassStyle.animation(0.5)) { focus = t }
    }

    @ViewBuilder
    private func stone(_ t: Thinker, width: Double, level: Int) -> some View {
        let tier = FameTier(fameTotal(t))
        if focus?.id == t.id {
            // 这块石头已经变成了下面的名片：原位留空
            Color.clear.frame(width: width, height: 52)
        } else {
            Button { reveal(t) } label: {
                FamePlate(thinker: t, compact: width < 46)
                    .frame(width: width, height: 52)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .modifier(FameCardStyle(tier: tier, region: t.region, radius: level == 0 ? 14 : 8, glassID: t.id, glassNS: glassNS, interactive: true))
            .glassEffectTransition(.matchedGeometry)
            // 塔尖：落定后一圈柔和的金光
            .background {
                if level == 0 {
                    RoundedRectangle(cornerRadius: 18).fill(fameGold.opacity(apexLit ? 0.35 : 0)).blur(radius: 14).padding(-10)
                }
            }
            .accessibilityHint("展开名片")
        }
    }

    /// 石块变形成的名片：头像、分数环、等级与年代、一句话主张，以及“评分与证据”
    private func card(_ t: Thinker, width: Double) -> some View {
        let s = fameTotal(t)
        let tier = FameTier(s)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                CartoonAvatar(thinker: t, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(fullName(t)).font(.system(size: 20, weight: .semibold, design: .serif)).lineLimit(1).minimumScaleFactor(0.7)
                    Text("\(tier.name) · \(t.region.title) · \(t.approx ? "约" : "")\(yearText(t.born))–\(yearText(t.died))")
                        .font(.caption2).foregroundStyle(tier.deep).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 4)
                FameRing(score: s, size: 44)
            }
            Text(t.thesis).font(.footnote).foregroundStyle(Color.primary.opacity(0.75)).lineLimit(2)
            HStack {
                Button("评分与证据") { detail = t }.buttonStyle(.glassProminent)
                Spacer()
                Button { reveal(nil) } label: { Label("收回", systemImage: "chevron.up") }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("pyramid.close")
            }
        }
        .foregroundStyle(Color.primary)
        .padding(16)
        .frame(width: width, height: cardHeight, alignment: .top)
        .modifier(FameCardStyle(tier: tier, region: t.region, radius: 24, glassID: t.id, glassNS: glassNS))
        .glassEffectTransition(.matchedGeometry)
        .padding(.vertical, 6)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach([(FameTier.pure, "≥ 85"), (.fine, "75–84"), (.plain, "< 75")], id: \.1) { tier, b in
                let a = tier.name
                HStack(spacing: 4) {
                    Circle().fill(LinearGradient(colors: tier.sheen, startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 9, height: 9)
                    Text(a).font(.caption.weight(.semibold))
                    Text(b).font(.caption2.monospacedDigit()).foregroundStyle(Color.primary.opacity(0.5))
                }
            }
        }
    }
}

/// 金字塔背后的沙漠：太阳、塔身、沙丘
private struct PyramidBackdrop: View {
    var apexLit = false
    var body: some View {
        Canvas { ctx, size in
            let W = size.width, H = size.height
            // 塔尖的光：各层落定后亮起
            if apexLit {
                let tip = CGPoint(x: W / 2, y: 40)
                ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 120, y: tip.y - 120, width: 240, height: 240)),
                         with: .radialGradient(Gradient(colors: [Color.white.opacity(0.55), fameGold.opacity(0.18), .clear]), center: tip, startRadius: 0, endRadius: 120))
            }
            let sun = CGPoint(x: W * 0.82, y: 60)
            ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 90, y: sun.y - 90, width: 180, height: 180)),
                     with: .radialGradient(Gradient(colors: [fameGold.opacity(0.35), fameGold.opacity(0.08), .clear]), center: sun, startRadius: 0, endRadius: 90))
            ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 22, y: sun.y - 22, width: 44, height: 44)), with: .color(fameGold.opacity(0.35)))
            var body = Path()
            body.move(to: CGPoint(x: W / 2, y: 4))
            body.addLine(to: CGPoint(x: W + 10, y: H - 50))
            body.addLine(to: CGPoint(x: -10, y: H - 50))
            body.closeSubpath()
            ctx.fill(body, with: .linearGradient(Gradient(colors: [fameGold.opacity(0.22), fameGold.opacity(0.08)]),
                                                 startPoint: CGPoint(x: W / 2, y: 0), endPoint: CGPoint(x: W / 2, y: H)))
            // 受光面与背光面
            var shade = Path()
            shade.move(to: CGPoint(x: W / 2, y: 4))
            shade.addLine(to: CGPoint(x: W + 10, y: H - 50))
            shade.addLine(to: CGPoint(x: W * 0.62, y: H - 50))
            shade.closeSubpath()
            ctx.fill(shade, with: .color(Color.black.opacity(0.05)))
            var dune = Path()
            dune.move(to: CGPoint(x: 0, y: H - 40))
            dune.addCurve(to: CGPoint(x: W, y: H - 46), control1: CGPoint(x: W * 0.3, y: H - 70), control2: CGPoint(x: W * 0.7, y: H - 20))
            dune.addLine(to: CGPoint(x: W, y: H)); dune.addLine(to: CGPoint(x: 0, y: H)); dune.closeSubpath()
            ctx.fill(dune, with: .color(fameGold.opacity(0.12)))
        }
    }
}

// MARK: - 圆桌

struct RoundTableView: View {
    @State private var focus: String?
    @State private var detail: Thinker?
    // 两排交错落座：外圈与内圈相隔 44pt，整张桌子缩到约一屏半，线条不必放大就很清楚
    private let S = 580.0
    private var R: Double { S / 2 - 34 }

    var body: some View {
        let order = thinkers.sorted { $0.born < $1.born }
        ScrollView([.horizontal, .vertical]) {
            ZStack {
                // 桌面：一整块大玻璃圆盘
                Circle().fill(.clear)
                    .frame(width: R * 2 - 110, height: R * 2 - 110)
                    .glassEffect(Glass.regular.tint(fameGold.opacity(0.08)), in: .circle)
                Circle().strokeBorder(fameGold.opacity(0.3), lineWidth: 0.8).frame(width: R * 2 - 124, height: R * 2 - 124)
                Canvas { ctx, size in drawArcs(&ctx, order) }
                    .frame(width: S, height: S)
                    .allowsHitTesting(false)
                center
                // 82 个座位共用一个玻璃容器（与桌面分开，免得内圈座位和桌面玻璃融在一起）
                GlassEffectContainer(spacing: 0) {
                    ZStack {
                        ForEach(Array(order.enumerated()), id: \.element.id) { i, t in seat(t, i, order.count) }
                    }
                    .frame(width: S, height: S)
                }
            }
            .frame(width: S, height: S)
        }
        .defaultScrollAnchor(.center)
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            HomeTitle(title: "圆桌", subtitle: "按年代围坐一圈，人人平等；光晕表示分数，点人物看影响关系")
                .padding(.bottom, 10)
                .background(.ultraThinMaterial.opacity(0.9))
        }
        .sheet(item: $detail) { FameSheet(thinker: $0) }
    }

    private func pos(_ i: Int, _ n: Int) -> CGPoint {
        let a = Double(i) / Double(n) * 2 * .pi - .pi / 2
        let r = i % 2 == 0 ? R : R - 44
        return CGPoint(x: S / 2 + cos(a) * r, y: S / 2 + sin(a) * r)
    }

    private func drawArcs(_ ctx: inout GraphicsContext, _ order: [Thinker]) {
        let idx = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1.id, $0) })
        for inf in influences {
            guard let a = idx[inf.from], let b = idx[inf.to] else { continue }
            let on = focus == nil || focus == inf.from || focus == inf.to
            let p = pos(a, order.count), q = pos(b, order.count)
            var path = Path()
            path.move(to: p)
            // 弧线弯向圆心：越远的两人，弧线越深入桌心
            path.addQuadCurve(to: q, control: CGPoint(x: S / 2 + (p.x + q.x - S) * 0.15, y: S / 2 + (p.y + q.y - S) * 0.15))
            // 线条要清楚：实色、够粗、圆头；未选中时也保持可辨认
            let col = inf.critical ? Color(red: 0.82, green: 0.32, blue: 0.24) : Color(red: 0.72, green: 0.52, blue: 0.16)
            let alpha: Double = focus == nil ? 0.55 : (on ? 1 : 0.08)
            ctx.stroke(path, with: .color(col.opacity(alpha)),
                       style: StrokeStyle(lineWidth: on && focus != nil ? 2.2 : 1.3, lineCap: .round, dash: inf.critical ? [5, 4] : []))
        }
    }

    private var center: some View {
        VStack(spacing: 10) {
            if let id = focus, let t = thinkers.first(where: { $0.id == id }) {
                CartoonAvatar(thinker: t, size: 34)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                Text(fullName(t)).font(.system(size: 30, weight: .semibold, design: .serif))
                    .contentTransition(.opacity)
                FameRing(score: fameTotal(t), size: 64)
                Text(t.thesis).font(.footnote).foregroundStyle(Color.primary.opacity(0.7))
                    .multilineTextAlignment(.center).frame(width: 250)
                Button("评分与证据") { detail = t }.buttonStyle(.glassProminent)
            }
            if focus == nil {
                Text("圆 桌").font(.system(size: 40, weight: .semibold, design: .serif)).tracking(8)
                Text("\(thinkers.count) 位思想家 · \(influences.count) 条影响关系").font(.footnote).foregroundStyle(Color.primary.opacity(0.55))
                Text("金线为继承，红色虚线为批判").font(.caption2).foregroundStyle(Color.primary.opacity(0.45))
            }
        }
        .animation(.smooth, value: focus)
    }

    private func seat(_ t: Thinker, _ i: Int, _ n: Int) -> some View {
        let p = pos(i, n)
        let s = fameTotal(t)
        let tier = FameTier(s)
        let on = focus == t.id
        let glow = 0.15 + Double(max(0, s - 40)) / 60 * 0.6
        return Button {
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) { focus = on ? nil : t.id }
        } label: {
            CartoonAvatar(thinker: t, size: 30)
                .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
        .glassEffect(Glass.regular.tint(tier.color.opacity(0.4)).interactive(), in: .circle)
        .overlay(Circle().strokeBorder(LinearGradient(colors: tier.sheen, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8))
        .background(Circle().fill(RadialGradient(colors: [tier.color.opacity(glow), .clear], center: .center, startRadius: 10, endRadius: 28)).frame(width: 56, height: 56))
        .overlay(alignment: .bottom) {
            Text(shortName(t))
                .font(.system(size: 8.5, weight: .semibold, design: .serif))
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(Color.primary)
                .frame(width: 52)
                .offset(y: 13)
                .allowsHitTesting(false)
        }
        .scaleEffect(on ? 1.25 : 1)
        .position(p)
        .accessibilityLabel(fullName(t))
    }
}

// MARK: - 天堂（但丁《天堂篇》的九重天）

struct HeavenView: View {
    @State private var detail: Thinker?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let S = 920.0
    private let ringSizes = [2, 3, 4, 5, 6, 8, 9, 11, 13]
    private let ringNames = ["原动天", "恒星天", "土星天", "木星天", "火星天", "太阳天", "金星天", "水星天", "月亮天"]

    var body: some View {
        let rings = makeRings()
        ScrollView([.horizontal, .vertical]) {
            // 逐帧只改位置与少数几个数：星空与轨道是静态画布，不再每帧重画；每一重天的玻璃放进一个容器，一次取样
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: detail != nil || reduceMotion)) { tl in
                let now = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
                ZStack {
                    HeavenBackdrop(S: S, rings: rings.count)
                    HeavenRays(S: S)
                        .rotationEffect(.radians(now * 0.03))
                        .allowsHitTesting(false)
                    HeavenStars(S: S, seed: 0).opacity(0.55 + 0.45 * abs(sin(now * 0.8)))
                    HeavenStars(S: S, seed: 1).opacity(0.55 + 0.45 * abs(cos(now * 0.7)))
                    ForEach(Array(rings.enumerated()), id: \.offset) { r, ring in
                        let rad = radius(r)
                        Text(ringNames[r] + (ring.last.map { " · ≥\(fameTotal($0))" } ?? ""))
                            .font(.system(size: 10, weight: .medium, design: .serif))
                            .foregroundStyle(Color.primary.opacity(0.45))
                            .position(x: S / 2, y: S / 2 - rad - 14)
                        GlassEffectContainer(spacing: 2) {
                            ZStack {
                                ForEach(Array(ring.enumerated()), id: \.element.id) { k, t in
                                    // 每一重天以不同速度、交替方向缓缓转动
                                    let dir = r % 2 == 0 ? 1.0 : -1.0
                                    let a = Double(k) / Double(ring.count) * 2 * .pi + dir * now * 0.6 / (rad / 60) + Double(r) * 0.7
                                    soul(t, size: 56 - Double(r) * 2)
                                        .position(x: S / 2 + cos(a) * rad, y: S / 2 + sin(a) * rad)
                                }
                            }
                            .frame(width: S, height: S)
                        }
                    }
                    VStack(spacing: 2) {
                        Text("至高天").font(.system(size: 13, weight: .semibold, design: .serif)).tracking(3)
                        Text("Empyrean").font(.system(size: 9, design: .serif)).foregroundStyle(Color.primary.opacity(0.5))
                    }
                    .position(x: S / 2, y: S / 2)
                }
                .frame(width: S, height: S)
            }
        }
        .defaultScrollAnchor(.center)
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            HomeTitle(title: "天堂", subtitle: "仿但丁《天堂篇》：分数越高，越靠近中心的光")
                .padding(.bottom, 10)
                .background(.ultraThinMaterial.opacity(0.9))
        }
        .sheet(item: $detail) { FameSheet(thinker: $0) }
    }

    private func radius(_ r: Int) -> Double { 78 + Double(r) * 43 }

    private func makeRings() -> [[Thinker]] {
        var out: [[Thinker]] = []
        var i = 0
        for n in ringSizes where i < rankedThinkers.count {
            out.append(Array(rankedThinkers[i..<min(rankedThinkers.count, i + n)]))
            i += n
        }
        if i < rankedThinkers.count { out[out.count - 1] += rankedThinkers[i...] }
        return out
    }

    private func soul(_ t: Thinker, size: Double) -> some View {
        let tier = FameTier(fameTotal(t))
        return Button { detail = t } label: {
            FamePlate(thinker: t, compact: size < 50)
                .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .glassEffect(Glass.regular.tint(tier.color.opacity(0.4)).interactive(), in: .circle)
        .overlay(Circle().strokeBorder(LinearGradient(colors: tier.sheen, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8))
    }
}

/// 天堂的静态部分：中心的光与九重天轨道（只画一次）
private struct HeavenBackdrop: View {
    let S: Double
    let rings: Int
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: S / 2, y: S / 2)
            // 中心的光：一层层向外淡去
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 260, y: c.y - 260, width: 520, height: 520)),
                     with: .radialGradient(Gradient(colors: [Color.white.opacity(0.95), fameGold.opacity(0.45), fameGold.opacity(0.08), .clear]),
                                           center: c, startRadius: 0, endRadius: 260))
            // 九重天的轨道
            for r in 0..<rings {
                let rad = 78 + Double(r) * 43
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)),
                           with: .color(fameGold.opacity(0.28 - Double(r) * 0.02)), lineWidth: r == 0 ? 1.2 : 0.7)
            }
        }
        .frame(width: S, height: S)
        .allowsHitTesting(false)
    }
}

/// 光芒：静态画一次，整体慢慢旋转
private struct HeavenRays: View {
    let S: Double
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: S / 2, y: S / 2)
            for k in 0..<24 {
                let a = Double(k) / 24 * 2 * .pi
                var ray = Path()
                ray.move(to: c)
                ray.addLine(to: CGPoint(x: c.x + cos(a - 0.03) * 440, y: c.y + sin(a - 0.03) * 440))
                ray.addLine(to: CGPoint(x: c.x + cos(a + 0.03) * 440, y: c.y + sin(a + 0.03) * 440))
                ray.closeSubpath()
                ctx.fill(ray, with: .radialGradient(Gradient(colors: [fameGold.opacity(0.10), .clear]), center: c, startRadius: 40, endRadius: 440))
            }
        }
        .frame(width: S, height: S)
    }
}

/// 星辰：两层静态画布，各自整体明暗交替，看起来在闪烁
private struct HeavenStars: View {
    let S: Double
    let seed: Int
    var body: some View {
        Canvas { ctx, size in
            for i in stride(from: seed, to: 140, by: 2) {
                let fi = Double(i)
                let x = fract(sin(fi * 12.9898) * 43758.5453) * S
                let y = fract(sin(fi * 78.233) * 12345.678) * S
                let r = 0.6 + fract(fi * 0.37) * 1.2
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(fameGold.opacity(0.3)))
            }
        }
        .frame(width: S, height: S)
        .allowsHitTesting(false)
    }
}

// MARK: - 罗马神殿（仿万神殿：穹顶、圆孔光柱、三排柱廊）

struct TempleView: View {
    @State private var detail: Thinker?
    @State private var lit = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                HomeTitle(title: "罗马神殿", subtitle: "仿万神殿：最高分者立在穹顶圆孔落下的光里；三门学科各占一排柱廊，柱高即分数")
                if let top = rankedThinkers.first { dome(top) }
                ForEach(Region.allCases, id: \.self) { r in colonnade(r) }
                Spacer(minLength: 30)
            }
        }
        .scrollIndicators(.hidden)
        .onAppear { withAnimation(.easeOut(duration: 1.6)) { lit = true } }
        .sheet(item: $detail) { FameSheet(thinker: $0) }
    }

    private func dome(_ t: Thinker) -> some View {
        ZStack(alignment: .bottom) {
            DomeShape(lit: lit).aspectRatio(2, contentMode: .fit)
            Button { detail = t } label: {
                VStack(spacing: 6) {
                    Text(FameTier(fameTotal(t)).name.map(String.init).joined(separator: " ")).font(.system(size: 10, weight: .semibold, design: .serif)).tracking(4).foregroundStyle(FameTier(fameTotal(t)).deep)
                    Text(fullName(t)).font(.system(size: 26, weight: .semibold, design: .serif))
                    FameRing(score: fameTotal(t), size: 46)
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 26).padding(.vertical, 14)
            }
            .buttonStyle(.plain)
            .modifier(FameCardStyle(tier: FameTier(fameTotal(t)), region: t.region, radius: 26))
            .padding(.bottom, 18)
            .scaleEffect(lit ? 1 : 0.9)
            .opacity(lit ? 1 : 0)
        }
        .padding(.horizontal, 16)
    }

    private func colonnade(_ r: Region) -> some View {
        let people = rankedThinkers.filter { $0.region == r }
        let latin = ["china": "SINAE", "west": "OCCIDENS", "math": "MATHESIS"][r.rawValue] ?? ""
        return VStack(spacing: 0) {
            // 山花（三角楣）与额枋
            ZStack {
                Pediment().fill(LinearGradient(colors: [fameGold.opacity(0.22), fameGold.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                Pediment().stroke(fameGold.opacity(0.45), lineWidth: 0.8)
                VStack(spacing: 1) {
                    Text(latin).font(.system(size: 11, weight: .semibold, design: .serif)).tracking(5)
                    Text(r.title).font(.system(size: 15, weight: .semibold, design: .serif))
                }
                .padding(.top, 18)
            }
            .frame(height: 64)
            .padding(.horizontal, 16)
            Rectangle().fill(fameGold.opacity(0.25)).frame(height: 8).padding(.horizontal, 16)
            ScrollView(.horizontal) {
                GlassEffectContainer(spacing: 0) {
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(Array(people.enumerated()), id: \.element.id) { k, t in column(t, order: k) }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 6)
            }
            .scrollIndicators(.hidden)
            // 台阶
            VStack(spacing: 2) {
                Rectangle().fill(fameGold.opacity(0.18)).frame(height: 5)
                Rectangle().fill(fameGold.opacity(0.12)).frame(height: 5).padding(.horizontal, -6)
            }
            .padding(.horizontal, 16)
        }
    }

    private func column(_ t: Thinker, order k: Int) -> some View {
        let s = fameTotal(t)
        let tier = FameTier(s)
        // 柱子按分数升起：入场时从柱础长到自己的高度，高分在前
        let full = 90 + Double(max(0, s - 30)) * 2.1
        let h = lit || reduceMotion ? full : 24
        let name = shortName(t).replacingOccurrences(of: "·", with: "")
        return Button { detail = t } label: {
            VStack(spacing: 0) {
                CartoonAvatar(thinker: t, size: 26)
                // 柱头
                Text("\(s)").font(.system(size: 11, weight: .semibold, design: .serif).monospacedDigit())
                    .foregroundStyle(tier.deep)
                    .frame(width: 46, height: 18)
                    .background(tier.color.opacity(0.35), in: .rect(cornerRadius: 3))
                // 柱身：凹槽线 + 竖排名字
                ZStack {
                    HStack(spacing: 6) { ForEach(0..<4, id: \.self) { _ in Rectangle().fill(Color.primary.opacity(0.06)).frame(width: 1) } }
                    if NameLang.current == .zh {
                        VStack(spacing: 0) {
                            ForEach(Array(name.prefix(6).enumerated()), id: \.offset) { _, ch in
                                Text(String(ch)).font(.system(size: tier == .pure ? 15 : 13, weight: .semibold, design: .serif))
                            }
                        }
                    } else {
                        // 西文名字：沿柱身竖排（旋转 90°）
                        Text(name).font(.system(size: tier == .pure ? 13 : 11, weight: .semibold, design: .serif))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .fixedSize()
                            .frame(width: h - 8)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 30, height: h - 8)
                    }
                }
                .frame(width: 36, height: h)
                .clipShape(.rect(cornerRadius: 6))
                .glassEffect(Glass.regular.tint(tier.color.opacity(0.35)), in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(LinearGradient(colors: tier.sheen, startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                // 柱础
                RoundedRectangle(cornerRadius: 2).fill(fameGold.opacity(0.2)).frame(width: 46, height: 7)
            }
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.2).delay(0.25 + Double(min(k, 14)) * 0.05), value: lit)
    }
}

private struct Pediment: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// 穹顶剖面：格子天花（藻井）、顶上的圆孔、落下的一道光
private struct DomeShape: View {
    let lit: Bool
    var body: some View {
        Canvas { ctx, size in
            let W = size.width, H = size.height
            let c = CGPoint(x: W / 2, y: H)
            let R = min(W / 2, H)
            // 穹顶
            var dome = Path()
            dome.addArc(center: c, radius: R, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            dome.closeSubpath()
            ctx.fill(dome, with: .linearGradient(Gradient(colors: [fameGold.opacity(0.16), fameGold.opacity(0.04)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: H)))
            // 藻井：五圈格子
            for ring in 1...5 {
                let r = R * (1 - Double(ring) * 0.14)
                var arc = Path()
                arc.addArc(center: c, radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                ctx.stroke(arc, with: .color(fameGold.opacity(0.22)), lineWidth: 0.7)
            }
            for k in 1..<14 {
                let a = Double.pi + Double(k) / 14 * Double.pi
                var l = Path()
                l.move(to: CGPoint(x: c.x + cos(a) * R * 0.3, y: c.y + sin(a) * R * 0.3))
                l.addLine(to: CGPoint(x: c.x + cos(a) * R, y: c.y + sin(a) * R))
                ctx.stroke(l, with: .color(fameGold.opacity(0.18)), lineWidth: 0.6)
            }
            ctx.stroke(dome, with: .color(fameGold.opacity(0.5)), lineWidth: 1)
            // 圆孔与光柱
            let top = CGPoint(x: c.x, y: c.y - R)
            ctx.fill(Path(ellipseIn: CGRect(x: top.x - 18, y: top.y - 4, width: 36, height: 8)), with: .color(Color.white.opacity(0.9)))
            if lit {
                var beam = Path()
                beam.move(to: CGPoint(x: top.x - 16, y: top.y))
                beam.addLine(to: CGPoint(x: top.x + 16, y: top.y))
                beam.addLine(to: CGPoint(x: top.x + 70, y: H))
                beam.addLine(to: CGPoint(x: top.x - 70, y: H))
                beam.closeSubpath()
                ctx.fill(beam, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.75), fameGold.opacity(0.25), fameGold.opacity(0.05)]),
                                                     startPoint: top, endPoint: CGPoint(x: top.x, y: H)))
            }
        }
    }
}
