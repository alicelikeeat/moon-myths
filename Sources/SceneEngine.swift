import SwiftUI
import Observation

// MARK: - 段落动画：通用引擎 + JSON 剧本
//
// 剧本放在仓库 anims/<全文 id>.json，和全文一样按需下载，增加动画不需要发新版。
// 一个剧本 = 若干元素 + 若干节拍。元素在第 `at` 拍出现，节拍里可以移动、改色、改字、隐藏。

struct AnimDoc: Codable {
    let id: String
    let scenes: [AnimScene]
    var scores: [Int]? = nil      // 每段的评分（宗教经典没有）
    var basic: Bool? = nil        // 其余段落是否在手机上生成普通动画
}

struct AnimScene: Codable, Identifiable, Hashable {
    var id: String { anchor }
    let anchor: String            // 段落里的一小段原文，用来定位
    let title: String
    let caption: String?
    let elements: [AnimElement]
    let beats: [AnimBeat]
    var tier: String? = nil       // "core" 精讲；"plus" 进阶（按句式自动成图）；"basic" 普通
    var score: Int? = nil         // 段落评分 0–100（书内百分位）
    var geo: Bool? = nil          // 几何作图：坐标放在居中的正方形里，保证圆是圆、等长是等长
    // 至高级段落：形式化公式（随节拍逐段点亮）、数学分析、符号读法
    var formula: String? = nil
    var steps: [FormulaStep]? = nil
    var analysis: String? = nil
    var symbols: [String: String]? = nil
    var supreme: Bool { tier == "supreme" }

    var isCore: Bool { tier == nil || tier == "core" || tier == "supreme" }
    var isPlus: Bool { tier == "plus" }
    var hasEffects: Bool { tier != "basic" }

    static func == (a: AnimScene, b: AnimScene) -> Bool { a.anchor == b.anchor }
    func hash(into h: inout Hasher) { h.combine(anchor) }
}

struct AnimElement: Codable {
    let id: String
    let kind: String              // node box ring text arrow particles bar；几何：seg circle poly ngon
    var x: Double? = nil, y: Double? = nil        // 0…1（相对舞台）
    var r: Double? = nil                          // 点
    var w: Double? = nil, h: Double? = nil        // 0…1（相对舞台）
    var color: String? = nil
    var label: String? = nil
    var size: Double? = nil
    var from: String? = nil, to: String? = nil    // 箭头两端
    var dash: Bool? = nil
    var n: Int? = nil                             // 粒子数
    var at: Int? = nil                            // 第几拍出现（默认 0）
    var flow: Bool? = nil                         // 箭头上流动的光点（精讲默认开启）
    var orbit: String? = nil                      // 绕某个元素旋转
    var or: Double? = nil                         // 环绕半径（点）
    var speed: Double? = nil                      // 环绕角速度
    var font: String? = nil                       // "serif"：经文用衬线字体
    var pts: [String]? = nil                      // poly：顶点（元素 id）
}

struct AnimPatch: Codable {
    var x: Double? = nil, y: Double? = nil, r: Double? = nil, w: Double? = nil, h: Double? = nil
    var color: String? = nil
    var label: String? = nil
    var opacity: Double? = nil
}

struct AnimBeat: Codable {
    var dur: Double? = nil
    let headline: String
    var set: [String: AnimPatch]? = nil
    var hide: [String]? = nil
    var pulse: [String]? = nil
    var f: Int? = nil             // 这一拍点亮公式的第几段（默认按节拍顺序）
}

/// 一个元素在某一拍结束时的状态
private struct ElState {
    var x = 0.5, y = 0.5, r = 14.0, w = 0.3, h = 0.12
    var color = "silver"
    var label = ""
    var opacity = 0.0
}

func animColor(_ name: String) -> Color {
    switch name {
    case "gold": return Moon.gold
    case "violet": return Moon.violet
    case "dim": return Moon.dim
    case "primary": return Color.primary
    case "red": return Color.red.opacity(0.8)
    case "green": return Color.green.opacity(0.8)
    case "blue": return Color.blue.opacity(0.8)
    default: return Moon.silver
    }
}

/// 带一点回弹的缓出（0→1，中途略微超过 1）
func backOut(_ x: Double) -> Double {
    let c1 = 1.70158, c3 = c1 + 1
    let u = min(1, max(0, x)) - 1
    return 1 + c3 * u * u * u + c1 * u * u
}

