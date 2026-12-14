import SwiftUI

// MARK: - 《论语》沉浸模式：场景与人物的绘制
//
// 所有东西都画在 393 × 852 的参考画布上，再按屏幕等比放大铺满。
// 场景分三层：后景（静止，随手机倾斜轻轻平移）、动态层（水光、花瓣、星光、尘埃）、前景（人物与身边的器物）。

let lyRef = CGSize(width: 393, height: 852)

/// 参考画布 → 屏幕：等比铺满，四周多留一点给视差平移
struct LyFit {
    let scale: CGFloat
    let ox: CGFloat
    let oy: CGFloat
    /// 整幅场景往上提一点：下面三成是字幕板，人物和地面要露在字幕板上方
    static let lift: CGFloat = 96
    init(_ size: CGSize, margin: CGFloat = 14) {
        let s = max((size.width + margin * 2) / lyRef.width, (size.height + margin * 2) / lyRef.height)
        scale = s
        ox = (size.width - lyRef.width * s) / 2
        oy = (size.height - lyRef.height * s) / 2 - LyFit.lift * s
    }
    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy + p.y * scale) }
    func apply(_ c: inout GraphicsContext) { c.translateBy(x: ox, y: oy); c.scaleBy(x: scale, y: scale) }
}

fileprivate func hx(_ s: String, _ a: Double = 1) -> Color {
    let v = UInt32(s, radix: 16) ?? 0
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255).opacity(a)
}

/// 固定种子的随机数：每次画出来的场景都一样
struct LyRand {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &* 2654435761 &+ 1 }
    mutating func next() -> Double {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Double(s >> 11) / Double(UInt64(1) << 53)
    }
    mutating func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(next()) }
}

// MARK: 画笔小工具

fileprivate func ell(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
}

fileprivate func poly(_ pts: [CGPoint]) -> Path {
    var p = Path(); p.addLines(pts); p.closeSubpath(); return p
}

fileprivate func vgrad(_ c: inout GraphicsContext, _ r: CGRect, _ stops: [(CGFloat, Color)]) {
    let g = Gradient(stops: stops.map { Gradient.Stop(color: $0.1, location: $0.0) })
    c.fill(Path(r), with: .linearGradient(g, startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))
}

fileprivate func glow(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color, _ a: Double) {
    let g = Gradient(stops: [.init(color: color.opacity(a), location: 0), .init(color: color.opacity(a * 0.45), location: 0.35), .init(color: color.opacity(0), location: 1)])
    c.fill(ell(x, y, r, r), with: .radialGradient(g, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
}

/// 起伏的山脊：几条正弦叠加；返回山脊线上任一点的高度
fileprivate func ridge(_ c: inout GraphicsContext, y: CGFloat, waves: [(CGFloat, CGFloat)], seed: UInt64, color: Color,
                       bottom: CGFloat = 852, trees: Int = 0, treeColor: Color? = nil, x0: CGFloat = -20, x1: CGFloat = 413) {
    var rnd = LyRand(seed)
    let ph = waves.map { _ in rnd.r(0, 6.28) }
    func f(_ x: CGFloat) -> CGFloat {
        var v = y
        for (i, w) in waves.enumerated() { v -= w.1 * sin(x / w.0 + ph[i]) }
        return v
    }
    var p = Path()
    p.move(to: CGPoint(x: x0, y: bottom))
    var x = x0
    while x <= x1 { p.addLine(to: CGPoint(x: x, y: f(x))); x += 3 }
    p.addLine(to: CGPoint(x: x1, y: bottom)); p.closeSubpath()
    c.fill(p, with: .color(color))
    let tc = treeColor ?? color
    for _ in 0..<trees {
        let tx = rnd.r(x0, x1), ty = f(tx), s = rnd.r(2.4, 6)
        if rnd.next() < 0.6 {
            for k in 0..<3 {
                let kk = CGFloat(k)
                c.fill(poly([CGPoint(x: tx - s * (1 - kk * 0.25), y: ty - kk * s * 0.7),
                             CGPoint(x: tx + s * (1 - kk * 0.25), y: ty - kk * s * 0.7),
                             CGPoint(x: tx, y: ty - kk * s * 0.7 - s * 1.1)]), with: .color(tc))
            }
        } else {
            c.fill(ell(tx, ty - s * 0.9, s, s * 0.95), with: .color(tc))
        }
    }
}

fileprivate func band(_ c: inout GraphicsContext, _ y0: CGFloat, _ y1: CGFloat, _ color: Color, _ a: Double) {
    vgrad(&c, CGRect(x: -20, y: y0, width: 433, height: y1 - y0), [(0, color.opacity(0)), (0.5, color.opacity(a)), (1, color.opacity(0))])
}

fileprivate func tufts(_ c: inout GraphicsContext, _ n: Int, _ box: CGRect, _ color: Color, seed: UInt64, hmin: CGFloat = 4, hmax: CGFloat = 11, sway: CGFloat = 0, width: CGFloat = 0.7) {
    var rnd = LyRand(seed)
    for _ in 0..<n {
        let x = rnd.r(box.minX, box.maxX), y = rnd.r(box.minY, box.maxY)
        let s = (y - box.minY) / max(1, box.height) * 0.7 + 0.5
        let blades = 3 + Int(rnd.next() * 4)
        for _ in 0..<blades {
            let a = rnd.r(-0.6, 0.6) + sway, h = rnd.r(hmin, hmax) * s
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x + sin(a) * h, y: y - h), control: CGPoint(x: x + sin(a) * h * 0.2, y: y - h * 0.6))
            c.stroke(p, with: .color(color), lineWidth: width)
        }
    }
}

fileprivate func pebbles(_ c: inout GraphicsContext, _ n: Int, _ box: CGRect, _ colors: [Color], seed: UInt64, rmin: CGFloat = 0.8, rmax: CGFloat = 3) {
    var rnd = LyRand(seed)
    for _ in 0..<n {
        let x = rnd.r(box.minX, box.maxX), y = rnd.r(box.minY, box.maxY)
        let s = (y - box.minY) / max(1, box.height) * 0.8 + 0.4
        let r = rnd.r(rmin, rmax) * s
        c.fill(ell(x, y, r, r * 0.55), with: .color(colors[Int(rnd.next() * Double(colors.count)) % colors.count]))
        c.fill(ell(x - r * 0.25, y - r * 0.2, r * 0.45, r * 0.2), with: .color(.white.opacity(0.12)))
    }
}

fileprivate func birdV(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ flap: CGFloat, _ color: Color) {
    var p = Path()
    p.move(to: CGPoint(x: x - s, y: y - s * 0.35 * flap))
    p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - s * 0.45, y: y - s * 0.5 * flap))
    p.addQuadCurve(to: CGPoint(x: x + s, y: y - s * 0.35 * flap), control: CGPoint(x: x + s * 0.45, y: y - s * 0.5 * flap))
    c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: max(0.8, s * 0.22), lineCap: .round))
}

