import SwiftUI

// MARK: - 至高段落：皇冠化作金线
// 静止时只有一枚金色皇冠（Liquid Glass 小圆片里）。读者一点段落，皇冠渐渐收起，
// 从皇冠的位置抽出一缕缕金色丝线，按离皇冠的远近依次飞到每个字旁，绕字一周；再点一次，金线收回皇冠。

/// 让每个字母依次发出金光的文字渲染器（progress 0 → 1 可动画）
/// 从皇冠所在的右上角开始，按远近逐字点亮：字形本身变成金色，背后透出柔和的金色光晕；
/// 点亮之前有一缕细细的金光从皇冠飞到这个字。
struct GoldThreadRenderer: TextRenderer, Animatable {
    var progress: Double
    var dark = false
    /// 出发点：段落中心的“太阳”（x、y 都是排版区域的比例）
    var origin = CGPoint(x: 0.5, y: 0.5)

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var glowColor: Color { Color(red: 1.0, green: 0.80, blue: 0.34) }
    private var inkColors: [Color] {
        dark ? [Color(red: 1.0, green: 0.86, blue: 0.52), Color(red: 1.0, green: 0.96, blue: 0.82), Color(red: 0.98, green: 0.78, blue: 0.40)]
             : [Color(red: 0.72, green: 0.50, blue: 0.08), Color(red: 0.88, green: 0.66, blue: 0.18), Color(red: 0.66, green: 0.44, blue: 0.06)]
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        guard progress > 0.001 else {
            for line in layout { ctx.draw(line) }
            return
        }
        // 逐字（字形片段）收集，并算出每个字自己的点亮进度
        var slices: [(Text.Layout.RunSlice, CGRect)] = []
        var bounds = CGRect.null
        for line in layout {
            bounds = bounds.union(line.typographicBounds.rect)
            for run in line { for slice in run { slices.append((slice, slice.typographicBounds.rect)) } }
        }
        let o = CGPoint(x: bounds.minX + origin.x * bounds.width, y: bounds.minY + origin.y * bounds.height)
        let far = slices.map { hypot($0.1.midX - o.x, $0.1.midY - o.y) }.max() ?? 1
        let local: [Double] = slices.map { _, r in
            let d = hypot(r.midX - o.x, r.midY - o.y) / max(1, far)
            return min(1, max(0, (progress - d * 0.62) / 0.38))
        }
        let area = Path(bounds.insetBy(dx: -12, dy: -12))
        let ink = GraphicsContext.Shading.linearGradient(Gradient(colors: inkColors),
                                                         startPoint: CGPoint(x: bounds.minX, y: bounds.minY),
                                                         endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY))

        // 1. 原来的字：随着点亮渐渐退去
        for (i, (slice, _)) in slices.enumerated() {
            var c = ctx
            c.opacity = 1 - local[i]
            c.draw(slice)
        }
        // 2. 金色光晕：把已点亮的字形画进一层、染成金色、再模糊，叠两层（近光与远光）
        func goldLayer(_ g: inout GraphicsContext, _ shading: GraphicsContext.Shading, boost: Double) {
            for (i, (slice, _)) in slices.enumerated() where local[i] > 0 {
                var c = g
                c.opacity = min(1, local[i] * boost)
                c.draw(slice)
            }
            g.blendMode = .sourceAtop
            g.fill(area, with: shading)
        }
        ctx.drawLayer { wide in
            wide.addFilter(.blur(radius: 7))
            wide.opacity = dark ? 0.55 : 0.4
            wide.drawLayer { g in goldLayer(&g, .color(glowColor), boost: 1) }
        }
        ctx.drawLayer { near in
            near.addFilter(.blur(radius: 2.2))
            near.opacity = dark ? 0.9 : 0.6
            near.drawLayer { g in goldLayer(&g, .color(glowColor), boost: 1.3) }
        }
        // 3. 字形本身：金色墨水
        ctx.drawLayer { g in goldLayer(&g, ink, boost: 1) }
        // 4. 正在点亮的字：从皇冠飞来的一缕细光
        var streaks = Path()
        for (i, (_, r)) in slices.enumerated() where local[i] > 0 && local[i] < 0.45 {
            let f = local[i] / 0.45
            var curve = Path()
            let target = CGPoint(x: r.midX, y: r.midY)
            curve.move(to: o)
            curve.addLine(to: target)          // 太阳光：从中心沿直线射向每个字
            streaks.addPath(curve.trimmedPath(from: max(0, f - 0.18), to: f))
        }
        if !streaks.isEmpty {
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 1.5))
                l.stroke(streaks, with: .color(glowColor), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
            ctx.stroke(streaks, with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: 0.5, lineCap: .round))
        }
    }
}

/// 至高段落背景中心的“太阳”：静止时是一枚淡淡的金色皇冠和一圈微光；
/// 点亮时光芒放大、缓缓旋转，金光从中心射向每个字。
struct SupremeSun: View {
    let lit: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var spin = false

    var body: some View {
        let dark = scheme == .dark
        GeometryReader { geo in
            let r = max(geo.size.width, geo.size.height) * 0.75
            ZStack {
                // 光晕
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.84, blue: 0.42).opacity(lit ? (dark ? 0.42 : 0.32) : 0.10),
                                                  Color(red: 1, green: 0.78, blue: 0.30).opacity(lit ? 0.12 : 0.03), .clear],
                                         center: .center, startRadius: 0, endRadius: r * (lit ? 0.9 : 0.45)))
                    .frame(width: r * 2, height: r * 2)
                // 光芒：细长的楔形，从中心向外渐隐
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let n = 24
                    for i in 0..<n {
                        let a = Double(i) / Double(n) * 2 * .pi
                        let len = r * (i.isMultiple(of: 2) ? 1.0 : 0.62)
                        let w = (i.isMultiple(of: 2) ? 0.035 : 0.022)
                        var p = Path()
                        p.move(to: c)
                        p.addLine(to: CGPoint(x: c.x + cos(a - w) * len, y: c.y + sin(a - w) * len))
                        p.addLine(to: CGPoint(x: c.x + cos(a + w) * len, y: c.y + sin(a + w) * len))
                        p.closeSubpath()
                        ctx.fill(p, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.86, blue: 0.5).opacity(dark ? 0.5 : 0.38), .clear]),
                                                          center: c, startRadius: 6, endRadius: len))
                    }
                }
                .frame(width: r * 2, height: r * 2)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .scaleEffect(lit ? 1 : 0.25)
                .opacity(lit ? 1 : 0)
                // 皇冠：太阳的核心
                Image(systemName: "crown.fill")
                    .font(.system(size: lit ? 34 : 26, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.55), Color(red: 0.85, green: 0.62, blue: 0.18)],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color(red: 1, green: 0.8, blue: 0.35).opacity(lit ? 0.9 : 0.4), radius: lit ? 18 : 6)
                    .opacity(lit ? 0.32 : (dark ? 0.22 : 0.16))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .allowsHitTesting(false)
        .onChange(of: lit, initial: true) { _, on in
            if on {
                withAnimation(.linear(duration: 90).repeatForever(autoreverses: false)) { spin = true }
            } else {
                withAnimation(.easeOut(duration: 0.8)) { spin = false }
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// 至高段落文字：加上金线渲染
    func goldThreads(_ progress: Double) -> some View {
        modifier(GoldThreadsModifier(progress: progress))
    }
}

private struct GoldThreadsModifier: ViewModifier {
    let progress: Double
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.textRenderer(GoldThreadRenderer(progress: progress, dark: scheme == .dark))
    }
}
