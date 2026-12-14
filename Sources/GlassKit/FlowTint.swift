import SwiftUI

/// 流动色调（赫拉克利特“万物流变”、老子“上善若水”）：玻璃下面一层慢慢流动的颜色，
/// 透过玻璃看像水在缓缓流。放在 `.glassEffect` 之后的 `.background` 里，玻璃才会盖在它上面。
/// 滚出屏幕、减弱动态效果或低电量时停住；20 帧就够，省电。
/// 列表里一排排的卡片用 `still: true`：每本书一块固定的色调，不动，
/// 否则每张卡片上的玻璃都得跟着每秒重新模糊 20 次，滑动列表会掉帧。
/// 列表滑动时（`flowPausedWhileScrolling()`），会动的那几块也先停住。
struct FlowTint<S: Shape>: View {
    let shape: S
    var seed: String = ""
    var colors: [Color] = FlowTint.calmPalette
    var still = false
    @Environment(\.glassStyle) private var style
    @Environment(\.colorScheme) private var scheme
    @Environment(\.flowPaused) private var paused
    @State private var visible = true

    static var calmPalette: [Color] { [Moon.gold, Color(red: 0.55, green: 0.62, blue: 0.80), Color(red: 0.62, green: 0.74, blue: 0.66)] }
    static var goldPalette: [Color] { [Moon.gold, Color(red: 0.93, green: 0.62, blue: 0.48), Color(red: 0.98, green: 0.84, blue: 0.55)] }

    var body: some View {
        if style.flowOn {
            let phase = Self.phase(seed)
            Group {
                if still || !style.flowMoving {
                    // 不动的版本：没有计时器，玻璃只需模糊一次
                    MeshGradient(width: 3, height: 3, points: Self.points(0, phase), colors: meshColors)
                        .hueRotation(.degrees(sin(phase) * 18))
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !visible || paused)) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        MeshGradient(width: 3, height: 3, points: Self.points(t, phase), colors: meshColors)
                            .hueRotation(.degrees(sin(t * 0.05 + phase) * 18))
                    }
                }
            }
            .clipShape(shape)
            .opacity(scheme == .dark ? 0.42 : 0.5)
            .onScrollVisibilityChange(threshold: 0.05) { visible = $0 }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// 由书名算出的固定相位（每次启动都一样，不用 hashValue）
    private static func phase(_ seed: String) -> Double {
        let h = seed.unicodeScalars.reduce(UInt32(2166136261)) { ($0 ^ $1.value) &* 16777619 }
        return Double(h % 1000) / 1000 * 2 * .pi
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

// MARK: - 滑动时先停住

extension EnvironmentValues {
    /// 外层列表正在滑动：会流动的色调先停在当前这一帧
    @Entry var flowPaused = false
}

private struct FlowPausedWhileScrolling: ViewModifier {
    @State private var scrolling = false

    func body(content: Content) -> some View {
        content
            .onScrollPhaseChange { _, phase in
                let s = phase != .idle
                if s != scrolling { scrolling = s }
            }
            .environment(\.flowPaused, scrolling)
    }
}

extension View {
    /// 放在 ScrollView 上：滑动时让里面的流动色调停住，滑完再继续
    func flowPausedWhileScrolling() -> some View { modifier(FlowPausedWhileScrolling()) }
}
