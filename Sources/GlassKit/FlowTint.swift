import SwiftUI

/// 流动色调（赫拉克利特“万物流变”、老子“上善若水”）：玻璃下面一层慢慢流动的颜色，
/// 透过玻璃看像水在缓缓流。放在 `.glassEffect` 之后的 `.background` 里，玻璃才会盖在它上面。
/// 滚出屏幕、减弱动态效果或低电量时停住；20 帧就够，省电。
struct FlowTint<S: Shape>: View {
    let shape: S
    var seed: String = ""
    var colors: [Color] = FlowTint.calmPalette
    @Environment(\.glassStyle) private var style
    @Environment(\.colorScheme) private var scheme
    @State private var visible = true

    static var calmPalette: [Color] { [Moon.gold, Color(red: 0.55, green: 0.62, blue: 0.80), Color(red: 0.62, green: 0.74, blue: 0.66)] }
    static var goldPalette: [Color] { [Moon.gold, Color(red: 0.93, green: 0.62, blue: 0.48), Color(red: 0.98, green: 0.84, blue: 0.55)] }

    var body: some View {
        if style.flowOn {
            let phase = Double(abs(seed.hashValue % 1000)) / 1000 * 2 * .pi
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !(style.flowMoving && visible))) { ctx in
                let t = style.flowMoving ? ctx.date.timeIntervalSinceReferenceDate : 0
                MeshGradient(width: 3, height: 3, points: Self.points(t, phase), colors: meshColors)
                    .hueRotation(.degrees(sin(t * 0.05 + phase) * 18))
            }
            .clipShape(shape)
            .opacity(scheme == .dark ? 0.42 : 0.5)
            .onScrollVisibilityChange(threshold: 0.05) { visible = $0 }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var meshColors: [Color] {
        let c = colors.isEmpty ? Self.calmPalette : colors
        let clear = Color.clear
        return [c[0 % c.count], clear, c[1 % c.count],
                clear, c[2 % c.count].opacity(0.8), clear,
                c[1 % c.count], clear, c[0 % c.count]]
    }

    private static func points(_ t: Double, _ p: Double) -> [SIMD2<Float>] {
        func w(_ a: Double, _ f: Double) -> Float { Float(sin(t * f + p + a) * 0.2) }
        return [[0, 0], [0.5 + w(0, 0.31), 0], [1, 0],
                [0, 0.5 + w(1, 0.27)], [0.5 + w(2, 0.23), 0.5 + w(3, 0.29)], [1, 0.5 + w(4, 0.33)],
                [0, 1], [0.5 + w(5, 0.25), 1], [1, 1]]
    }
}
