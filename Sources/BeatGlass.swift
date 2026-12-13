import SwiftUI
import Observation

// MARK: - 按拍驱动的原生 Liquid Glass 节点
//
// 数据驱动的段落动画（SceneEngine）里，圆形节点和方框改用系统原生玻璃：
// - 只在换拍时更新一次视图，由 SwiftUI 动画补间，不再逐帧重建玻璃视图，所以可以默认打开；
// - 每个节点有固定身份（元素 id），换拍时原生地移动、变形，新节点像水滴一样凝结出来；
// - 同一容器里的玻璃彼此靠近时会融合在一起，用融合本身表达“关系”；
// - 系统“降低透明度”打开时退回单遍绘制的仿玻璃；“减弱动态效果”打开时只做淡入淡出。
// 线条、箭头、粒子、文字仍由画布绘制。

/// 一个玻璃节点在某一拍结束时的样子（像素坐标）
struct BeatGlassItem: Identifiable, Equatable {
    enum Shape: Equatable { case circle, rect(corner: Double) }
    let id: String
    let shape: Shape
    let cx: Double, cy: Double
    let w: Double, h: Double
    let color: String
    let opacity: Double
    /// 方框里的文字：放在玻璃上面，避免被玻璃折射
    var label: String = ""
    var labelSize: Double = 13
}

/// 换拍与拖动的通知：画布每帧都在画，但只有拍号变化或手指拖动时才让玻璃层更新
@Observable
final class BeatGlassModel {
    private(set) var beat = -1
    private(set) var dragTick = 0
    @ObservationIgnored private var pending = -1

    /// 画布绘制时调用；拍号没变就什么也不做
    func report(beat b: Int) {
        guard b != pending else { return }
        pending = b
        DispatchQueue.main.async { [weak self] in
            guard let self, self.beat != b else { return }
            self.beat = b
        }
    }

    func dragged() { dragTick &+= 1 }

    /// 画布换成了别的模式（3D、仿玻璃）：下次回来时重新出场
    func reset() {
        pending = -1
        if beat != -1 { DispatchQueue.main.async { [weak self] in self?.beat = -1 } }
    }
}

/// 能提供按拍玻璃节点的动画（目前是 SceneRuntime）
protocol GlassSurface: AnyObject {
    /// 本帧是否由原生玻璃层负责节点（画布据此跳过节点本体、关掉镜头推近）
    var glassActive: Bool { get set }
    /// 系统“减弱动态效果”
    var calmMotion: Bool { get set }
    var glassModel: BeatGlassModel { get }
    func glassItems(beat: Int, size: CGSize) -> [BeatGlassItem]
    /// 第 b 拍里节点移动所用的时间（秒，按 1 倍速）
    func glassMoveDuration(beat: Int) -> Double
}

/// 叠在画布上的原生玻璃层
struct BeatGlassOverlay: View {
    let surface: GlassSurface
    var speed: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns

    var body: some View {
        let model = surface.glassModel
        let beat = model.beat
        let _ = model.dragTick
        GeometryReader { geo in
            let items = beat < 0 ? [] : surface.glassItems(beat: beat, size: geo.size)
            GlassEffectContainer(spacing: 14) {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(items) { item in
                        node(item)
                            .opacity(item.opacity)
                            .position(x: item.cx, y: item.cy)
                    }
                }
            }
        }
        .animation(moveAnimation(beat), value: beat)
        .animation(.interactiveSpring(duration: 0.18), value: model.dragTick)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func moveAnimation(_ beat: Int) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.25) }
        let d = surface.glassMoveDuration(beat: max(0, beat)) / max(0.25, speed)
        // 与画布里线条的补间曲线（smootherstep）大致一致，箭头和玻璃一起到位
        return .timingCurve(0.6, 0, 0.4, 1, duration: min(4, max(0.35, d)))
    }

    @ViewBuilder
    private func node(_ n: BeatGlassItem) -> some View {
        let color = animColor(n.color)
        switch n.shape {
        case .circle:
            Circle()
                .fill(color.opacity(0.10))
                .frame(width: n.w, height: n.h)
                .glassEffect(Glass.regular.tint(color.opacity(0.45)), in: .circle)
                .glassEffectID(n.id, in: ns)
                .glassEffectTransition(.materialize)
        case .rect(let corner):
            RoundedRectangle(cornerRadius: corner)
                .fill(color.opacity(0.06))
                .frame(width: n.w, height: n.h)
                .glassEffect(Glass.regular.tint(color.opacity(0.3)), in: .rect(cornerRadius: corner))
                .glassEffectID(n.id, in: ns)
                .glassEffectTransition(.materialize)
                .overlay {
                    if !n.label.isEmpty {
                        Text(n.label)
                            .font(.system(size: n.labelSize, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 4)
                    }
                }
        }
    }
}