/// 预先算好每一拍的状态，绘制时只做插值
final class SceneRuntime: DragSurface, GlassSurface {
    /// 用户拖动过的元素：位移（像素）
    private var offsets: [String: CGSize] = [:]
    /// 这一帧可拖动元素的位置
    private var hits: [(String, Double, Double, Double)] = []
    var hasDrag: Bool { !offsets.isEmpty }
    func hit(_ p: CGPoint) -> String? {
        var best: (String, Double)?
        for (id, x, y, r) in hits {
            let d = hypot(x - p.x, y - p.y)
            if d < max(24, r + 10) && d < (best?.1 ?? .infinity) { best = (id, d) }
        }
        return best?.0
    }
    func drag(_ id: String, by d: CGSize) {
        let o = offsets[id] ?? .zero
        offsets[id] = CGSize(width: o.width + d.width, height: o.height + d.height)
        if glassActive { glassModel.dragged() }
    }
    func resetDrag() {
        offsets.removeAll()
        if glassActive { glassModel.dragged() }
    }

    // 原生玻璃层（BeatGlass.swift）
    var glassActive = false
    var calmMotion = false
    let glassModel = BeatGlassModel()
    /// 交给原生玻璃的元素：不绕转的圆形节点（半径够大）、方框、柱
    private let glassIds: Set<String>

    let scene: AnimScene
    private let order: [String]
    private let kinds: [String: AnimElement]
    private let states: [[String: ElState]]      // states[b] = 第 b 拍结束时
    private let initial: [String: ElState]
    let durations: [Double]
    private var activeSets: [Set<String>] = []

    init(_ scene: AnimScene) {
        self.scene = scene
        order = scene.elements.map(\.id)
        var k: [String: AnimElement] = [:]
        for e in scene.elements { k[e.id] = e }
        kinds = k
        glassIds = Set(scene.elements.filter { e in
            guard e.orbit == nil else { return false }
            switch e.kind {
            case "node": return (e.r ?? 14) >= 4.5
            case "box", "bar": return true
            default: return false
            }
        }.map(\.id))
        durations = scene.beats.map { min(9, max(5, $0.dur ?? 6.5)) }

        var cur: [String: ElState] = [:]
        for e in scene.elements {
            var s = ElState()
            s.x = e.x ?? 0.5; s.y = e.y ?? 0.5; s.r = e.r ?? 14
            s.w = e.w ?? 0.3; s.h = e.h ?? 0.12
            s.color = e.color ?? "silver"; s.label = e.label ?? ""
            s.opacity = 0
            cur[e.id] = s
        }
        initial = cur
        var all: [[String: ElState]] = []
        for (b, beat) in scene.beats.enumerated() {
            for e in scene.elements where (e.at ?? 0) == b { cur[e.id]?.opacity = 1 }
            for (id, p) in beat.set ?? [:] {
                guard var s = cur[id] else { continue }
                if let v = p.x { s.x = v }
                if let v = p.y { s.y = v }
                if let v = p.r { s.r = v }
                if let v = p.w { s.w = v }
                if let v = p.h { s.h = v }
                if let v = p.color { s.color = v }
                if let v = p.label { s.label = v }
                if let v = p.opacity { s.opacity = v }
                cur[id] = s
            }
            for id in beat.hide ?? [] { cur[id]?.opacity = 0 }
            all.append(cur)
        }
        states = all
        activeSets = scene.beats.enumerated().map { b, beat in
            var a = Set(beat.pulse ?? [])
            for e in scene.elements where (e.at ?? 0) == b && e.kind != "arrow" && e.kind != "text" { a.insert(e.id) }
            for id in (beat.set ?? [:]).keys { a.insert(id) }
            // 只有一部分元素是主角时才聚焦；全体出场的一拍不推镜头
            return a.count * 3 > scene.elements.count * 2 ? [] : a
        }
    }