fileprivate func cloud(_ c: inout GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat, body: Color, rim: Color, seed: UInt64) {
    var rnd = LyRand(seed)
    var layer = c
    layer.addFilter(.blur(radius: h * 0.12))
    for _ in 0..<12 {
        let x = cx + rnd.r(-w / 2, w / 2)
        let k = 1 - abs(x - cx) / w
        let r = rnd.r(h * 0.35, h * 0.7) * k
        let y = cy + rnd.r(-h * 0.15, h * 0.12)
        layer.fill(ell(x, y, r * 1.6, r * 0.7), with: .color(body))
    }
    for _ in 0..<6 {
        let x = cx + rnd.r(-w / 2.6, w / 2.6), r = rnd.r(h * 0.2, h * 0.4)
        var p = Path()
        p.addArc(center: CGPoint(x: x, y: cy + r * 0.3), radius: r * 1.2, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        c.stroke(p, with: .color(rim), lineWidth: 0.9)
    }
}

/// 斗拱屋顶：檐口两端微翘，瓦垄一条条
fileprivate func roof(_ c: inout GraphicsContext, _ x0: CGFloat, _ x1: CGFloat, _ y: CGFloat, _ h: CGFloat, _ color: Color, tile: Color) {
    let e = (x1 - x0) * 0.08
    var p = Path()
    p.move(to: CGPoint(x: x0 - e * 1.2, y: y - h * 0.22))
    p.addQuadCurve(to: CGPoint(x: x0 + e * 1.4, y: y - h), control: CGPoint(x: x0 + e * 0.2, y: y - h * 0.3))
    p.addLine(to: CGPoint(x: x1 - e * 1.4, y: y - h))
    p.addQuadCurve(to: CGPoint(x: x1 + e * 1.2, y: y - h * 0.22), control: CGPoint(x: x1 - e * 0.2, y: y - h * 0.3))
    p.addLine(to: CGPoint(x: x1 + e * 0.8, y: y))
    p.addLine(to: CGPoint(x: x0 - e * 0.8, y: y))
    p.closeSubpath()
    c.fill(p, with: .color(color))
    c.fill(Path(CGRect(x: x0 + e * 1.2, y: y - h - h * 0.16, width: x1 - x0 - e * 2.4, height: h * 0.16)), with: .color(color))
    var x = x0 + e
    while x < x1 - e {
        var l = Path()
        l.move(to: CGPoint(x: x, y: y - h + 1)); l.addLine(to: CGPoint(x: x + (x - (x0 + x1) / 2) * 0.05, y: y - 1))
        c.stroke(l, with: .color(tile), lineWidth: 0.5)
        x += 2.6
    }
}

// MARK: - 场景

struct LyScenePainter {
    let chapter: LyChapter

    // 后景：天空、远山、建筑、地面与不动的器物
    func back(_ c: inout GraphicsContext) {
        switch chapter.setting {
        case .apricot: apricotBack(&c)
        case .lamplit: lampBack(&c)
        case .nightCourt: nightBack(&c)
        case .river: riverBack(&c)
        case .wilds: wildsBack(&c)
        }
    }

    // 动态层：t 为秒；focus 为字卡联动的场景元素
    func live(_ c: inout GraphicsContext, t: Double, focus: String?) {
        switch chapter.setting {
        case .apricot: apricotLive(&c, t, focus)
        case .lamplit: lampLive(&c, t, focus)
        case .nightCourt: nightLive(&c, t, focus)
        case .river: riverLive(&c, t, focus)
        case .wilds: wildsLive(&c, t, focus)
        }
    }

    // 前景：人物与身边的器物
    func front(_ c: inout GraphicsContext, t: Double, talking: String?, focus: String?) {
        switch chapter.setting {
        case .lamplit:
            figures(&c, t: t, talking: talking)
            lampDesk(&c, t)
        case .river:
            riverBank(&c, t)
            figures(&c, t: t, talking: talking)
        case .wilds:
            figures(&c, t: t, talking: talking, focus: focus)
        default:
            figures(&c, t: t, talking: talking)
        }
    }

    private func figures(_ c: inout GraphicsContext, t: Double, talking: String?, focus: String? = nil) {
        for f in chapter.figures {
            var layer = c
            if f.dim { layer.opacity = focus == "followers" ? 1 : 0.8 }
            lyDrawFigure(&layer, f, t: t, talking: talking == f.name)
        }
    }

    // MARK: 杏坛（清晨，学而时习之）

    private func apricotBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 525), [(0, hx("9FC6E8")), (0.45, hx("D7E8F2")), (1, hx("F6EFE2"))])
        glow(&c, 30, 40, 260, hx("FFFBEF"), 0.7)
        // 远山两层，山脊上有树
        ridge(&c, y: 462, waves: [(60, 22), (21, 9), (9, 3)], seed: 3, color: hx("CBD9E5"), bottom: 520, trees: 18, treeColor: hx("BCCCDA"))
        band(&c, 440, 500, hx("F3F1EA"), 0.55)
        ridge(&c, y: 484, waves: [(45, 12), (13, 4)], seed: 4, color: hx("B3C5D3"), bottom: 520, trees: 26, treeColor: hx("A2B6C6"))
        // 曲阜城墙与城楼
        let wall = hx("C9BFB0"), dark = hx("9C907F")
        c.fill(Path(CGRect(x: -10, y: 486, width: 250, height: 18)), with: .color(wall))
        var x: CGFloat = -10
        while x < 240 { c.fill(Path(CGRect(x: x, y: 482, width: 5, height: 4)), with: .color(wall)); x += 9 }
        c.fill(Path(CGRect(x: 52, y: 470, width: 46, height: 34)), with: .color(wall))
        c.fill(Path(CGRect(x: 68, y: 490, width: 14, height: 14)), with: .color(dark.opacity(0.7)))
        roof(&c, 46, 104, 472, 10, hx("8E8478"), tile: .white.opacity(0.2))
        c.fill(Path(CGRect(x: 58, y: 458, width: 34, height: 6)), with: .color(wall))
        roof(&c, 56, 94, 460, 7, hx("8E8478"), tile: .white.opacity(0.2))
        band(&c, 492, 512, .white, 0.5)
        // 地面
        vgrad(&c, CGRect(x: -20, y: 503, width: 433, height: 500), [(0, hx("EDE5D4")), (0.4, hx("E3D6BC")), (1, hx("CDBB98"))])
        // 草地与小花
        tufts(&c, 70, CGRect(x: -10, y: 512, width: 413, height: 70), hx("9CAF84", 0.8), seed: 7, hmin: 2, hmax: 6, width: 0.5)
        tufts(&c, 40, CGRect(x: -10, y: 600, width: 413, height: 120), hx("8FA67A", 0.85), seed: 8, hmin: 5, hmax: 11)
        var rnd = LyRand(9)
        for _ in 0..<60 {
            let fx = rnd.r(-10, 403), fy = rnd.r(515, 700)
            c.fill(ell(fx, fy, 1.2, 0.9), with: .color([hx("FFFFFF"), hx("F6D25E"), hx("F2B3C0")][Int(rnd.next() * 3) % 3]))
        }
        // 石板路通向杏坛
        for i in 0..<8 {
            let k = CGFloat(i)
            let y = 640 + k * 26, w = 34 + k * 9, cx = 200 + k * 2
            let r = CGRect(x: cx - w / 2, y: y, width: w, height: 16 + k * 1.5)
            c.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(hx("D9CCB4")))
            c.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(hx("B9A988", 0.7)), lineWidth: 0.6)
            c.fill(Path(CGRect(x: r.minX + 2, y: r.minY + 1, width: r.width - 4, height: 1)), with: .color(.white.opacity(0.4)))
        }
        // 杏树：树干、枝条、花冠（远层虚、近层实）
        var trunk = Path()
        trunk.addLines([CGPoint(x: 352, y: 650), CGPoint(x: 342, y: 580), CGPoint(x: 336, y: 520), CGPoint(x: 322, y: 478), CGPoint(x: 312, y: 452),
                        CGPoint(x: 318, y: 450), CGPoint(x: 332, y: 472), CGPoint(x: 344, y: 496), CGPoint(x: 356, y: 470), CGPoint(x: 374, y: 440),
                        CGPoint(x: 380, y: 444), CGPoint(x: 364, y: 478), CGPoint(x: 356, y: 520), CGPoint(x: 362, y: 580), CGPoint(x: 372, y: 650)])
        trunk.closeSubpath()
        c.fill(trunk, with: .color(hx("6E5A4C")))
        for k in 0..<7 { // 树皮纹
            var l = Path(); let yy = CGFloat(520 + k * 18)
            l.move(to: CGPoint(x: 344, y: yy)); l.addQuadCurve(to: CGPoint(x: 352, y: yy + 12), control: CGPoint(x: 350, y: yy + 4))
            c.stroke(l, with: .color(hx("4E3E33", 0.6)), lineWidth: 0.7)
        }
        var branch = Path()
        branch.move(to: CGPoint(x: 338, y: 530)); branch.addQuadCurve(to: CGPoint(x: 262, y: 486), control: CGPoint(x: 300, y: 496))
        branch.move(to: CGPoint(x: 330, y: 470)); branch.addQuadCurve(to: CGPoint(x: 280, y: 430), control: CGPoint(x: 300, y: 440))
        c.stroke(branch, with: .color(hx("6E5A4C")), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        var far = c
        far.addFilter(.blur(radius: 2))
        var r2 = LyRand(11)
        for _ in 0..<70 {
            let a = r2.r(0, 6.28), d = pow(r2.r(0, 1), 0.6)
            let bx = 330 + cos(a) * d * 108, by = 455 + sin(a) * d * 58, rr = r2.r(12, 24)
            far.fill(ell(bx, by, rr, rr), with: .color([hx("F6C6CF"), hx("FADDE2"), hx("F2B3C0"), hx("FFFFFF")][Int(r2.next() * 4) % 4].opacity(0.8)))
        }
        for _ in 0..<110 {
            let a = r2.r(0, 6.28), d = pow(r2.r(0, 1), 0.6)
            let bx = 330 + cos(a) * d * 100, by = 448 + sin(a) * d * 52, rr = r2.r(5, 12)
            c.fill(ell(bx, by, rr, rr), with: .color([hx("F6C6CF"), hx("FADDE2"), hx("F2B3C0"), hx("FFFFFF"), hx("F8D0D8")][Int(r2.next() * 5) % 5].opacity(0.92)))
            if r2.next() < 0.3 { c.fill(ell(bx, by, 1.2, 1.2), with: .color(hx("D9767F"))) }
        }
        // 树下落花
        var r3 = LyRand(12)
        for _ in 0..<50 {
            let px = r3.r(250, 400), py = r3.r(560, 670)
            c.fill(ell(px, py, 2, 1), with: .color(hx("F2B3C0", 0.85)))
        }
        // 杏坛：三层石台
        c.fill(ell(200, 640, 108, 10), with: .color(.black.opacity(0.12)))
        c.fill(Path(roundedRect: CGRect(x: 100, y: 606, width: 200, height: 30), cornerRadius: 4), with: .color(hx("CDBFA7")))
        c.fill(Path(roundedRect: CGRect(x: 96, y: 592, width: 208, height: 16), cornerRadius: 5), with: .color(hx("E6DACA")))
        c.fill(Path(CGRect(x: 100, y: 593, width: 200, height: 1)), with: .color(.white.opacity(0.7)))
        for xx in stride(from: CGFloat(126), through: 274, by: 37) {
            c.fill(Path(CGRect(x: xx, y: 609, width: 0.8, height: 25)), with: .color(hx("B5A68C")))
        }
        c.fill(Path(roundedRect: CGRect(x: 164, y: 582, width: 72, height: 12), cornerRadius: 2), with: .color(hx("B88A5A")))
        for xx in stride(from: CGFloat(168), through: 232, by: 4) {
            c.fill(Path(CGRect(x: xx, y: 583, width: 0.6, height: 10)), with: .color(hx("8C6440", 0.6)))
        }
        // 弟子的苇席
        for mx in [CGFloat(82), 318] {
            let r = CGRect(x: mx - 46, y: 668, width: 92, height: 14)
            c.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(hx("C9A86E")))
            var xx = r.minX + 3
            while xx < r.maxX { c.fill(Path(CGRect(x: xx, y: r.minY + 1, width: 0.6, height: r.height - 2)), with: .color(hx("A07F4A", 0.6))); xx += 4 }
        }
    }

    private func apricotLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 云慢慢飘
        let drift = CGFloat(t.truncatingRemainder(dividingBy: 240) / 240)
        cloud(&c, -60 + drift * 520, 120, 120, 30, body: .white.opacity(0.85), rim: .white.opacity(0.9), seed: 1)
        cloud(&c, 260 + drift * 300 - (drift > 0.6 ? 520 : 0), 210, 90, 22, body: .white.opacity(0.7), rim: .white.opacity(0.8), seed: 2)
        // 光柱
        var rays = c
        rays.addFilter(.blur(radius: 10))
        for (i, a) in [CGFloat(52), 60, 69].enumerated() {
            let rad = a * .pi / 180, w: CGFloat = 0.06
            let o = CGPoint(x: 10, y: 10)
            let alpha = 0.12 + 0.05 * sin(t * 0.6 + Double(i))
            rays.fill(poly([o, CGPoint(x: o.x + 900 * cos(rad - w), y: o.y + 900 * sin(rad - w)), CGPoint(x: o.x + 900 * cos(rad + w), y: o.y + 900 * sin(rad + w))]),
                      with: .color(.white.opacity(alpha)))
        }
        // 落花
        var rnd = LyRand(21)
        for _ in 0..<34 {
            let x0 = rnd.r(220, 420), sp = rnd.r(14, 30), ph = rnd.r(0, 300)
            let y = (CGFloat(t) * sp + ph).truncatingRemainder(dividingBy: 260) + 440
            let x = x0 - (y - 440) * 0.55 + sin(CGFloat(t) * 1.3 + ph) * 6
            let s = rnd.r(1.6, 3)
            c.fill(ell(x, y, s, s * 0.55), with: .color(hx("F2B3C0", 0.9)))
        }
        // 小燕子练飞（習：數飛也）
        let active = focus == "swallow"
        let n = 50
        func path(_ i: Double) -> CGPoint {
            let k = i * 0.13
            return CGPoint(x: 130 + cos(k) * 78 + k * 4, y: 340 + sin(k) * 30 - k * 3)
        }
        if active {
            let head = (t * 9).truncatingRemainder(dividingBy: Double(n))
            for i in stride(from: 0, to: head, by: 2) {
                let p = path(i)
                let a = 0.25 + 0.6 * i / head
                c.fill(ell(p.x, p.y, 1.1, 1.1), with: .color(hx("C9A24A").opacity(a)))
            }
            let p = path(head), q = path(head + 0.6)
            swallow(&c, p, atan2(q.y - p.y, q.x - p.x), 13, CGFloat(sin(t * 18)))
        } else {
            let k = (t * 0.05).truncatingRemainder(dividingBy: 1.4)
            birdV(&c, 420 - CGFloat(k) * 360, 160 + CGFloat(sin(t)) * 6, 5, CGFloat(sin(t * 9)), hx("4A5266", 0.7))
            birdV(&c, 438 - CGFloat(k) * 360, 168 + CGFloat(sin(t + 1)) * 5, 4, CGFloat(sin(t * 9 + 1)), hx("4A5266", 0.6))
        }
        if focus == "friends" {
            // 远方来的朋友：小路尽头的两个行人
            let k = CGFloat(min(1, (t.truncatingRemainder(dividingBy: 12)) / 10))
            let x = 70 + k * 40, y: CGFloat = 512 + k * 8
            for d in [CGFloat(0), 9] {
                c.fill(ell(x + d, y - 7, 2.2, 2.2), with: .color(hx("5B5246")))
                c.fill(poly([CGPoint(x: x + d - 3, y: y + 2), CGPoint(x: x + d + 3, y: y + 2), CGPoint(x: x + d + 1.6, y: y - 5), CGPoint(x: x + d - 1.6, y: y - 5)]), with: .color(hx("7E8C78")))
            }
            glow(&c, x + 4, y - 2, 22, hx("FFE7A8"), 0.5)
        }
    }

    private func swallow(_ c: inout GraphicsContext, _ p: CGPoint, _ angle: CGFloat, _ s: CGFloat, _ flap: CGFloat) {
        let pts: [(CGFloat, CGFloat)] = [(-1.0, -0.35 - flap * 0.25), (-0.2, 0), (0.0, -0.15), (0.25, 0), (1.0, -0.4 - flap * 0.25), (0.3, 0.15),
                                         (0.05, 0.35), (-0.3, 0.8), (-0.15, 0.25), (-0.35, 0.15)]
        let ca = cos(angle), sa = sin(angle)
        c.fill(poly(pts.map { CGPoint(x: p.x + ($0.0 * ca - $0.1 * sa) * s, y: p.y + ($0.0 * sa + $0.1 * ca) * s) }), with: .color(hx("343A4A")))
    }

    // MARK: 灯下（黄昏屋内，吾日三省）

    private func lampBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 580), [(0, hx("2A2236")), (0.55, hx("4A3438")), (1, hx("6B4A3A"))])
        // 墙面：粉壁的斑驳
        var rnd = LyRand(31)
        for _ in 0..<260 {
            let x = rnd.r(-10, 403), y = rnd.r(100, 556), r = rnd.r(0.4, 2.2)
            c.fill(ell(x, y, r * 1.6, r), with: .color((rnd.next() < 0.5 ? Color.white : Color.black).opacity(0.035)))
        }
        // 房梁与立柱
        c.fill(Path(CGRect(x: -20, y: 96, width: 433, height: 16)), with: .color(hx("3A2720")))
        c.fill(Path(CGRect(x: -20, y: 111, width: 433, height: 1.2)), with: .color(hx("8A5E44", 0.6)))
        for bx in stride(from: CGFloat(20), through: 380, by: 72) {
            c.fill(Path(CGRect(x: bx, y: 96, width: 2, height: 16)), with: .color(hx("22160F", 0.8)))
        }
        c.fill(Path(CGRect(x: -20, y: 96, width: 30, height: 470)), with: .color(hx("3E2A22")))
        c.fill(Path(CGRect(x: 9, y: 96, width: 1.5, height: 470)), with: .color(hx("8A5E44", 0.5)))
        // 窗：晚霞、远处屋脊、树枝、窗棂
        let wr = CGRect(x: 210, y: 128, width: 162, height: 210)
        vgrad(&c, wr, [(0, hx("3B4A7A")), (0.5, hx("B67A6C")), (0.78, hx("E5A97E")), (1, hx("F2C08A"))])
        var win = c
        win.clip(to: Path(wr))
        glow(&win, 330, 312, 46, hx("FFE2A8"), 0.9)
        cloud(&win, 260, 200, 90, 14, body: hx("C98E86", 0.6), rim: hx("FFD3A6", 0.8), seed: 5)
        cloud(&win, 340, 236, 70, 10, body: hx("D9A08A", 0.6), rim: hx("FFE0B0", 0.8), seed: 6)
        roof(&win, 214, 288, 300, 12, hx("4E3640"), tile: .white.opacity(0.08))
        win.fill(Path(CGRect(x: 214, y: 300, width: 80, height: 40)), with: .color(hx("4E3640")))
        roof(&win, 296, 380, 310, 10, hx("5A3E48"), tile: .white.opacity(0.08))
        win.fill(Path(CGRect(x: 296, y: 310, width: 84, height: 30)), with: .color(hx("5A3E48")))
        win.fill(Path(CGRect(x: 244, y: 314, width: 4, height: 4)), with: .color(hx("FFD58A")))
        var twig = Path()
        twig.move(to: CGPoint(x: 372, y: 150)); twig.addQuadCurve(to: CGPoint(x: 300, y: 178), control: CGPoint(x: 340, y: 150))
        twig.move(to: CGPoint(x: 330, y: 162)); twig.addLine(to: CGPoint(x: 318, y: 146))
        win.stroke(twig, with: .color(hx("2B1E22", 0.85)), lineWidth: 1.6)
        for (lx, ly) in [(CGFloat(304), CGFloat(174)), (316, 168), (322, 150), (342, 158), (356, 152), (312, 147)] {
            win.fill(ell(lx, ly, 3.2, 1.6), with: .color(hx("2B1E22", 0.85)))
        }
        let lc = hx("2B1E22")
        for i in 1..<4 { let x = wr.minX + wr.width * CGFloat(i) / 4; c.fill(Path(CGRect(x: x - 1.2, y: wr.minY, width: 2.4, height: wr.height)), with: .color(lc)) }
        for i in 1..<5 { let y = wr.minY + wr.height * CGFloat(i) / 5; c.fill(Path(CGRect(x: wr.minX, y: y - 1.2, width: wr.width, height: 2.4)), with: .color(lc)) }
        c.stroke(Path(wr.insetBy(dx: -3.5, dy: -3.5)), with: .color(lc), lineWidth: 7)
        c.fill(Path(CGRect(x: wr.minX - 10, y: wr.maxY + 4, width: wr.width + 20, height: 5)), with: .color(hx("5A3B2C")))
        // 窗下书架：成捆的竹简
        c.fill(Path(CGRect(x: 236, y: 420, width: 150, height: 4)), with: .color(hx("4A3026")))
        c.fill(Path(CGRect(x: 236, y: 486, width: 150, height: 4)), with: .color(hx("4A3026")))
        c.fill(Path(CGRect(x: 238, y: 420, width: 3, height: 136)), with: .color(hx("3E281F")))
        c.fill(Path(CGRect(x: 382, y: 420, width: 3, height: 136)), with: .color(hx("3E281F")))
        var r2 = LyRand(32)
        for row in 0..<2 {
            var x: CGFloat = 244
            let base = CGFloat(row == 0 ? 420 : 486)
            while x < 372 {
                let w = r2.r(10, 16), h = r2.r(22, 34)
                let col = [hx("B89868"), hx("A6865A"), hx("C9AA76")][Int(r2.next() * 3) % 3]
                let r = CGRect(x: x, y: base - h, width: w, height: h)
                c.fill(Path(roundedRect: r, cornerRadius: w * 0.45), with: .color(col))
                c.fill(Path(CGRect(x: x + 1, y: base - h * 0.7, width: w - 2, height: 1.2)), with: .color(hx("5A4430")))
                c.fill(Path(CGRect(x: x + 1, y: base - h * 0.3, width: w - 2, height: 1.2)), with: .color(hx("5A4430")))
                c.fill(Path(CGRect(x: x + w * 0.3, y: base - h + 1, width: 1, height: h - 2)), with: .color(.white.opacity(0.12)))
                x += w + r2.r(1, 3)
            }
        }
        // 香炉
        c.fill(ell(340, 552, 10, 3), with: .color(hx("2A1C16", 0.5)))
        c.fill(Path(roundedRect: CGRect(x: 332, y: 538, width: 16, height: 12), cornerRadius: 3), with: .color(hx("6E5638")))
        c.fill(Path(CGRect(x: 330, y: 536, width: 20, height: 3)), with: .color(hx("8A6E48")))
        // 地面：木板与窗光
        vgrad(&c, CGRect(x: -20, y: 556, width: 433, height: 450), [(0, hx("5A3E30")), (1, hx("241A18"))])
        for i in 0..<9 {
            let x = CGFloat(i) * 60 - 40
            var l = Path(); l.move(to: CGPoint(x: 196 + (x - 196) * 0.6, y: 558)); l.addLine(to: CGPoint(x: 196 + (x - 196) * 2.2, y: 860))
            c.stroke(l, with: .color(.black.opacity(0.18)), lineWidth: 0.8)
        }
        c.fill(Path(CGRect(x: -20, y: 552, width: 433, height: 6)), with: .color(hx("7A5440")))
        var spill = c
        spill.addFilter(.blur(radius: 10))
        spill.fill(poly([CGPoint(x: wr.minX, y: wr.maxY), CGPoint(x: wr.maxX, y: wr.maxY), CGPoint(x: 330, y: 700), CGPoint(x: 150, y: 700)]), with: .color(hx("FFBE82", 0.10)))
        // 草席
        c.fill(Path(roundedRect: CGRect(x: 40, y: 600, width: 200, height: 26), cornerRadius: 3), with: .color(hx("8C6A3E")))
        var xx: CGFloat = 44
        while xx < 238 { c.fill(Path(CGRect(x: xx, y: 602, width: 0.8, height: 22)), with: .color(hx("6A4E2C", 0.7))); xx += 4 }
        glow(&c, 250, 560, 190, hx("FFB464"), 0.22)
    }

    private func lampLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 窗光里的浮尘
        var rnd = LyRand(41)
        for _ in 0..<46 {
            let x0 = rnd.r(150, 360), y0 = rnd.r(330, 640), sp = rnd.r(2, 6), ph = rnd.r(0, 6)
            let x = x0 + sin(CGFloat(t) * 0.3 + ph) * 10
            let y = y0 - (CGFloat(t) * sp + ph * 20).truncatingRemainder(dividingBy: 80)
            let a = 0.25 + 0.35 * (0.5 + 0.5 * sin(t * 1.3 + Double(ph)))
            c.fill(ell(x, y, 0.8, 0.8), with: .color(hx("FFE2B0", a)))
        }
        // 香烟袅袅
        var smoke = c
        smoke.addFilter(.blur(radius: 1.5))
        var p = Path()
        p.move(to: CGPoint(x: 340, y: 536))
        for i in 1..<24 {
            let k = CGFloat(i)
            p.addLine(to: CGPoint(x: 340 + sin(k * 0.45 - CGFloat(t) * 1.4) * (2 + k * 0.6), y: 536 - k * 4.5))
        }
        smoke.stroke(p, with: .color(.white.opacity(0.22)), lineWidth: 1.4)
    }

    private func lampDesk(_ c: inout GraphicsContext, _ t: Double) {
        // 书案、竹简、砚台、笔、油灯
        c.fill(ell(190, 646, 170, 8), with: .color(.black.opacity(0.25)))
        c.fill(Path(roundedRect: CGRect(x: 40, y: 572, width: 300, height: 16), cornerRadius: 3), with: .color(hx("6A3F2C")))
        c.fill(Path(CGRect(x: 42, y: 572.5, width: 296, height: 1)), with: .color(hx("FFC896", 0.35)))
        c.fill(Path(CGRect(x: 56, y: 588, width: 11, height: 52)), with: .color(hx("4E2E20")))
        c.fill(Path(CGRect(x: 312, y: 588, width: 11, height: 52)), with: .color(hx("4E2E20")))
        for i in 0..<10 {
            let x = 92 + CGFloat(i) * 10
            c.fill(Path(CGRect(x: x, y: 559, width: 8, height: 14)), with: .color(hx("D8BE86")))
            c.fill(Path(CGRect(x: x + 3, y: 561, width: 1.5, height: 9)), with: .color(hx("3A2A1E", 0.5)))
        }
        c.fill(Path(CGRect(x: 92, y: 562, width: 98, height: 0.8)), with: .color(hx("6A4E2C")))
        c.fill(Path(roundedRect: CGRect(x: 206, y: 562, width: 26, height: 10), cornerRadius: 2), with: .color(hx("2A2426")))
        c.fill(ell(219, 565, 8, 2), with: .color(hx("101012")))
        var brush = Path(); brush.move(to: CGPoint(x: 200, y: 570)); brush.addLine(to: CGPoint(x: 244, y: 556))
        c.stroke(brush, with: .color(hx("8A6A3A")), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        c.fill(ell(245, 555.5, 3, 1.8), with: .color(hx("1A1A1A")))
        // 油灯
        c.fill(ell(276, 566, 14, 7), with: .color(hx("8A6A3A")))
        c.fill(Path(CGRect(x: 272, y: 546, width: 8, height: 18)), with: .color(hx("8A6A3A")))
        c.fill(ell(276, 545, 10, 3.5), with: .color(hx("9C7C48")))
        let fl = CGFloat(sin(t * 11) * 0.6 + sin(t * 17) * 0.4)
        glow(&c, 276 + fl, 528, 70, hx("FFB45A"), 0.35)
        glow(&c, 276 + fl, 532, 24, hx("FFD68C"), 0.75)
        var flame = Path()
        flame.move(to: CGPoint(x: 276, y: 543))
        flame.addQuadCurve(to: CGPoint(x: 276 + fl * 1.5, y: 520 - abs(fl) * 2), control: CGPoint(x: 268, y: 534))
        flame.addQuadCurve(to: CGPoint(x: 276, y: 543), control: CGPoint(x: 284, y: 534))
        c.fill(flame, with: .color(hx("FFF2C8")))
        c.fill(ell(276, 538, 1.8, 3.4), with: .color(hx("FFFFFF")))
    }

    // MARK: 夜坐（庭院月夜，盍各言尔志）

    private func nightBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 540), [(0, hx("0B1430")), (0.5, hx("27386A")), (1, hx("6A7AA8"))])
        // 银河
        var milky = c
        milky.addFilter(.blur(radius: 14))
        milky.fill(poly([CGPoint(x: -20, y: 330), CGPoint(x: 413, y: 80), CGPoint(x: 413, y: 150), CGPoint(x: -20, y: 400)]), with: .color(hx("B8C4F0", 0.12)))
        var rnd = LyRand(51)
        for _ in 0..<260 {
            let k = rnd.r(0, 1), off = rnd.r(-30, 30)
            let x = -20 + k * 433, y = 365 - k * 250 + off
            c.fill(ell(x, y, 0.35, 0.35), with: .color(.white.opacity(Double(rnd.r(0.2, 0.6)))))
        }
        // 月与月晕、薄云
        glow(&c, 314, 200, 90, hx("DDE6FF"), 0.32)
        c.fill(ell(314, 200, 16, 16), with: .color(hx("F4F1E6")))
        c.fill(ell(322, 195, 15.5, 15.5), with: .color(hx("1E2D58")))
        cloud(&c, 270, 246, 150, 16, body: hx("2C3D6C", 0.8), rim: hx("C8D2F0", 0.5), seed: 9)
        // 远处屋脊、檐下灯窗
        let wallC = hx("1E2747")
        c.fill(Path(CGRect(x: -20, y: 470, width: 433, height: 54)), with: .color(wallC))
        roof(&c, 20, 270, 472, 26, hx("161E3A"), tile: hx("6A7AB0", 0.18))
        roof(&c, 280, 420, 478, 18, hx("19213F"), tile: hx("6A7AB0", 0.15))
        for wx in [CGFloat(70), 150, 214, 330] {
            let r = CGRect(x: wx, y: 486, width: 18, height: 16)
            glow(&c, r.midX, r.midY, 26, hx("FFC88A"), 0.25)
            c.fill(Path(r), with: .color(hx("E9B676", 0.85)))
            c.fill(Path(CGRect(x: r.midX - 0.5, y: r.minY, width: 1, height: r.height)), with: .color(wallC))
            c.fill(Path(CGRect(x: r.minX, y: r.midY - 0.5, width: r.width, height: 1)), with: .color(wallC))
        }
        // 墙后的松
        for (px, py, s) in [(CGFloat(24), CGFloat(440), CGFloat(1.0)), (372, 452, 0.8)] {
            c.fill(Path(CGRect(x: px - 2 * s, y: py, width: 4 * s, height: 40)), with: .color(hx("101731")))
            for k in 0..<4 {
                let kk = CGFloat(k)
                c.fill(ell(px + (k % 2 == 0 ? -6 : 7) * s, py - kk * 16 * s, (24 - kk * 3) * s, 7 * s), with: .color(hx("121A36")))
            }
        }
        // 庭院地面：方砖透视
        vgrad(&c, CGRect(x: -20, y: 520, width: 433, height: 480), [(0, hx("3A4672")), (1, hx("1A2140"))])
        for i in 0..<12 {
            let k = CGFloat(i) / 11
            let y = 522 + pow(k, 1.7) * 330
            c.fill(Path(CGRect(x: -20, y: y, width: 433, height: 0.7)), with: .color(.black.opacity(0.22)))
        }
        for i in 0..<15 {
            let x = CGFloat(i) * 34 - 42
            var l = Path(); l.move(to: CGPoint(x: 196 + (x - 196) * 0.5, y: 522)); l.addLine(to: CGPoint(x: 196 + (x - 196) * 2.6, y: 860))
            c.stroke(l, with: .color(.black.opacity(0.2)), lineWidth: 0.7)
        }
        c.fill(Path(CGRect(x: -20, y: 516, width: 433, height: 7)), with: .color(hx("323E69")))
        // 月光洒地
        var moon = c
        moon.addFilter(.blur(radius: 18))
        moon.fill(ell(260, 600, 160, 40), with: .color(hx("AFC0F0", 0.10)))
        // 灯笼
        for lx in [CGFloat(40), 352] {
            var string = Path(); string.move(to: CGPoint(x: lx, y: 450)); string.addLine(to: CGPoint(x: lx, y: 462))
            c.stroke(string, with: .color(hx("101010")), lineWidth: 0.8)
            c.fill(ell(lx, 474, 9, 12), with: .color(hx("E9875A")))
            c.fill(Path(CGRect(x: lx - 5, y: 461, width: 10, height: 2)), with: .color(hx("3A2A20")))
            c.fill(Path(CGRect(x: lx - 5, y: 485, width: 10, height: 2)), with: .color(hx("3A2A20")))
        }
        // 席与矮几
        for (mx, mw) in [(CGFloat(70), CGFloat(90)), (196, 110), (324, 90)] {
            let y: CGFloat = mx == 196 ? 576 : 646
            let r = CGRect(x: mx - mw / 2, y: y - 6, width: mw, height: 12)
            c.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(hx("4A4A62")))
            var xx = r.minX + 3
            while xx < r.maxX { c.fill(Path(CGRect(x: xx, y: r.minY + 1, width: 0.6, height: r.height - 2)), with: .color(.black.opacity(0.25))); xx += 4 }
        }
    }

    private func nightLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 星星闪烁
        var rnd = LyRand(61)
        for _ in 0..<80 {
            let x = rnd.r(-10, 403), y = rnd.r(40, 400), r = rnd.r(0.4, 1.2), ph = rnd.r(0, 6.28)
            let a = 0.35 + 0.55 * (0.5 + 0.5 * sin(t * Double(rnd.r(0.8, 2.2)) + Double(ph)))
            c.fill(ell(x, y, r, r), with: .color(.white.opacity(a)))
        }
        // 灯笼的光一明一暗
        for (i, lx) in [CGFloat(40), 352].enumerated() {
            glow(&c, lx, 474, 42, hx("FFB070"), 0.30 + 0.08 * sin(t * 3 + Double(i) * 2))
        }
        // 萤火虫
        var r2 = LyRand(62)
        for _ in 0..<14 {
            let x0 = r2.r(10, 383), y0 = r2.r(500, 680), ph = r2.r(0, 6.28)
            let x = x0 + sin(CGFloat(t) * 0.35 + ph) * 26, y = y0 + cos(CGFloat(t) * 0.5 + ph) * 12
            let a = 0.4 + 0.6 * max(0, sin(t * 1.6 + Double(ph)))
            glow(&c, x, y, 7, hx("D8FF9A"), a * 0.5)
            c.fill(ell(x, y, 1, 1), with: .color(hx("F2FFC8").opacity(a)))
        }
        // 推己及人：三圈由近及远
        let cx: CGFloat = 196, cy: CGFloat = 556
        glow(&c, cx, cy + 4, 150, hx("FFBE78"), 0.18)
        let lit = focus == "rings"
        for (i, rx) in [CGFloat(64), 112, 160].enumerated() {
            let on = lit || focus == "ring\(i)"
            let pulse = 0.5 + 0.5 * sin(t * 1.4 - Double(i) * 0.8)
            let a = on ? 0.55 + 0.35 * pulse : 0.22 + 0.12 * pulse
            c.stroke(ell(cx, cy, rx, rx * 0.42), with: .color(hx("FFDEA0").opacity(a)), lineWidth: on ? 1.8 : 1.1)
        }
    }

    // MARK: 川上（黄昏河边，逝者如斯夫）

    private func riverBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 490), [(0, hx("1F2C5A")), (0.3, hx("575B8C")), (0.5, hx("D3978A")), (0.6, hx("F2C39C")), (1, hx("F6CFA4"))])
        glow(&c, 282, 428, 150, hx("FFD8AE"), 0.55)
        cloud(&c, 110, 250, 170, 20, body: hx("A57E9C", 0.55), rim: hx("FFD2B4", 0.8), seed: 13)
        cloud(&c, 300, 300, 140, 14, body: hx("C98E94", 0.5), rim: hx("FFE0C0", 0.9), seed: 14)
        cloud(&c, 60, 340, 110, 10, body: hx("D69E94", 0.45), rim: hx("FFE6C8", 0.8), seed: 15)
        c.fill(ell(282, 428, 14, 14), with: .color(hx("FFF1DC")))
        // 远山三层，雾在山间
        ridge(&c, y: 420, waves: [(40, 18), (17, 10), (7, 3)], seed: 21, color: hx("9C819E"), bottom: 470, trees: 20, treeColor: hx("8E7592"))
        band(&c, 410, 450, hx("F4C9AE"), 0.35)
        ridge(&c, y: 444, waves: [(55, 14), (13, 6)], seed: 22, color: hx("7A6890"), bottom: 470, trees: 30, treeColor: hx("6C5B82"))
        // 对岸的村落
        for (rx, rw) in [(CGFloat(300), CGFloat(26)), (334, 20), (360, 30)] {
            c.fill(Path(CGRect(x: rx, y: 452, width: rw, height: 10)), with: .color(hx("5A4C70")))
            roof(&c, rx, rx + rw, 453, 6, hx("4C3F62"), tile: .white.opacity(0.06))
            c.fill(Path(CGRect(x: rx + rw * 0.4, y: 455, width: 3, height: 3)), with: .color(hx("FFD08A")))
        }
        ridge(&c, y: 462, waves: [(70, 4), (19, 2)], seed: 23, color: hx("5E5279"), bottom: 470)
        // 河面
        vgrad(&c, CGRect(x: -20, y: 468, width: 433, height: 530), [(0, hx("EAB89A")), (0.16, hx("C99A97")), (0.5, hx("5C5E8C")), (1, hx("262B52"))])
        // 山的倒影
        var refl = c
        refl.opacity = 0.35
        refl.addFilter(.blur(radius: 2.5))
        refl.translateBy(x: 0, y: 938)
        refl.scaleBy(x: 1, y: -1)
        ridge(&refl, y: 444, waves: [(55, 14), (13, 6)], seed: 22, color: hx("7A6890"), bottom: 472)
        c.fill(Path(CGRect(x: -20, y: 468, width: 433, height: 1.4)), with: .color(hx("FFE1BE", 0.7)))
        band(&c, 470, 500, hx("FFE8D2"), 0.3)
    }

    private func riverLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 天上的星
        var rs = LyRand(71)
        for _ in 0..<40 {
            let x = rs.r(0, 393), y = rs.r(50, 200), r = rs.r(0.4, 1)
            let a = 0.3 + 0.5 * (0.5 + 0.5 * sin(t * Double(rs.r(1, 2.4)) + Double(x)))
            c.fill(ell(x, y, r, r), with: .color(.white.opacity(focus == "stars" ? min(1, a + 0.4) : a)))
        }
        if focus == "sun" { glow(&c, 282, 428, 60, hx("FFF0C8"), 0.55 + 0.2 * sin(t * 2)) }
        // 日光在水面碎成金片
        var rnd = LyRand(72)
        for i in 0..<46 {
            let k = CGFloat(i)
            let y = 474 + k * 7 + rnd.r(-2, 2), spread = 10 + k * 2.2
            let x = 282 + rnd.r(-spread * 0.5, spread * 0.5) + sin(CGFloat(t) * 1.6 + k) * 3
            let w = rnd.r(6, 26) * (1 + k / 40)
            let a = Double(1 - k / 52) * (0.45 + 0.4 * (0.5 + 0.5 * sin(t * 2.2 + Double(k) * 0.9)))
            c.fill(Path(roundedRect: CGRect(x: x - w / 2, y: y, width: w, height: 1.2 + k * 0.03), cornerRadius: 0.6), with: .color(hx("FFECCD").opacity(a)))
        }
        // 水流线：一直往东流
        let flowOn = focus == "flow"
        var r2 = LyRand(73)
        for i in 0..<30 {
            let y = 492 + CGFloat(i) * 11.5, w = r2.r(40, 120), sp = r2.r(8, 18) * (flowOn ? 2.2 : 1)
            let x = (r2.r(0, 520) + CGFloat(t) * sp).truncatingRemainder(dividingBy: 560) - 80
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            var u: CGFloat = 0
            while u < w { u += 4; p.addLine(to: CGPoint(x: x + u, y: y + 2 * sin(u / 14 + CGFloat(t)))) }
            c.stroke(p, with: .color(.white.opacity(flowOn ? 0.32 : 0.16)), lineWidth: 0.8)
        }
        // 远处小舟
        let bx = 60 + CGFloat((t * 2).truncatingRemainder(dividingBy: 360))
        c.fill(poly([CGPoint(x: bx - 12, y: 486), CGPoint(x: bx + 12, y: 486), CGPoint(x: bx + 8, y: 490), CGPoint(x: bx - 8, y: 490)]), with: .color(hx("3C3354")))
        c.fill(ell(bx + 3, 481, 1.8, 1.8), with: .color(hx("3C3354")))
        c.fill(Path(CGRect(x: bx + 2, y: 482, width: 2.4, height: 4)), with: .color(hx("3C3354")))
        var pole = Path(); pole.move(to: CGPoint(x: bx + 4, y: 483)); pole.addLine(to: CGPoint(x: bx + 16, y: 476))
        c.stroke(pole, with: .color(hx("3C3354")), lineWidth: 0.6)
        // 归鸟
        let bk = CGFloat((t * 6).truncatingRemainder(dividingBy: 520))
        for (dx, dy) in [(CGFloat(0), CGFloat(0)), (14, 6), (26, -3), (38, 9)] {
            birdV(&c, 430 - bk + dx, 300 + dy + sin(CGFloat(t) + dx) * 2, 4, CGFloat(sin(t * 8 + Double(dx))), hx("3C3250", 0.75))
        }
        // 点「川」：涟漪一圈圈荡开
        let cx: CGFloat = 262, cy: CGFloat = 586
        let on = focus == "ripples" || focus == "flow"
        for i in 0..<5 {
            let ph = (t * 0.45 + Double(i) / 5).truncatingRemainder(dividingBy: 1)
            let rx = CGFloat(10 + ph * 100)
            let a = (on ? 0.85 : 0.28) * (1 - ph)
            c.stroke(ell(cx, cy, rx, rx * 0.28), with: .color(hx("FFE2A0").opacity(a)), lineWidth: on ? 1.5 : 1)
        }
        if on { glow(&c, cx, cy, 14, hx("FFE196"), 0.7) }
    }

    private func riverBank(_ c: inout GraphicsContext, _ t: Double) {
        var bank = Path()
        bank.move(to: CGPoint(x: -20, y: 612))
        var x: CGFloat = -20
        while x <= 214 { bank.addLine(to: CGPoint(x: x, y: 612 + pow(max(0, x) / 190, 2) * 62 + 3 * sin(x / 9))); x += 4 }
        bank.addLine(to: CGPoint(x: 230, y: 1000)); bank.addLine(to: CGPoint(x: -20, y: 1000)); bank.closeSubpath()
        c.fill(bank, with: .color(hx("2E2945")))
        var rim = Path()
        x = -20
        rim.move(to: CGPoint(x: -20, y: 612))
        while x <= 214 { rim.addLine(to: CGPoint(x: x, y: 612 + pow(max(0, x) / 190, 2) * 62 + 3 * sin(x / 9))); x += 4 }
        c.stroke(rim, with: .color(hx("FFC896", 0.45)), lineWidth: 1.2)
        // 岸边石块
        for (sx, sy, sw) in [(CGFloat(170), CGFloat(668), CGFloat(18)), (196, 690, 12), (150, 700, 22), (30, 640, 14)] {
            c.fill(ell(sx, sy, sw, sw * 0.5), with: .color(hx("3B3555")))
            c.fill(ell(sx - sw * 0.2, sy - sw * 0.2, sw * 0.5, sw * 0.18), with: .color(hx("FFC896", 0.25)))
        }
        pebbles(&c, 40, CGRect(x: 0, y: 640, width: 200, height: 60), [hx("443D60"), hx("4E4670"), hx("3A3454")], seed: 74)
        // 芦苇随风摆
        var rnd = LyRand(75)
        for _ in 0..<26 {
            let x = rnd.r(4, 196), y = 612 + pow(x / 190, 2) * 62 + 2
            let h = rnd.r(18, 46), ph = rnd.r(0, 6.28)
            let bend = rnd.r(-5, 5) + sin(CGFloat(t) * 1.1 + ph) * 4
            var p = Path(); p.move(to: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x + bend, y: y - h), control: CGPoint(x: x + bend * 0.2, y: y - h * 0.6))
            c.stroke(p, with: .color(hx("3E3858")), lineWidth: 1.1)
            if rnd.next() < 0.5 { c.fill(ell(x + bend, y - h - 2, 1.6, 3.4), with: .color(hx("4A4266"))) }
        }
    }

    // MARK: 荒野（陈蔡之间，在陈绝粮）

    private func wildsBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 500), [(0, hx("2A3044")), (0.55, hx("6C6A78")), (0.85, hx("B08E7C")), (1, hx("C49A7E"))])
        glow(&c, 300, 455, 150, hx("F0AA78"), 0.45)
        c.fill(ell(300, 452, 13, 13), with: .color(hx("FFD9B0", 0.9)))
        cloud(&c, 120, 230, 220, 14, body: hx("5A5466", 0.7), rim: hx("E8A882", 0.6), seed: 31)
        cloud(&c, 300, 320, 180, 10, body: hx("6A6070", 0.6), rim: hx("F2B48A", 0.7), seed: 32)
        cloud(&c, 80, 380, 120, 8, body: hx("7E7078", 0.5), rim: hx("F6C29A", 0.6), seed: 33)
        ridge(&c, y: 418, waves: [(60, 16), (22, 7), (8, 2)], seed: 41, color: hx("5A5466"), bottom: 480, trees: 6, treeColor: hx("4E4858"))
        band(&c, 410, 444, hx("D8A88E"), 0.3)
        ridge(&c, y: 438, waves: [(48, 10), (15, 4)], seed: 42, color: hx("4E4A58"), bottom: 480)
        // 山脊上残破的土墙
        for (wx, ww, wh) in [(CGFloat(170), CGFloat(30), CGFloat(8)), (206, 12, 5), (226, 22, 7)] {
            c.fill(Path(CGRect(x: wx, y: 432 - wh, width: ww, height: wh + 6)), with: .color(hx("46414E")))
        }
        ridge(&c, y: 458, waves: [(80, 6), (19, 3)], seed: 43, color: hx("3E3A44"), bottom: 480)
        // 干裂的土地
        vgrad(&c, CGRect(x: -20, y: 470, width: 433, height: 530), [(0, hx("62564B")), (0.5, hx("483F38")), (1, hx("221E1D"))])
        var rnd = LyRand(44)
        for _ in 0..<26 {
            var p = Path()
            var x = rnd.r(-10, 400), y = rnd.r(490, 760)
            p.move(to: CGPoint(x: x, y: y))
            for _ in 0..<4 { x += rnd.r(-14, 14); y += rnd.r(-3, 5); p.addLine(to: CGPoint(x: x, y: y)) }
            c.stroke(p, with: .color(.black.opacity(0.22)), lineWidth: 0.6)
        }
        // 车辙伸向远方
        for side in [CGFloat(-1), 1] {
            var p = Path()
            p.move(to: CGPoint(x: 210 + side * 3, y: 472))
            p.addQuadCurve(to: CGPoint(x: 170 + side * 60, y: 860), control: CGPoint(x: 240 + side * 14, y: 620))
            c.stroke(p, with: .color(.black.opacity(0.18)), lineWidth: 2)
        }
        pebbles(&c, 70, CGRect(x: -10, y: 480, width: 413, height: 260), [hx("6A5E52"), hx("564C44"), hx("7A6C5E")], seed: 45, rmin: 0.6, rmax: 3.4)
        tufts(&c, 50, CGRect(x: -10, y: 476, width: 413, height: 260), hx("9C8A62", 0.8), seed: 46, hmin: 3, hmax: 10)
        // 枯树
        func branch(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ l: CGFloat, _ w: CGFloat, _ depth: Int) {
            guard depth > 0, l > 5 else { return }
            let x2 = x + l * cos(a), y2 = y - l * sin(a)
            var p = Path(); p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x2, y: y2))
            c.stroke(p, with: .color(hx("2A2426")), style: StrokeStyle(lineWidth: w, lineCap: .round))
            branch(x2, y2, a + 0.45, l * 0.68, w * 0.62, depth - 1)
            branch(x2, y2, a - 0.5, l * 0.62, w * 0.6, depth - 1)
        }
        branch(46, 500, 84 * .pi / 180, 70, 6, 6)
        // 破车：车轮、车辕
        c.stroke(ell(323, 463, 23, 23), with: .color(hx("3A302C")), lineWidth: 3.5)
        for k in stride(from: 0, to: 360, by: 45) where k != 90 && k != 135 {
            let a = CGFloat(k) * .pi / 180
            var sp = Path(); sp.move(to: CGPoint(x: 323, y: 463)); sp.addLine(to: CGPoint(x: 323 + 21 * cos(a), y: 463 + 21 * sin(a)))
            c.stroke(sp, with: .color(hx("3A302C")), lineWidth: 2)
        }
        var shaft = Path(); shaft.move(to: CGPoint(x: 330, y: 486)); shaft.addLine(to: CGPoint(x: 392, y: 468))
        c.stroke(shaft, with: .color(hx("3A302C")), lineWidth: 4)
        c.fill(Path(CGRect(x: 340, y: 474, width: 44, height: 8)), with: .color(hx("3A302C", 0.9)))
        // 冷灶空锅
        for sx in [CGFloat(128), 146, 164] { c.fill(ell(sx, 509, 8, 5), with: .color(hx("4A443E"))) }
        var pot = Path()
        pot.addArc(center: CGPoint(x: 146, y: 495), radius: 18, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        pot.closeSubpath()
        c.fill(pot, with: .color(hx("2B2726")))
        c.fill(Path(CGRect(x: 126, y: 493.5, width: 40, height: 3)), with: .color(hx("3B3634")))
        // 地上的竹简与行囊
        for i in 0..<6 { c.fill(Path(CGRect(x: 40 + CGFloat(i) * 5, y: 560, width: 4, height: 18)), with: .color(hx("A68A5C"))) }
        c.fill(Path(CGRect(x: 40, y: 566, width: 30, height: 1.4)), with: .color(hx("5A4430")))
        c.fill(ell(362, 560, 20, 11), with: .color(hx("6E5E4E")))
        c.fill(ell(362, 552, 6, 4), with: .color(hx("5A4C3E")))
    }

    private func wildsLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 风卷尘土
        var rnd = LyRand(81)
        for _ in 0..<40 {
            let y = rnd.r(470, 700), sp = rnd.r(8, 22), ph = rnd.r(0, 400)
            let x = (ph + CGFloat(t) * sp).truncatingRemainder(dividingBy: 440) - 20
            let a = 0.15 + 0.2 * (0.5 + 0.5 * sin(t + Double(ph)))
            c.fill(ell(x, y + sin(CGFloat(t) * 2 + ph) * 3, 1.4, 0.7), with: .color(hx("E8C8A8").opacity(a)))
        }
        // 乌鸦
        let k = CGFloat((t * 9).truncatingRemainder(dividingBy: 560))
        for (dx, dy) in [(CGFloat(0), CGFloat(0)), (18, 8), (34, -4)] {
            birdV(&c, -40 + k + dx, 250 + dy + sin(CGFloat(t) * 1.2 + dx) * 4, 6, CGFloat(sin(t * 6 + Double(dx))), hx("1E1A1E", 0.85))
        }
        if focus == "pot" { glow(&c, 146, 495, 40, hx("BFD4FF"), 0.35) }
        if focus == "land" { glow(&c, 200, 460, 120, hx("FFD6A0"), 0.25 + 0.1 * sin(t * 2)) }
        if focus == "followers" { glow(&c, 245, 510, 60, hx("FFE0B0"), 0.3) }
    }
}

