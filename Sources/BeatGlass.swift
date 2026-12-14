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
    /// 正反合：第 b 拍新出现、由前面两个以上节点（箭头）汇成的“合题”节点
    func synthesis(beat: Int) -> (target: String, sources: [String])?
}

extension GlassSurface {
    func synthesis(beat: Int) -> (target: String, sources: [String])? { nil }
}

/// 叠在画布上的原生玻璃层
struct BeatGlassOverlay: View {
    let surface: GlassSurface
    var speed: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.glassStyle) private var style
    @Namespace private var ns
    /// 正反合：正在“汇合”的那一拍（-1 表示没有）
    @State private var gathering = -1

    var body: some View {
        let model = surface.glassModel
        let beat = model.beat
        let _ = model.dragTick
        GeometryReader { geo in
            let raw = beat < 0 ? [] : surface.glassItems(beat: beat, size: geo.size)
            let (items, gathered) = gather(raw, beat: beat)
            let unions = (style.dialecticOn ? synthesis(items) : [:]).merging(gathered) { _, new in new }
            ZStack(alignment: .topLeading) {
                GlassEffectContainer(spacing: style.spacing(14)) {
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(items) { item in
                            node(item, union: unions[item.id])
                                .position(x: item.cx, y: item.cy)
                        }
                    }
                }
                // 高光单独一层放在玻璃上面（玻璃容器里的叠加层会被玻璃吃掉），和玻璃用同一个动画，始终对齐
                ForEach(items) { item in
                    shine(item)
                        .frame(width: item.w, height: item.h)
                        .position(x: item.cx, y: item.cy)
                        .transition(.opacity)
                }
            }
        }
        .animation(moveAnimation(beat), value: beat)
        .animation(style.animation(0.9), value: gathering)
        .animation(.interactiveSpring(duration: 0.18), value: model.dragTick)
        .onChange(of: beat) { _, b in
            // 合题出现的这一拍：先让来源节点流到一起、融成一滴，再分开，合题从融合处凝结出来
            guard style.dialecticOn, b >= 0, surface.synthesis(beat: b) != nil else { gathering = -1; return }
            gathering = b
            let hold = min(1.6, max(0.8, surface.glassMoveDuration(beat: b) / max(0.25, speed)))
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(hold))
                if gathering == b { gathering = -1 }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func moveAnimation(_ beat: Int) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.25) }
        let d = surface.glassMoveDuration(beat: max(0, beat)) / max(0.25, speed)
        // 流体风格与画布里线条的补间曲线（smootherstep）大致一致，箭头和玻璃一起到位；其他风格见 GlassStyle
        return style.moveAnimation(min(4, max(0.35, d)))
    }

    @ViewBuilder
    private func node(_ n: BeatGlassItem, union: String? = nil) -> some View {
        let color = animColor(n.color)
        // 透明度放进颜色里，不对玻璃视图用 .opacity（那样玻璃会被压平）
        let a = n.opacity
        // 正反合：融成一滴的节点共用一块金色的玻璃（“扬弃”之后的合题）
        let glass = union == nil ? Glass.regular.tint(color.opacity(0.38 * a)) : Glass.regular.tint(Moon.gold.opacity(0.42))
        switch n.shape {
        case .circle:
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.12 * a), color.opacity(0.42 * a)],
                                     center: UnitPoint(x: 0.5, y: 0.62), startRadius: 0, endRadius: n.w * 0.55))
                .frame(width: n.w, height: n.h)
                .glassEffect(glass, in: .circle)
                .background { DropShadow(alpha: a, w: n.w, h: n.h) }
                .glassEffectID(n.id, in: ns)
                .glassEffectUnion(id: union, namespace: ns)
                .glassEffectTransition(style.transition)
        case .rect(let corner):
            RoundedRectangle(cornerRadius: corner)
                .fill(LinearGradient(colors: [Color.white.opacity(0.18 * a), color.opacity(0.22 * a)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: n.w, height: n.h)
                .glassEffect(Glass.regular.tint(color.opacity(0.3 * a)), in: .rect(cornerRadius: corner))
                .glassEffectID(n.id, in: ns)
                .glassEffectTransition(style.transition)
        }
    }
}