    func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        guard !scene.beats.isEmpty else { return }
        let W = Double(size.width), H = Double(size.height)
        let (b, p) = beats(t, durations)
        if glassActive { glassModel.report(beat: b) }
        let native = glassActive
        let k = smooth(min(1, p / 0.45))
        let from = b == 0 ? initial : states[b - 1]
        let to = states[b]
        let pulse: Set<String> = calmMotion ? [] : Set(scene.beats[b].pulse ?? [])
        let geo = scene.geo ?? false
        // 至高：镜头推近这一拍的主角（新出现、被强调、被改动的元素），其余元素退到景深里
        let sup = scene.supreme
        let actives = sup ? activeSets[b] : []
        // 节点交给原生玻璃时不推镜头（玻璃层按拍更新，跟不上逐帧的推近）；减弱动态效果时也不推
        let zf = sup && !actives.isEmpty && !native && !calmMotion ? smooth(min(1, p / 0.5)) * (1 - smooth(max(0, (p - 0.86) / 0.14))) : 0
        let zoom = 1 + 0.10 * zf
        let focus: (Double, Double) = {
            guard sup, !actives.isEmpty else { return (0.5, 0.5) }
            let pts = actives.compactMap { to[$0] }.filter { $0.opacity > 0.05 }
            guard !pts.isEmpty else { return (0.5, 0.5) }
            let fx = pts.map(\.x).reduce(0, +) / Double(pts.count), fy = pts.map(\.y).reduce(0, +) / Double(pts.count)
            return (min(0.68, max(0.32, fx)), min(0.66, max(0.34, fy)))
        }()
        let S = min(W - 40, H - 110), gx = (W - S) / 2, gy = 48 + (H - 110 - S) / 2

        func mix(_ id: String) -> ElState? {
            guard let a = from[id], let c = to[id] else { return nil }
            var s = c
            s.x = lerp(a.x, c.x, k); s.y = lerp(a.y, c.y, k); s.r = lerp(a.r, c.r, k)
            s.w = lerp(a.w, c.w, k); s.h = lerp(a.h, c.h, k)
            s.opacity = lerp(a.opacity, c.opacity, k)
            s.color = k < 0.5 ? a.color : c.color
            s.label = k < 0.5 && a.opacity > 0 ? a.label : c.label
            if pulse.contains(id) && !(native && glassIds.contains(id)) { s.r *= 1 + 0.09 * sin(t * 3.2) }
            if geo { s.x = (gx + s.x * S) / W; s.y = (gy + s.y * S) / H }
            if let o = offsets[id] { s.x += o.width / W; s.y += o.height / H }
            if let e = kinds[id], let o = e.orbit, let a = from[o], let c = to[o] {
                let cx = lerp(a.x, c.x, k), cy = lerp(a.y, c.y, k)
                let ang = t * (e.speed ?? 0.6) + Double(id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 7)
                let rad = e.or ?? 60
                s.x = cx + cos(ang) * rad / W
                s.y = cy + sin(ang) * rad * 0.8 / H
            }
            if sup {
                // 新出现的节点带一点回弹地“弹出来”
                if a.opacity < 0.05 && c.opacity > 0.9 && !native && !calmMotion { s.r *= 0.35 + 0.65 * backOut(k) }
                // 景深：不是主角的元素淡一些
                if zf > 0, !actives.contains(id), kinds[id]?.kind != "arrow" { s.opacity *= 1 - 0.38 * zf }
                // 镜头推近
                s.x = focus.0 + (s.x - focus.0) * zoom; s.y = focus.1 + (s.y - focus.1) * zoom
                s.r *= zoom; s.w *= zoom; s.h *= zoom
            }
            return s
        }

        // 精讲：背景缓慢漂浮的微粒
        if scene.isCore {
            for i in 0..<18 {
                let q = Double(i)
                let x = fract(hash01(q) + t * 0.004 * (1 + hash01(q + 5))) * W
                let y = fract(hash01(q + 11) - t * 0.006 * (1 + hash01(q + 2))) * H
                blob(&ctx, x, y, 1.2 + hash01(q + 7) * 1.4, Moon.gold.opacity(0.10 + 0.08 * sin(t + q)))
            }
        }

