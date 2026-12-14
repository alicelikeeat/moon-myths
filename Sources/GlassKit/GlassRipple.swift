import SwiftUI

/// 感通涟漪（《易传》“寂然不动，感而遂通”）：点一下画面，从指尖泛起几圈玻璃般的水波；
/// 波纹经过哪个概念，哪个概念就亮一下——一处有感，处处相通
struct GlassRipple: Identifiable {
    let id = UUID()
    let at: CGPoint
    let start: Date
    /// 点按那一刻画面上各个概念的位置
    let points: [CGPoint]
    static let life: Double = 1.7
}

struct GlassRippleLayer: View {
    let ripples: [GlassRipple]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: ripples.isEmpty)) { tl in
            Canvas { ctx, size in
                let reach = max(size.width, size.height) * 0.62
                for r in ripples {
                    let e = tl.date.timeIntervalSince(r.start)
                    guard e >= 0, e < GlassRipple.life else { continue }
                    for k in 0..<3 {
                        let ek = e - Double(k) * 0.17
                        guard ek > 0 else { continue }
                        let p = min(1, ek / 1.35)
                        let rad = 10 + CGFloat(1 - pow(1 - p, 3)) * reach
                        let a = (1 - p) * (k == 0 ? 0.6 : 0.34)
                        let rect = CGRect(x: r.at.x - rad, y: r.at.y - rad, width: rad * 2, height: rad * 2)
                        // 外圈一道暗影、中间亮边、内侧一线金：像玻璃水面的折光
                        ctx.stroke(Path(ellipseIn: rect.insetBy(dx: -2.5, dy: -2.5)),
                                   with: .color(.black.opacity(a * (scheme == .dark ? 0.25 : 0.12))), lineWidth: 2)
                        ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(a)), lineWidth: 2.4 * (1 - p) + 0.6)
                        ctx.stroke(Path(ellipseIn: rect.insetBy(dx: 3, dy: 3)), with: .color(Moon.gold.opacity(a * 0.5)), lineWidth: 1)
                        // 波纹经过的概念亮一下
                        if k == 0 {
                            for q in r.points {
                                let d = hypot(q.x - r.at.x, q.y - r.at.y)
                                let near = max(0, 1 - abs(d - rad) / 22)
                                guard near > 0 else { continue }
                                let g = near * (1 - p)
                                ctx.fill(Path(ellipseIn: CGRect(x: q.x - 30, y: q.y - 30, width: 60, height: 60)),
                                         with: .radialGradient(Gradient(colors: [Moon.gold.opacity(0.45 * g), .clear]),
                                                               center: q, startRadius: 0, endRadius: 30))
                            }
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