// MARK: - 人物：圆头卡通，会呼吸、眨眼、说话

let lySkin = Color(red: 0.953, green: 0.835, blue: 0.71)

func lyDrawFigure(_ c: inout GraphicsContext, _ f: LyFigure, t: Double, talking: Bool) {
    let h = f.h, x = f.x, foot = f.foot, face = f.face
    let seed = Double(x) * 0.37
    let breath = CGFloat(sin(t * 1.6 + seed)) * 0.006 * h
    func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        CGPoint(x: x + u * h * face, y: foot + v * h - (v < -0.25 ? breath : 0))
    }
    func shape(_ pts: [(CGFloat, CGFloat)]) -> Path { poly(pts.map { pt($0.0, $0.1) }) }
    let ink = Color(red: 0.157, green: 0.125, blue: 0.118)
    c.fill(ell(x, foot, 0.3 * h, 0.035 * h), with: .color(.black.opacity(0.22)))
    let neck: CGFloat, belt: CGFloat, headY: CGFloat
    if f.sit {
        c.fill(shape([(-0.08, -0.52), (0.08, -0.52), (0.2, -0.46), (0.26, -0.22), (0.36, -0.06), (0.36, 0), (-0.36, 0), (-0.36, -0.06), (-0.26, -0.22), (-0.2, -0.46)]), with: .color(f.robe))
        c.fill(shape([(-0.36, -0.03), (0.36, -0.03), (0.36, 0), (-0.36, 0)]), with: .color(f.trim))
        neck = -0.52; belt = -0.24; headY = -0.64
    } else {
        c.fill(shape([(-0.08, -0.63), (0.08, -0.63), (0.19, -0.57), (0.22, -0.35), (0.27, -0.02), (0.25, 0), (-0.25, 0), (-0.27, -0.02), (-0.22, -0.35), (-0.19, -0.57)]), with: .color(f.robe))
        c.fill(shape([(-0.265, -0.035), (0.265, -0.035), (0.25, 0), (-0.25, 0)]), with: .color(f.trim))
        neck = -0.63; belt = -0.33; headY = -0.76
    }
    // 布料的明暗：一侧淡淡的阴影
    var shade = c
    shade.opacity = 0.12
    shade.fill(shape(f.sit ? [(0.02, -0.5), (0.2, -0.46), (0.26, -0.22), (0.36, -0.06), (0.36, 0), (0.06, 0)] : [(0.02, -0.6), (0.19, -0.57), (0.22, -0.35), (0.27, -0.02), (0.25, 0), (0.05, 0)]), with: .color(.black))
    // 交领右衽
    c.fill(shape([(-0.08, neck), (0, neck + 0.12), (0.08, neck), (0.045, neck), (0, neck + 0.07), (-0.045, neck)]), with: .color(f.trim))
    var lapel = Path(); lapel.move(to: pt(0.06, neck + 0.005)); lapel.addLine(to: pt(-0.04, neck + 0.14))
    c.stroke(lapel, with: .color(f.trim), lineWidth: 0.012 * h)
    let bw: CGFloat = f.sit ? 0.25 : 0.205
    c.fill(shape([(-bw, belt - 0.018), (bw, belt - 0.018), (bw, belt + 0.018), (-bw, belt + 0.018)]), with: .color(f.trim))
    // 袖与手
    let sleeve = f.robe.mix(with: .black, by: 0.08)
    switch f.pose {
    case .bow:
        for s in [CGFloat(-1), 1] {
            c.fill(shape([(s * 0.17, neck + 0.05), (s * 0.24, neck + 0.2), (s * 0.2, belt + 0.07), (s * 0.03, belt + 0.02), (s * 0.05, belt - 0.04), (s * 0.12, neck + 0.1)]), with: .color(sleeve))
        }
        let hp = pt(0, belt - 0.012)
        c.fill(ell(hp.x, hp.y, 0.045 * h, 0.037 * h), with: .color(lySkin))
    case .speak:
        let lift = talking ? CGFloat(sin(t * 5)) * 0.025 : 0
        c.fill(shape([(-0.17, neck + 0.05), (-0.24, neck + 0.2), (-0.2, belt + 0.07), (-0.03, belt + 0.02), (-0.05, belt - 0.04), (-0.12, neck + 0.1)]), with: .color(sleeve))
        c.fill(shape([(0.15, neck + 0.04), (0.24, neck + 0.06), (0.38, neck - lift), (0.37, neck - 0.06 - lift), (0.26, neck - 0.02), (0.13, neck)]), with: .color(sleeve))
        let hp = pt(0.36, neck - 0.04 - lift)
        c.fill(ell(hp.x, hp.y, 0.04 * h, 0.04 * h), with: .color(lySkin))
    case .gaze:
        for s in [CGFloat(-1), 1] {
            c.fill(shape([(s * 0.17, neck + 0.05), (s * 0.23, neck + 0.22), (s * 0.2, belt + 0.05), (s * 0.1, neck + 0.12)]), with: .color(sleeve))
        }
    }
    // 头
    let hr = 0.125 * h
    let bob = talking ? CGFloat(sin(t * 6)) * 0.006 * h : 0
    let hc = CGPoint(x: x, y: foot + headY * h - breath - bob)
    c.fill(ell(hc.x, hc.y, hr, hr), with: .color(lySkin))
    let hair = LyCast.hair
    var cap = Path()
    let cy = hc.y - hr * 0.4, rx = hr * 1.03, ry = hr * 0.66
    cap.move(to: CGPoint(x: hc.x - rx, y: cy))
    for k in stride(from: 180, through: 360, by: 10) {
        let a = CGFloat(k) * .pi / 180
        cap.addLine(to: CGPoint(x: hc.x + rx * cos(a), y: cy + ry * sin(a)))
    }
    cap.closeSubpath()
    c.fill(cap, with: .color(hair))
    c.fill(ell(hc.x - hr * 0.92, hc.y - hr * 0.1, hr * 0.14, hr * 0.32), with: .color(hair))
    c.fill(ell(hc.x + hr * 0.92, hc.y - hr * 0.1, hr * 0.14, hr * 0.32), with: .color(hair))
    if f.crown {
        c.fill(Path(roundedRect: CGRect(x: hc.x - 0.05 * h, y: hc.y - 0.2 * h, width: 0.1 * h, height: 0.1 * h), cornerRadius: 0.02 * h), with: .color(f.trim))
        var pin = Path(); pin.move(to: CGPoint(x: hc.x - 0.09 * h, y: hc.y - 0.16 * h)); pin.addLine(to: CGPoint(x: hc.x + 0.09 * h, y: hc.y - 0.16 * h))
        c.stroke(pin, with: .color(Color(red: 0.79, green: 0.64, blue: 0.29)), style: StrokeStyle(lineWidth: 0.014 * h, lineCap: .round))
    } else {
        c.fill(ell(hc.x, hc.y - 0.15 * h, 0.05 * h, 0.05 * h), with: .color(hair))
        if let b = f.band { c.fill(Path(CGRect(x: hc.x - hr, y: hc.y - 0.06 * h, width: hr * 2, height: 0.025 * h)), with: .color(b)) }
    }
    // 眼睛：每四五秒眨一次
    let ex = 0.045 * h, ey = hc.y + 0.012 * h, off = 0.02 * h * face
    let blink = (t + seed).truncatingRemainder(dividingBy: 4.3) < 0.13
    for s in [CGFloat(-1), 1] {
        c.fill(ell(hc.x + s * ex + off, ey, 0.012 * h, blink ? 0.002 * h : 0.014 * h), with: .color(ink))
        if !blink { c.fill(ell(hc.x + s * ex + off + 0.004 * h, ey - 0.005 * h, 0.0035 * h, 0.0035 * h), with: .color(.white.opacity(0.85))) }
        c.fill(ell(hc.x + s * ex * 1.45 + off, ey + 0.04 * h, 0.022 * h, 0.01 * h), with: .color(Color(red: 0.94, green: 0.59, blue: 0.55).opacity(0.35)))
    }
    let mouthOpen = talking && (t * 6).truncatingRemainder(dividingBy: 2) < 1
    let mc = Color(red: 0.47, green: 0.24, blue: 0.2)
    if f.beard {
        let bc = Color(red: 0.91, green: 0.894, blue: 0.863)
        let sway = CGFloat(sin(t * 1.2 + seed)) * 0.006 * h
        c.fill(poly([CGPoint(x: hc.x - 0.06 * h + off, y: hc.y + 0.075 * h), CGPoint(x: hc.x + 0.06 * h + off, y: hc.y + 0.075 * h),
                     CGPoint(x: hc.x + 0.035 * h + off + sway, y: hc.y + 0.26 * h), CGPoint(x: hc.x + off + sway, y: hc.y + 0.3 * h + (mouthOpen ? 0.01 * h : 0)),
                     CGPoint(x: hc.x - 0.035 * h + off + sway, y: hc.y + 0.26 * h)]), with: .color(bc))
        c.fill(ell(hc.x + off, hc.y + 0.072 * h, 0.055 * h, 0.018 * h), with: .color(bc))
        if mouthOpen { c.fill(ell(hc.x + off, hc.y + 0.09 * h, 0.014 * h, 0.008 * h), with: .color(mc)) }
    } else if mouthOpen {
        c.fill(ell(hc.x + off, hc.y + 0.06 * h, 0.018 * h, 0.016 * h), with: .color(mc))
    } else {
        var m = Path()
        m.addArc(center: CGPoint(x: hc.x + off, y: hc.y + 0.045 * h), radius: 0.025 * h, startAngle: .degrees(25), endAngle: .degrees(155), clockwise: false)
        c.stroke(m, with: .color(mc), style: StrokeStyle(lineWidth: 0.01 * h, lineCap: .round))
    }
    // 琴：横在膝上
    if f.qin {
        let r = CGRect(x: x - 0.47 * h, y: foot - 0.333 * h, width: 0.853 * h, height: 0.08 * h)
        c.fill(Path(roundedRect: r, cornerRadius: 0.025 * h), with: .color(Color(red: 0.35, green: 0.23, blue: 0.15)))
        for k in 0..<5 {
            var s = Path(); let y = r.minY + r.height * (0.25 + CGFloat(k) * 0.12)
            s.move(to: CGPoint(x: r.minX + 4, y: y)); s.addLine(to: CGPoint(x: r.maxX - 4, y: y))
            c.stroke(s, with: .color(Color(red: 0.92, green: 0.86, blue: 0.75).opacity(0.55)), lineWidth: 0.35)
        }
        for k in 0..<7 { c.fill(ell(r.minX + 10 + CGFloat(k) * r.width * 0.12, r.minY + 1.2, 0.7, 0.7), with: .color(.white.opacity(0.7))) }
    }
}