        hits.removeAll(keepingCapacity: true)
        // 先画箭头、粒子，再画节点和文字
        for id in order {
            guard let e = kinds[id], let s = mix(id), s.opacity > 0.02 else { continue }
            switch e.kind {
            case "arrow":
                guard let f = e.from, let g = e.to, let a = mix(f), let c = mix(g) else { continue }
                drawArrow(&ctx, a, c, kinds[f]?.kind, kinds[g]?.kind, s, e, W, H, t)
            case "seg":
                guard let f = e.from, let g = e.to, let a = mix(f), let c = mix(g) else { continue }
                let ax = a.x * W, ay = a.y * H, cx = c.x * W, cy = c.y * H
                let grow = s.opacity
                let col = animColor(s.color).opacity(0.9 * min(1, a.opacity + 0.3, c.opacity + 0.3))
                let glow = pulse.contains(id) ? 1.6 + 0.8 * sin(t * 3.2) : 0
                if glow > 0 { line(&ctx, ax, ay, cx, cy, col.opacity(0.25), (e.size ?? 2.2) + 5 + glow * 2) }
                line(&ctx, ax, ay, ax + (cx - ax) * grow, ay + (cy - ay) * grow, col, e.size ?? 2.2, dash: (e.dash ?? false) ? [6, 5] : [])
                if !s.label.isEmpty && grow > 0.6 {
                    let len = max(1, hypot(cx - ax, cy - ay))
                    label(&ctx, s.label, (ax + cx) / 2 + (cy - ay) / len * 14, (ay + cy) / 2 - (cx - ax) / len * 14, col, size: 11)
                }
            case "circle":
                // 圆规：以 from 为心、过 to 点，按出现进度画出圆弧
                guard let f = e.from, let g = e.to, let a = mix(f), let c = mix(g) else { continue }
                let ax = a.x * W, ay = a.y * H, cx = c.x * W, cy = c.y * H
                let rad = hypot(cx - ax, cy - ay), a0 = atan2(cy - ay, cx - ax)
                let sweep = 2 * Double.pi * s.opacity
                var p = Path()
                p.addArc(center: CGPoint(x: ax, y: ay), radius: rad, startAngle: .radians(a0), endAngle: .radians(a0 + sweep), clockwise: false)
                let col = animColor(s.color).opacity(0.75)
                strokePath(&ctx, p, col, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: (e.dash ?? false) ? [6, 5] : []))
                if s.opacity < 0.98 && s.opacity > 0.02 {
                    // 圆规的笔尖
                    blob(&ctx, ax + cos(a0 + sweep) * rad, ay + sin(a0 + sweep) * rad, 3.2, Moon.gold)
                    line(&ctx, ax, ay, ax + cos(a0 + sweep) * rad, ay + sin(a0 + sweep) * rad, Moon.gold.opacity(0.35), 1)
                }
            case "poly":
                let ps = (e.pts ?? []).compactMap { mix($0) }
                guard ps.count >= 3 else { continue }
                var p = Path()
                p.move(to: CGPoint(x: ps[0].x * W, y: ps[0].y * H))
                for q in ps.dropFirst() { p.addLine(to: CGPoint(x: q.x * W, y: q.y * H)) }
                p.closeSubpath()
                let col = animColor(s.color)
                let boost = pulse.contains(id) ? 0.14 + 0.1 * sin(t * 3.2) : 0
                fillPath(&ctx, p, col.opacity((0.22 + boost) * s.opacity))
                strokePath(&ctx, p, col.opacity(0.7 * s.opacity), lineWidth: 1.4)
                if !s.label.isEmpty {
                    let mx = ps.map(\.x).reduce(0, +) / Double(ps.count) * W, my = ps.map(\.y).reduce(0, +) / Double(ps.count) * H
                    label(&ctx, s.label, mx, my, Color.primary.opacity(0.9 * s.opacity), size: e.size ?? 13)
                }
            case "ngon":
                // 正 n 边形，内接于以 (x, y) 为心、半径 r（几何坐标里是正方形边长的比例）的圆
                let n = max(3, e.n ?? 6)
                let rad = geo ? s.w * S : s.r
                var p = Path()
                for i in 0...n {
                    let ang = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(n)
                    let pt = CGPoint(x: s.x * W + cos(ang) * rad, y: s.y * H + sin(ang) * rad)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                let col = animColor(s.color)
                let boost = pulse.contains(id) ? 0.12 + 0.08 * sin(t * 3.2) : 0
                fillPath(&ctx, p, col.opacity((0.16 + boost) * s.opacity))
                strokePath(&ctx, p, col.opacity(0.85 * s.opacity), lineWidth: 1.5)
                if !s.label.isEmpty { label(&ctx, s.label, s.x * W, s.y * H + rad + 16, col.opacity(s.opacity), size: e.size ?? 12) }
            case "particles":
                let n = e.n ?? 30
                for i in 0..<n {
                    let q = Double(i)
                    let ang = q * 2.399 + t * 0.35
                    let rad = s.r * (0.25 + 0.75 * fract(q * 0.618 + t * 0.05))
                    blob(&ctx, s.x * W + cos(ang) * rad, s.y * H + sin(ang) * rad * 0.8, 2.4,
                         animColor(s.color).opacity(0.75 * s.opacity))
                }
                if !s.label.isEmpty { label(&ctx, s.label, s.x * W, s.y * H + s.r + 14, Moon.dim.opacity(s.opacity), size: 11) }
            default: break
            }
        }
        for id in order {
            guard let e = kinds[id], let s = mix(id), s.opacity > 0.02 else { continue }
            let col = animColor(s.color).opacity(s.opacity)
            let x = s.x * W, y = s.y * H
            if s.opacity > 0.3 && ["node", "box", "ring", "text"].contains(e.kind) && (e.kind != "node" || s.r >= 1) {
                hits.append((id, x, y, e.kind == "box" ? min(s.w * W, s.h * H) / 2 : s.r))
            }
            if scene.hasEffects && pulse.contains(id) && !["text", "arrow", "seg", "circle", "poly", "ngon"].contains(e.kind) {
                // 精讲：重点处扩散的光晕
                for j in 0..<2 {
                    let f = fract(t * 0.45 + Double(j) * 0.5)
                    let base = e.kind == "box" ? max(s.w * W, s.h * H) / 2 : s.r
                    ring(&ctx, x, y, base * (1.1 + f * 0.9), animColor(s.color).opacity(0.45 * (1 - f) * s.opacity), 1.5)
                }
            }
            switch e.kind {
            case "node":
                if !(native && glassIds.contains(id)) { dot(&ctx, x, y, s.r, col) }
                if !s.label.isEmpty { label(&ctx, s.label, x, y + s.r + 13, Color.primary.opacity(0.85 * s.opacity), size: e.size ?? 12) }
            case "box":
                let bw = s.w * W, bh = s.h * H
                // 玻璃层在画布下面：方框本体由玻璃画，字仍由画布画在玻璃上面，保持清晰
                if !(native && glassIds.contains(id)) { box(&ctx, x - bw / 2, y - bh / 2, bw, bh, col) }
                if !s.label.isEmpty { label(&ctx, s.label, x, y, Color.primary.opacity(s.opacity), size: e.size ?? 13) }
            case "bar":
                let bw = s.w * W, bh = max(1, s.h * H)
                if !(native && glassIds.contains(id)) { box(&ctx, x - bw / 2, y - bh, bw, bh, col) }
                if !s.label.isEmpty { label(&ctx, s.label, x, y + 14, Color.primary.opacity(0.8 * s.opacity), size: e.size ?? 11) }
            case "ring":
                ring(&ctx, x, y, s.r, col, 1.6, dash: (e.dash ?? false) ? [5, 5] : [])
                if !s.label.isEmpty { label(&ctx, s.label, x, y - s.r - 12, col, size: e.size ?? 12) }
            case "text":
                label(&ctx, s.label, x, y, animColor(s.color == "silver" ? "primary" : s.color).opacity(s.opacity), size: e.size ?? 13,
                      serif: e.font == "serif")
            default: break
            }
        }
        headline(&ctx, scene.beats[b].headline, size)
        if let c = scene.caption { caption(&ctx, c, size) }
    }

    func glassMoveDuration(beat b: Int) -> Double {
        durations.indices.contains(b) ? durations[b] * 0.45 : 1
    }

    /// 正反合：第 b 拍新出现、有两条以上箭头从更早的玻璃节点指向它的节点（如“思维无内容则空，直观无概念则盲”里的知识）
    func synthesis(beat b: Int) -> (target: String, sources: [String])? {
        guard b > 0 else { return nil }
        for e in scene.elements where glassIds.contains(e.id) && (e.at ?? 0) == b {
            let sources = scene.elements.compactMap { a -> String? in
                guard a.kind == "arrow", a.to == e.id, let f = a.from, glassIds.contains(f),
                      let src = scene.elements.first(where: { $0.id == f }), (src.at ?? 0) < b else { return nil }
                return f
            }
            if Set(sources).count >= 2 { return (e.id, Array(Set(sources))) }
        }
        return nil
    }

    /// 第 b 拍结束时，交给原生玻璃的节点（与画布同一套坐标换算）
    func glassItems(beat b: Int, size: CGSize) -> [BeatGlassItem] {
        guard states.indices.contains(b), size.width > 1, size.height > 1 else { return [] }
        let W = Double(size.width), H = Double(size.height)
        let st = states[b]
        let geo = scene.geo ?? false
        let S = min(W - 40, H - 110), gx = (W - S) / 2, gy = 48 + (H - 110 - S) / 2
        // 至高：这一拍的主角保持明亮，其余节点退后（代替逐帧的镜头推近）
        let actives = scene.supreme ? activeSets[b] : []
        var out: [BeatGlassItem] = []
        for id in order where glassIds.contains(id) {
            guard let e = kinds[id], var s = st[id], s.opacity > 0.02 else { continue }
            if geo { s.x = (gx + s.x * S) / W; s.y = (gy + s.y * S) / H }
            if let o = offsets[id] { s.x += o.width / W; s.y += o.height / H }
            var op = min(1, s.opacity)
            if !actives.isEmpty && !actives.contains(id) { op *= 0.62 }
            let x = s.x * W, y = s.y * H
            switch e.kind {
            case "node":
                out.append(BeatGlassItem(id: id, shape: .circle, cx: x, cy: y, w: s.r * 2, h: s.r * 2, color: s.color, opacity: op))
            case "box":
                let bw = max(1, s.w * W), bh = max(1, s.h * H)
                out.append(BeatGlassItem(id: id, shape: .rect(corner: min(12, bh / 2)), cx: x, cy: y, w: bw, h: bh,
                                         color: s.color, opacity: op, label: s.label, labelSize: e.size ?? 13))
            case "bar":
                let bw = max(1, s.w * W), bh = max(1, s.h * H)
                out.append(BeatGlassItem(id: id, shape: .rect(corner: min(12, bh / 2)), cx: x, cy: y - bh / 2, w: bw, h: bh,
                                         color: s.color, opacity: op))
            default: break
            }
        }
        return out
    }

    private func extent(_ s: ElState, _ kind: String?, _ W: Double, _ H: Double, _ dx: Double, _ dy: Double) -> Double {
        switch kind {
        case "box":
            // 从中心沿方向到矩形边缘的距离
            let hw = s.w * W / 2, hh = s.h * H / 2
            let len = max(0.001, hypot(dx, dy))
            let tx = abs(dx) > 0.001 ? hw / abs(dx / len) : .infinity
            let ty = abs(dy) > 0.001 ? hh / abs(dy / len) : .infinity
            return min(tx, ty) + 4
        case "ring": return s.r + 4
        case "text": return 16
        default: return s.r + 5
        }
    }

    private func drawArrow(_ ctx: inout GraphicsContext, _ a: ElState, _ c: ElState, _ ka: String?, _ kc: String?,
                           _ s: ElState, _ e: AnimElement, _ W: Double, _ H: Double, _ t: Double) {
        let ax = a.x * W, ay = a.y * H, cx = c.x * W, cy = c.y * H
        let dx = cx - ax, dy = cy - ay
        let len = hypot(dx, dy)
        guard len > 1 else { return }
        let ux = dx / len, uy = dy / len
        let s0 = extent(a, ka, W, H, dx, dy), s1 = extent(c, kc, W, H, -dx, -dy)
        let x0 = ax + ux * s0, y0 = ay + uy * s0
        let full = max(0, len - s0 - s1)
        let grow = s.opacity                    // 出现时从头长出来
        let x1 = x0 + ux * full * grow, y1 = y0 + uy * full * grow
        let col = animColor(s.color).opacity(0.85 * min(1, a.opacity, c.opacity))
        line(&ctx, x0, y0, x1, y1, col, 2, dash: (e.dash ?? false) ? [5, 4] : [])
        if grow > 0.9 && (e.flow ?? scene.hasEffects) && full > 30 {
            // 精讲：沿箭头流动的光点
            for j in 0..<3 {
                let f = fract(t * 0.35 + Double(j) / 3)
                blob(&ctx, x0 + ux * full * f, y0 + uy * full * f, 2.6, col.opacity(sin(f * .pi)))
            }
        }
        if scene.supreme && grow > 0.02 && grow < 0.97 {
            // 至高：箭头像笔画一样写出来，笔尖带一点金光
            blob(&ctx, x1, y1, 5, Moon.gold.opacity(0.25))
            blob(&ctx, x1, y1, 2.4, Moon.gold.opacity(0.9))
        }
        if grow > 0.9 {
            let hx = -ux * 9, hy = -uy * 9
            line(&ctx, x1, y1, x1 + hx * 0.87 - hy * 0.5, y1 + hy * 0.87 + hx * 0.5, col, 2)
            line(&ctx, x1, y1, x1 + hx * 0.87 + hy * 0.5, y1 + hy * 0.87 - hx * 0.5, col, 2)
        }
        if !s.label.isEmpty && grow > 0.6 {
            label(&ctx, s.label, (x0 + x1) / 2 - uy * 14, (y0 + y1) / 2 + ux * 14, col, size: e.size ?? 11)
        }
    }
}