extension BeatGlassOverlay {
    /// 汇合阶段：来源节点移到合题的位置（合题本身先不出现），返回调整后的节点和 节点 id → 组 id
    fileprivate func gather(_ items: [BeatGlassItem], beat: Int) -> ([BeatGlassItem], [(String, String)]) {
        guard gathering == beat, beat >= 0, let syn = surface.synthesis(beat: beat),
              let target = items.first(where: { $0.id == syn.target }) else { return (items, []) }
        let sources = Set(syn.sources)
        var out: [BeatGlassItem] = []
        var tags: [(String, String)] = []
        for it in items where it.id != syn.target {
            if sources.contains(it.id), it.shape == .circle {
                out.append(BeatGlassItem(id: it.id, shape: it.shape, cx: target.cx, cy: target.cy, w: it.w, h: it.h,
                                         color: it.color, opacity: it.opacity, label: it.label, labelSize: it.labelSize))
                tags.append((it.id, "syn-" + syn.target))
            } else {
                out.append(it)
            }
        }
        return (out, tags)
    }

    /// 正反合：这一拍里贴在一起（几乎相切或重叠）的圆形节点归为一组，组内融成一块玻璃。
    /// 下一拍它们分开时，组就解散，玻璃被拉断、裂回两滴。返回 节点 id → 组 id。
    fileprivate func synthesis(_ items: [BeatGlassItem]) -> [String: String] {
        let circles = items.filter { $0.shape == .circle && $0.opacity > 0.4 }
        guard circles.count > 1 else { return [:] }
        var parent = Array(circles.indices)
        func root(_ i: Int) -> Int { var i = i; while parent[i] != i { i = parent[i] }; return i }
        for i in circles.indices {
            for j in circles.indices where j > i {
                let a = circles[i], b = circles[j]
                let d = hypot(a.cx - b.cx, a.cy - b.cy)
                if d < (a.w + b.w) / 2 * 1.08 { parent[root(j)] = root(i) }
            }
        }
        var size: [Int: Int] = [:]
        for i in circles.indices { size[root(i), default: 0] += 1 }
        var out: [String: String] = [:]
        for i in circles.indices where size[root(i), default: 0] > 1 {
            out[circles[i].id] = "syn-" + circles[root(i)].id
        }
        return out
    }

    @ViewBuilder
    fileprivate func shine(_ n: BeatGlassItem) -> some View {
        let a = n.opacity
        switch n.shape {
        case .circle:
            OrbShine(alpha: a)
                .tiltSheen(Circle(), strength: 0.7 * a)
        case .rect(let corner):
            RoundedRectangle(cornerRadius: corner)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.85 * a), animColor(n.color).opacity(0.25 * a), Color.white.opacity(0.35 * a)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
    }
}

/// 圆形玻璃上的高光：顶部一抹亮光、右上一个小亮点、边缘一圈反光
private struct OrbShine: View {
    let alpha: Double
    var body: some View {
        GeometryReader { g in
            let r = min(g.size.width, g.size.height) / 2
            ZStack {
                Ellipse()
                    .fill(LinearGradient(colors: [Color.white.opacity(0.8 * alpha), Color.white.opacity(0)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: r * 1.24, height: r * 0.66)
                    .position(x: r, y: r * 0.41)
                Circle()
                    .fill(Color.white.opacity(0.85 * alpha))
                    .frame(width: r * 0.24, height: r * 0.24)
                    .position(x: r * 1.38, y: r * 0.58)
                Circle()
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.9 * alpha), Color.white.opacity(0.1 * alpha), Color.white.opacity(0.5 * alpha)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(0.8, r * 0.07))
            }
            .clipShape(Circle())
        }
        .allowsHitTesting(false)
    }
}

/// 落在玻璃下方的柔和投影
private struct DropShadow: View {
    let alpha: Double
    let w: Double
    let h: Double
    var body: some View {
        Ellipse()
            .fill(RadialGradient(colors: [Color.black.opacity(0.16 * alpha), Color.black.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: w * 0.45))
            .frame(width: w * 0.9, height: h * 0.25)
            .offset(y: h * 0.48)
    }
}
