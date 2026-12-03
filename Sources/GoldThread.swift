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
    /// 出发点（皇冠所在处）：x 为排版宽度的比例，y 为点
    var origin = CGPoint(x: 1, y: -14)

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
        let o = CGPoint(x: origin.x * bounds.maxX, y: origin.y)
        let far = slices.map { hypot($0.1.midX - o.x, $0.1.midY - o.y) }.max() ?? 1
        let local: [Double] = slices.map { _, r in
            let d = hypot(r.midX - o.x, r.midY - o.y) / max(1, far)
            return min(1, max(0, (progress - d * 0.6) / 0.4))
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
            curve.addQuadCurve(to: target, control: CGPoint(x: (o.x + target.x) / 2, y: min(o.y, target.y) - 24))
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

/// 段落右上角的皇冠：Liquid Glass 小圆片；金线展开时缩小、淡去，像是化成了丝线
struct SupremeCrown: View {
    let woven: Bool
    var body: some View {
        Image(systemName: "crown.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Moon.gold)
            .frame(width: 26, height: 26)
            .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.3)).interactive(), in: .circle)
            .scaleEffect(woven ? 0.35 : 1)
            .opacity(woven ? 0 : 1)
            .blur(radius: woven ? 3 : 0)
            .accessibilityLabel("至高段落")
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