// MARK: - 下载与缓存

@Observable
@MainActor
final class AnimStore {
    static let shared = AnimStore()
    private(set) var docs: [String: AnimDoc] = [:]
    private var fetched: Set<String> = []

    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("anims", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private func file(_ id: String) -> URL { dir.appendingPathComponent("\(id).json") }

    /// 先读缓存，再联网更新（每次启动每本书最多联网一次）
    func load(_ id: String) async -> AnimDoc? {
        if docs[id] == nil,
           let src = FileManager.default.fileExists(atPath: file(id).path) ? file(id) : TextStore.bundled("anims", id),
           let data = try? Data(contentsOf: src),
           let doc = try? JSONDecoder().decode(AnimDoc.self, from: data) {
            docs[id] = doc
        }
        if !fetched.contains(id) {
            // 用独立任务下载：阅读页刷新导致的任务取消不会让这次下载失败
            let result = await Task.detached { await Mirror.shared.fetch("anims/\(id).json") }.value
            if let res = result, res.1 == 200,
               let doc = try? JSONDecoder().decode(AnimDoc.self, from: res.0) {
                try? res.0.write(to: file(id), options: .atomic)
                docs[id] = doc
                fetched.insert(id)          // 只有成功才记下，失败了下次打开还会再试
            }
        }
        return docs[id]
    }

    /// 强制联网再取一次（发现缓存与目录不一致时用）
    func reload(_ id: String) async -> AnimDoc? {
        fetched.remove(id)
        return await load(id)
    }
}

// MARK: - 播放界面

struct ParagraphAnimSheet: View {
    let scene: AnimScene
    let text: String
    var lang: String = "en"
    var textId: String?
    @State private var clock = PlaybackClock()
    @State private var runtime: SceneRuntime
    @State private var gloss = GlossEngine()
    @State private var translateReq: TranslateRequest?
    @State private var eudicMissing = false
    @State private var shown: AnimScene
    @State private var busy = false
    @State private var keyGloss: (glosses: [KeyGloss], source: String)?
    @State private var concepts: (doc: ConceptDoc, here: [String], fp: String)?
    @AppStorage("animLang") private var animLang = "zh"
    @Environment(\.dismiss) private var dismiss
    private static let scrollBottom = ProcessInfo.processInfo.arguments.contains("-scrollBottom")

