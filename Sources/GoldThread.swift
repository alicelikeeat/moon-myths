import SwiftUI

// MARK: - 至高段落：皇冠化作金线
// 静止时只有一枚金色皇冠（Liquid Glass 小圆片里）。读者一点段落，皇冠渐渐收起，
// 从皇冠的位置抽出一缕缕金色丝线，按离皇冠的远近依次飞到每个字旁，绕字一周；再点一次，金线收回皇冠。

/// 逐字绘制金线的文字渲染器（progress 0 → 1 可动画）
struct GoldThreadRenderer: TextRenderer, Animatable {
    var progress: Double
    /// 金线出发点（皇冠所在处），相对文字排版区域：x 为宽度的比例，y 为点
    var origin = CGPoint(x: 1, y: -14)

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        for line in layout { ctx.draw(line) }
        guard progress > 0.001 else { return }

        // 每个字的外框
        var boxes: [CGRect] = []
        var width = 0.0
        for line in layout {
            width = max(width, line.typographicBounds.rect.maxX)
            for run in line {
                for slice in run {
                    let r = slice.typographicBounds.rect
                    if r.width > 0.5 { boxes.append(r) }
                }
            }
        }
        guard !boxes.isEmpty else { return }
        let o = CGPoint(x: origin.x * width, y: origin.y)
        let far = boxes.map { hypot($0.midX - o.x, $0.midY - o.y) }.max() ?? 1

        let settled = progress >= 0.999
        var frame = Path()          // 已绕好的金线
        var flying = Path()         // 正在飞行的金线
        for b in boxes {
            let d = hypot(b.midX - o.x, b.midY - o.y) / max(1, far)
            let local = min(1, max(0, (progress - d * 0.55) / 0.45))
            guard local > 0 else { continue }
            let box = RoundedRectangle(cornerRadius: min(4, b.height * 0.25), style: .continuous)
                .path(in: b.insetBy(dx: -1.2, dy: -0.6))
            if settled || local >= 1 {
                frame.addPath(box)
            } else {
                // 前 40%：一缕金线从皇冠飞来；后 60%：绕字一周
                let fly = min(1, local / 0.4)
                if fly < 1 {
                    var curve = Path()
                    let mid = CGPoint(x: (o.x + b.midX) / 2 + (b.midY - o.y) * 0.18, y: min(o.y, b.minY) - 18)
                    curve.move(to: o)
                    curve.addQuadCurve(to: CGPoint(x: b.midX, y: b.minY), control: mid)
                    flying.addPath(curve.trimmedPath(from: max(0, fly - 0.35), to: fly))
                } else {
                    frame.addPath(box.trimmedPath(from: 0, to: (local - 0.4) / 0.6))
                }
            }
        }

        let gold = Moon.gold
        // 柔光层
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 2.2))
            l.stroke(frame, with: .color(gold.opacity(0.55 * min(1, progress * 1.5))), lineWidth: 1.6)
            l.stroke(flying, with: .color(gold.opacity(0.7)), lineWidth: 2)
        }
        // 金线本身：细、带一点光泽渐变
        let shine = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [gold.opacity(0.95), Color.white.opacity(0.9), gold.opacity(0.95)]),
            startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: width, y: 40))
        ctx.stroke(frame, with: shine, lineWidth: 0.6)
        ctx.stroke(flying, with: .color(gold), lineWidth: 0.9)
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
        textRenderer(GoldThreadRenderer(progress: progress))
    }
}