    init(scene: AnimScene, text: String, lang: String = "en", textId: String? = nil) {
        self.scene = scene
        self.text = text
        self.lang = lang
        self.textId = textId
        _runtime = State(initialValue: SceneRuntime(scene))
        _shown = State(initialValue: scene)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top) {
                            Text(shown.title)
                                .font(.system(size: 24, weight: .semibold, design: .serif))
                                .foregroundStyle(Color.primary)
                            Spacer(minLength: 8)
                            AnimLangMenu(busy: busy)
                        }
                        Stage(height: 380) {
                            LiveCanvas(clock: clock, surface: runtime, tier: shown.supreme ? .supreme : (shown.hasEffects ? .refined : .pro)) { ctx, size, t in
                                runtime.draw(&ctx, size, t)
                            }
                        }
                        .playbackControls(clock)
                        // 字会动：关键字随节拍从原文里浮起，下面是集注字义
                        if let k = keyGloss {
                            KeyCharsCard(text: text, glosses: k.glosses, source: k.source,
                                         clock: clock, durations: runtime.durations)
                        }
                        if shown.formula != nil || shown.analysis != nil {
                            ParagraphMathPanel(scene: shown, clock: clock, durations: runtime.durations,
                                               onTranslate: { translateReq = TranslateRequest(text: $0, docLang: "zh") },
                                               onEudic: eudic)
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            // 原文可选中：长按选词、拖动选长句，菜单里有翻译、欧路词典
                            SelectableText(text: text, size: 15, opacity: 0.75, lineSpacing: 5,
                                           onTranslate: { sel in translateReq = TranslateRequest(text: sel, docLang: lang,
                                                                                                 context: sel.count < 30 ? text : nil) },
                                           onEudic: eudic)
                            Button {
                                translateReq = TranslateRequest(text: text, docLang: lang)
                            } label: {
                                Label("翻译整段", systemImage: "character.bubble").font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.glass)
                            .accessibilityIdentifier("anim.translate")
                        }
                        .padding(14)
                        .padding(.top, shown.supreme ? 12 : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                        .overlay(alignment: .topTrailing) {
                            if shown.supreme { SupremeCrown().padding(6) }
                        }
                        // 概念星图：这一章的概念点亮、连线，读过的章累积下来
                        if let c = concepts {
                            ConceptMapCard(doc: c.doc, here: c.here, fp: c.fp)
                        }
                    }
                    .padding(20)
                }
                // 截图用：`-scrollBottom` 打开时停在最下面（看星图）
                .defaultScrollAnchor(Self.scrollBottom ? .bottom : nil, for: .initialOffset)
                .defaultScrollAnchor(Self.scrollBottom ? .bottom : nil, for: .sizeChanges)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
        }
        .sheet(item: $translateReq) { r in TranslatePanel(req: r, engine: gloss) }
        .task {
            keyGloss = await KeyGlossStore.shared.item(text: text)
            concepts = await ConceptStore.shared.lookup(text: text, textId: textId, lang: lang)
        }
        .task(id: animLang) {
            let target = AnimLang(rawValue: animLang) ?? .zh
            busy = target != .zh
            let tr = await AnimTranslator.shared.translate(scene, to: target) ?? scene
            // 切换太快时，旧语言的结果可能晚到：只采用当前选中的语言
            guard !Task.isCancelled, target == (AnimLang(rawValue: animLang) ?? .zh) else { return }
            busy = false
            if tr.title != shown.title || tr.beats.first?.headline != shown.beats.first?.headline {
                shown = tr
                runtime = SceneRuntime(tr)
            }
        }
        .alert("没有找到欧路词典", isPresented: $eudicMissing) { Button("好") {} } message: { Text("请先在 App Store 安装“欧路词典”，再从这里查词。") }
    }

    private func eudic(_ s: String) { DictPiP.shared.show(s) }
}

// MARK: - 截图用：直接打开某一段的动画（`-openScene <全文 id> <段号>`）

struct SceneLaunchView: View {
    let textId: String
    let index: Int
    @State private var scene: AnimScene?
    @State private var text = ""

    var body: some View {
        Group {
            if let scene {
                ParagraphAnimSheet(scene: scene, text: text, lang: String(textId.split(separator: "-").last ?? "en"), textId: textId)
            } else {
                ProgressView()
            }
        }
        .task {
            guard let d = await AnimStore.shared.load(textId), d.scenes.indices.contains(index) else { return }
            let s = d.scenes[index]
            // 和阅读页一样传整段原文（字义按整段的指纹查）；找不到就退回动画里存的开头
            var doc = TextStore.readDoc(textId)
            if doc == nil {
                await TextStore.shared.download(textId)
                doc = TextStore.readDoc(textId)
            }
            func squash(_ x: String) -> String { x.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression) }
            let needle = squash(s.anchor)
            text = doc?.sections.flatMap(\.paragraphs).first { squash($0).contains(needle) } ?? s.anchor
            scene = s
        }
    }
}

// MARK: - 截图用：九宫格预览（`-animGrid <全文 id> -animPage k -animBeat b`）

struct AnimGridView: View {
    let textId: String
    let page: Int
    let beat: Int
    @State private var scenes: [AnimScene] = []

    var body: some View {
        let cols = Array(repeating: GridItem(.fixed(126), spacing: 4), count: 3)
        LazyVGrid(columns: cols, spacing: 6) {
            ForEach(Array(scenes.enumerated()), id: \.offset) { i, s in
                let rt = SceneRuntime(s)
                let b = min(beat, rt.durations.count - 1)
                let t = rt.durations.prefix(b).reduce(0, +) + rt.durations[b] * 0.85
                VStack(spacing: 2) {
                    Canvas { ctx, size in
                        if ProcessInfo.processInfo.arguments.contains("-anim3D") {
                            drawIn3D(rt.draw, &ctx, size, t, cam: Cam3D(), cache: nil, tier: s.supreme ? .supreme : (s.hasEffects ? .refined : .pro))
                        } else {
                            rt.draw(&ctx, size, t)
                        }
                    }
                        .frame(width: 350, height: 380)
                        .background(Color.primary.opacity(0.04))
                        .scaleEffect(0.36)
                        .frame(width: 126, height: 137)
                    Text("\(page * 9 + i + 1). \(s.title)").font(.system(size: 8)).lineLimit(1)
                }
            }
        }
        .padding(.top, 50)
        .task {
            if let d = await AnimStore.shared.load(textId) {
                scenes = Array(d.scenes.dropFirst(page * 9).prefix(9))
            }
        }
    }
}
