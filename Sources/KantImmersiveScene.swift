import SwiftUI

// MARK: - 《纯粹理性批判》沉浸模式：场景与人物的绘制
//
// 和《论语》沉浸模式一样画在 393 × 852 的参考画布上，按屏幕等比铺满。
// 后景只画一次；动态层（星光、行星、水光、齿轮、灯火）每秒最多 30 帧；前景是人物与身边的器物。
// 人物是 18 世纪的卡通造型：扑粉假发、脑后缎带小辫、长外套、马甲、及膝裤、白长袜、扣鞋。

struct KiFit {
    let scale: CGFloat
    let ox: CGFloat
    let oy: CGFloat
    /// 整幅场景往上提一点，人物和地面露在字幕板上方
    static let lift: CGFloat = 40
    init(_ size: CGSize, margin: CGFloat = 14) {
        let s = max((size.width + margin * 2) / 393, (size.height + margin * 2) / 852)
        scale = s
        ox = (size.width - 393 * s) / 2
        oy = (size.height - 852 * s) / 2 - KiFit.lift * s
    }
    func point(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy + p.y * scale) }
    func rect(_ r: CGRect) -> CGRect { CGRect(origin: point(r.origin), size: CGSize(width: r.width * scale, height: r.height * scale)) }
    func apply(_ c: inout GraphicsContext) { c.translateBy(x: ox, y: oy); c.scaleBy(x: scale, y: scale) }
}

fileprivate func hx(_ s: String, _ a: Double = 1) -> Color {
    let v = UInt32(s, radix: 16) ?? 0
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255).opacity(a)
}

fileprivate func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
    Color(red: r / 255, green: g / 255, blue: b / 255).opacity(a)
}

fileprivate func ell(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
}

fileprivate func poly(_ pts: [CGPoint]) -> Path {
    var p = Path(); p.addLines(pts); p.closeSubpath(); return p
}

fileprivate func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

fileprivate func fillBox(_ c: inout GraphicsContext, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ color: Color) {
    c.fill(Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)), with: .color(color))
}

fileprivate func seg(_ c: inout GraphicsContext, _ pts: [CGPoint], _ color: Color, _ w: CGFloat) {
    var p = Path(); p.addLines(pts)
    c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
}

fileprivate func vgrad(_ c: inout GraphicsContext, _ r: CGRect, _ stops: [(CGFloat, Color)]) {
    let g = Gradient(stops: stops.map { Gradient.Stop(color: $0.1, location: $0.0) })
    c.fill(Path(r), with: .linearGradient(g, startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)))
}

fileprivate func glow(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color, _ a: Double) {
    let g = Gradient(stops: [.init(color: color.opacity(a), location: 0), .init(color: color.opacity(a * 0.45), location: 0.35), .init(color: color.opacity(0), location: 1)])
    c.fill(ell(x, y, r, r), with: .radialGradient(g, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
}

fileprivate func birdV(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ flap: CGFloat, _ color: Color) {
    var p = Path()
    p.move(to: CGPoint(x: x - s, y: y - s * 0.35 * flap))
    p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - s * 0.45, y: y - s * 0.5 * flap))
    p.addQuadCurve(to: CGPoint(x: x + s, y: y - s * 0.35 * flap), control: CGPoint(x: x + s * 0.45, y: y - s * 0.5 * flap))
    c.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: max(0.8, s * 0.22), lineCap: .round))
}

fileprivate func tufts(_ c: inout GraphicsContext, _ n: Int, _ r: CGRect, _ color: Color, seed: UInt64, hmin: CGFloat = 2, hmax: CGFloat = 7) {
    var rnd = LyRand(seed)
    for _ in 0..<n {
        let x = rnd.r(r.minX, r.maxX), y = rnd.r(r.minY, r.maxY)
        let s = (y - r.minY) / max(1, r.height) * 0.7 + 0.5
        for _ in 0..<4 {
            let a = rnd.r(-0.6, 0.6), h = rnd.r(hmin, hmax) * s
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addQuadCurve(to: CGPoint(x: x + sin(a) * h, y: y - h), control: CGPoint(x: x + sin(a) * h * 0.2, y: y - h * 0.6))
            c.stroke(p, with: .color(color), lineWidth: 0.7)
        }
    }
}

/// 上半个椭圆（PIL 的 chord 180°→360°）
fileprivate func upperHalf(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: cx - rx, y: cy))
    for k in stride(from: 180, through: 360, by: 10) {
        let a = CGFloat(k) * .pi / 180
        p.addLine(to: CGPoint(x: cx + rx * cos(a), y: cy + ry * sin(a)))
    }
    p.closeSubpath()
    return p
}

/// 齿轮：rot 为弧度
fileprivate func gear(_ c: inout GraphicsContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ n: Int, _ col: Color, _ inner: Color, rot: Double) {
    var pts: [CGPoint] = []
    for k in 0..<(n * 4) {
        let a = rot + Double(k) * .pi * 2 / Double(n * 4)
        let rr = r + ((k % 4 == 1 || k % 4 == 2) ? 5 : 0)
        pts.append(CGPoint(x: cx + rr * CGFloat(cos(a)), y: cy + rr * CGFloat(sin(a))))
    }
    c.fill(poly(pts), with: .color(col))
    c.fill(ell(cx, cy, r * 0.72, r * 0.72), with: .color(inner))
    for k in 0..<5 {
        let a = rot + Double(k) * .pi * 2 / 5
        seg(&c, [P(cx, cy), P(cx + r * 0.7 * CGFloat(cos(a)), cy + r * 0.7 * CGFloat(sin(a)))], col, r * 0.14)
    }
    c.fill(ell(cx, cy, r * 0.2, r * 0.2), with: .color(col))
    c.fill(ell(cx, cy, r * 0.08, r * 0.08), with: .color(hx("0E1430")))
}

// MARK: - 场景

struct KiPainter {
    let section: KiSection

    func back(_ c: inout GraphicsContext) {
        switch section.setting {
        case .rooftop: rooftopBack(&c)
        case .study: studyBack(&c)
        case .avenue: avenueBack(&c)
        case .hall: hallBack(&c)
        case .split: splitBack(&c)
        }
    }

    func live(_ c: inout GraphicsContext, t: Double, focus: String?) {
        switch section.setting {
        case .rooftop: rooftopLive(&c, t, focus)
        case .study: studyLive(&c, t, focus)
        case .avenue: avenueLive(&c, t, focus)
        case .hall: hallLive(&c, t, focus)
        case .split: splitLive(&c, t, focus)
        }
    }

    func front(_ c: inout GraphicsContext, t: Double, talking: String?, focus: String?) {
        for f in section.figures { kiDrawFigure(&c, f, t: t, talking: talking == f.name) }
        if section.setting == .hall { lectern(&c, t) }
    }

    // MARK: 柯尼斯堡的夜（哥白尼式革命）

    private func rooftopBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 980), [(0, hx("070B22")), (0.35, hx("16204A")), (0.62, hx("3A3E78")), (0.78, hx("6B5C8E")), (1, hx("2A2440"))])
        var milky = c
        milky.addFilter(.blur(radius: 18))
        milky.fill(poly([P(-20, 420), P(413, 90), P(413, 170), P(-20, 500)]), with: .color(rgb(190, 200, 255, 0.11)))
        var rnd = LyRand(3)
        for _ in 0..<220 {
            let k = rnd.r(0, 1), x = k * 393, y = 460 - k * 330 + rnd.r(-34, 34), r = rnd.r(0.3, 0.8)
            c.fill(ell(x, y, r, r), with: .color(rgb(235, 235, 255, Double(rnd.r(0.3, 0.8)))))
        }
        for _ in 0..<160 {
            let x = rnd.r(0, 393), y = rnd.r(60, 470), r = rnd.r(0.3, 0.9)
            c.fill(ell(x, y, r, r), with: .color(.white.opacity(Double(rnd.r(0.3, 0.8)))))
        }
        // 远处的低丘
        var hill = Path()
        hill.move(to: P(-20, 560))
        var x: CGFloat = -20
        while x <= 413 { hill.addLine(to: P(x, 470 - 5 * sin(x / 60) - 2 * sin(x / 20))); x += 4 }
        hill.addLine(to: P(413, 560)); hill.closeSubpath()
        c.fill(hill, with: .color(hx("2A2748")))
        // 城堡塔
        let dark = hx("221F3C")
        fillBox(&c, 28, 368, 62, 520, dark)
        c.fill(poly([P(24, 370), P(45, 318), P(66, 370)]), with: .color(dark))
        fillBox(&c, 40, 300, 50, 320, dark)
        for yy in [390.0, 420, 450] { fillBox(&c, 42, CGFloat(yy), 48, CGFloat(yy) + 10, rgb(255, 200, 120, 0.8)) }
        // 大教堂与钟
        let cath = hx("24213F")
        fillBox(&c, 300, 400, 360, 520, cath)
        c.fill(poly([P(300, 402), P(330, 372), P(360, 402)]), with: .color(cath))
        fillBox(&c, 316, 330, 344, 402, cath)
        c.fill(poly([P(312, 332), P(330, 286), P(348, 332)]), with: .color(cath))
        c.fill(ell(330, 351, 7, 7), with: .color(rgb(255, 214, 150, 0.7)))
        seg(&c, [P(330, 346), P(330, 351), P(334, 351)], cath, 1)
        // 阶梯山墙的房子
        let houses: [(CGFloat, CGFloat, CGFloat, String)] = [(62, 34, 60, "2E2A4C"), (96, 28, 74, "332E52"), (124, 36, 56, "2B2848"), (160, 30, 80, "312C50"),
                                                              (190, 40, 62, "2C2949"), (230, 32, 70, "342F54"), (262, 38, 58, "2D2A4A"), (360, 34, 64, "2F2B4E")]
        var lights: [CGPoint] = []
        for (i, hs) in houses.enumerated() {
            let (x0, w, h, col) = hs
            let base: CGFloat = 520
            c.fill(poly([P(x0, base), P(x0, base - h), P(x0 + w / 2, base - h - w * 0.55), P(x0 + w, base - h), P(x0 + w, base)]), with: .color(hx(col)))
            for k in 0..<3 {
                let sx = x0 + w * (0.1 + CGFloat(k) * 0.13), sy = base - h - w * 0.55 * CGFloat(k + 1) / 4
                fillBox(&c, sx, sy - 3, sx + 3, sy, hx(col))
            }
            var wr = LyRand(UInt64(i + 1))
            for row in 0..<Int(h / 12) {
                for cx in 0..<Int(w / 9) where wr.next() < 0.45 {
                    let wx = x0 + 4 + CGFloat(cx) * 9, wy = base - h + 6 + CGFloat(row) * 12
                    lights.append(P(wx + 2, wy + 3))
                    fillBox(&c, wx, wy, wx + 4, wy + 6, rgb(255, 205, 130, 0.9))
                }
            }
        }
        var halo = c
        halo.addFilter(.blur(radius: 3))
        for l in lights { halo.fill(ell(l.x, l.y, 6, 6), with: .color(rgb(255, 190, 110, 0.24))) }
        // 普列戈尔河
        vgrad(&c, CGRect(x: -20, y: 520, width: 433, height: 40), [(0, hx("3A3A6A")), (1, hx("1C1A34"))])
        // 屋顶平台：栏杆与望远镜
        vgrad(&c, CGRect(x: -20, y: 548, width: 433, height: 320), [(0, hx("3B3046")), (1, hx("17121E"))])
        fillBox(&c, -20, 540, 413, 550, hx("4C3E58"))
        var bx: CGFloat = -10
        while bx < 413 {
            c.fill(Path(roundedRect: CGRect(x: bx, y: 512, width: 7, height: 28), cornerRadius: 3), with: .color(hx("3E3350")))
            c.fill(ell(bx + 3.5, 527, 4.5, 5), with: .color(hx("3E3350")))
            bx += 16
        }
        fillBox(&c, -20, 506, 413, 514, hx("4C3E58"))
        seg(&c, [P(-20, 506), P(413, 506)], rgb(255, 214, 150, 0.27), 1)
        let tx: CGFloat = 270, ty: CGFloat = 470
        let leg = hx("2A2026")
        seg(&c, [P(tx, ty), P(tx - 22, 548)], leg, 2.2)
        seg(&c, [P(tx, ty), P(tx + 20, 548)], leg, 2.2)
        seg(&c, [P(tx, ty), P(tx + 2, 548)], leg, 2)
        c.fill(poly([P(tx - 30, ty + 14), P(tx + 44, ty - 40), P(tx + 50, ty - 32), P(tx - 24, ty + 22)]), with: .color(hx("B8893A")))
        seg(&c, [P(tx - 27, ty + 18), P(tx + 47, ty - 36)], rgb(255, 236, 180, 0.6), 0.8)
        c.fill(ell(tx + 49, ty - 36, 7, 8), with: .color(hx("8A6224")))
        c.fill(ell(tx, ty + 1, 6, 5), with: .color(hx("5A4020")))
    }

    private func rooftopLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 一闪一闪的亮星
        var rnd = LyRand(16)
        for i in 0..<16 {
            let x = rnd.r(10, 383), y = rnd.r(70, 380)
            let a = 0.45 + 0.4 * sin(t * (0.8 + Double(i % 5) * 0.3) + Double(i))
            glow(&c, x, y, 4, rgb(220, 230, 255), a * 0.6)
            c.fill(ell(x, y, 1.1, 1.1), with: .color(.white.opacity(0.6 + a * 0.4)))
        }
        // 日心：太阳不动，行星绕着转；第三圈是地球，也就是「观者」
        let sx: CGFloat = 238, sy: CGFloat = 300
        let orbitOn = focus == "orbit"
        glow(&c, sx, sy, orbitOn ? 86 : 70, rgb(255, 190, 110), orbitOn ? 0.4 : 0.28)
        glow(&c, sx, sy, 22, rgb(255, 220, 150), 0.8)
        c.fill(ell(sx, sy, 11, 11), with: .color(rgb(255, 236, 190)))
        let rings: [(CGFloat, Double, String, CGFloat)] = [(36, 40, "C9B8A6", 2.2), (58, 200, "E8C890", 3), (84, 310, "7FB0E8", 3.4), (112, 120, "E07A5A", 2.8), (150, 250, "D9B890", 6)]
        for (i, ring) in rings.enumerated() {
            let (rx, a0, pc, pr) = ring
            let ry = rx * 0.36
            let earth = i == 2
            c.stroke(ell(sx, sy, rx, ry), with: .color(rgb(255, 214, 150, earth ? (orbitOn ? 0.95 : 0.66) : 0.35)), lineWidth: earth ? (orbitOn ? 1.8 : 1.3) : 0.8)
            let speed = 0.5 / pow(Double(rx) / 36, 1.5)
            let a = (a0 * .pi / 180) + t * speed
            let px = sx + rx * CGFloat(cos(a)), py = sy + ry * CGFloat(sin(a))
            if earth && orbitOn { glow(&c, px, py, 12, rgb(127, 176, 232), 0.7) }
            c.fill(ell(px, py, pr, pr), with: .color(hx(pc)))
            if earth { c.fill(ell(px + 6, py - 5, 1.1, 1.1), with: .color(rgb(230, 230, 230))) }
            if i == 4 { c.stroke(ell(px, py, 11, 2), with: .color(rgb(230, 210, 170, 0.8)), lineWidth: 0.8) }
        }
        // 河面的灯影
        var r2 = LyRand(40)
        for k in 0..<40 {
            let x = r2.r(0, 393), y = r2.r(522, 546), w = r2.r(6, 24)
            let a = 0.25 + 0.25 * sin(t * 1.4 + Double(k) * 0.9)
            seg(&c, [P(x, y), P(x + w, y)], rgb(255, 205, 130, a), 0.8)
        }
    }

    // MARK: 书房（分析与综合）

    private func studyBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 580), [(0, hx("5A4636")), (0.5, hx("7A604A")), (1, hx("8C6E52"))])
        var x: CGFloat = 0
        while x < 393 {
            c.stroke(Path(CGRect(x: x + 6, y: 420, width: 54, height: 120)), with: .color(rgb(40, 26, 18, 0.27)), lineWidth: 1.2)
            x += 66
        }
        fillBox(&c, -20, 410, 413, 418, hx("5A4030"))
        // 窗与窗外的柯尼斯堡
        let w0: CGFloat = 236, h0: CGFloat = 236, w1: CGFloat = 376, h1: CGFloat = 400
        vgrad(&c, CGRect(x: w0, y: h0, width: w1 - w0, height: h1 - h0), [(0, hx("9CC0E0")), (0.7, hx("E8DCC0")), (1, hx("F2E2C4"))])
        var cl = c
        cl.addFilter(.blur(radius: 2))
        for (cx, cy, rx) in [(270.0, 272.0, 20.0), (292, 266, 24), (316, 272, 18)] { cl.fill(ell(CGFloat(cx), CGFloat(cy), CGFloat(rx), 8), with: .color(.white.opacity(0.8))) }
        fillBox(&c, 300, 320, 322, 400, hx("9A8A86"))
        c.fill(poly([P(296, 322), P(311, 280), P(326, 322)]), with: .color(hx("8A7A78")))
        let gables: [(CGFloat, CGFloat, CGFloat, String)] = [(238, 26, 40, "B8A49A"), (264, 22, 52, "A89488"), (326, 28, 46, "B09C90"), (352, 26, 38, "A49084")]
        for (gx, gw, gh, col) in gables {
            c.fill(poly([P(gx, 400), P(gx, 400 - gh), P(gx + gw / 2, 400 - gh - gw * 0.5), P(gx + gw, 400 - gh), P(gx + gw, 400)]), with: .color(hx(col)))
            for k in 0..<3 { fillBox(&c, gx + 4 + CGFloat(k) * 7, 400 - gh + 8, gx + 7 + CGFloat(k) * 7, 400 - gh + 13, hx("6E5E58")) }
        }
        let lc = hx("3A2A20")
        for i in 1..<3 { let lx = w0 + (w1 - w0) * CGFloat(i) / 3; seg(&c, [P(lx, h0), P(lx, h1)], lc, 2.4) }
        for i in 1..<4 { let ly = h0 + (h1 - h0) * CGFloat(i) / 4; seg(&c, [P(w0, ly), P(w1, ly)], lc, 2.4) }
        c.stroke(Path(CGRect(x: w0 - 2, y: h0 - 2, width: w1 - w0 + 4, height: h1 - h0 + 4)), with: .color(lc), lineWidth: 6)
        fillBox(&c, w0 - 12, h1 + 4, w1 + 12, h1 + 10, hx("5A4030"))
        // 书架
        fillBox(&c, 10, 236, 190, 410, hx("3E2C20"))
        var rnd = LyRand(7)
        let spines = ["7A2E2A", "2E4A5A", "6A5A2A", "4A3A5A", "8A6A3A", "3A5A3A", "A0784A"]
        for row in 0..<4 {
            let by = 270 + CGFloat(row) * 36
            fillBox(&c, 10, by, 190, by + 4, hx("2A1C14"))
            var bx: CGFloat = 16
            while bx < 182 {
                let w = rnd.r(5, 11), h = rnd.r(22, 30)
                let col = hx(spines[Int(rnd.next() * Double(spines.count)) % spines.count])
                if rnd.next() < 0.1 {
                    c.fill(poly([P(bx, by), P(bx + h * 0.4, by - h * 0.95), P(bx + h * 0.4 + w, by - h * 0.95), P(bx + w, by)]), with: .color(col))
                    bx += h * 0.4 + w + 2
                    continue
                }
                fillBox(&c, bx, by - h, bx + w, by, col)
                seg(&c, [P(bx + 1, by - h + 4), P(bx + w - 1, by - h + 4)], rgb(230, 200, 120, 0.6), 0.6)
                seg(&c, [P(bx + 1, by - 6), P(bx + w - 1, by - 6)], rgb(230, 200, 120, 0.6), 0.6)
                bx += w + rnd.r(0.5, 2)
            }
        }
        // 墙上唯一的画像：卢梭
        fillBox(&c, 206, 252, 228, 282, hx("C9A24A"))
        fillBox(&c, 209, 255, 225, 279, hx("4A3A30"))
        c.fill(ell(217, 263.5, 4, 4.5), with: .color(hx("E8C8A8")))
        c.fill(upperHalf(217, 274, 6, 8), with: .color(hx("6A4A3A")))
        // 地板、地毯、书桌
        vgrad(&c, CGRect(x: -20, y: 540, width: 433, height: 440), [(0, hx("7A5A40")), (1, hx("3A2A20"))])
        for i in 0..<12 {
            let fx = CGFloat(i * 40 - 40)
            seg(&c, [P(196 + (fx - 196) * 0.6, 542), P(196 + (fx - 196) * 2.4, 860)], .black.opacity(0.16), 0.8)
        }
        fillBox(&c, -20, 536, 413, 544, hx("5A4030"))
        c.fill(ell(195, 549, 145, 21), with: .color(hx("7A3A32")))
        c.stroke(ell(195, 549, 135, 16), with: .color(hx("C9A24A")), lineWidth: 1.2)
        fillBox(&c, 238, 470, 370, 482, hx("5A3424"))
        fillBox(&c, 246, 482, 254, 560, hx("4A2A1C"))
        fillBox(&c, 354, 482, 362, 560, hx("4A2A1C"))
        seg(&c, [P(238, 470), P(370, 470)], rgb(255, 210, 160, 0.35), 1)
        c.fill(ell(346, 444, 16, 16), with: .color(hx("6A8A9A")))
        c.fill(ell(342, 443, 8, 9), with: .color(hx("A89A6A")))
        var arc = Path(); arc.addArc(center: P(346, 444), radius: 20, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
        c.stroke(arc, with: .color(hx("C9A24A")), lineWidth: 1.6)
        fillBox(&c, 344, 460, 348, 470, hx("C9A24A"))
        fillBox(&c, 256, 456, 300, 470, hx("E8DCC0"))
        seg(&c, [P(278, 456), P(278, 470)], rgb(120, 100, 80, 0.8), 0.6)
        for k in 0..<5 {
            let ly = 459 + CGFloat(k) * 2.4
            seg(&c, [P(260, ly), P(275, ly)], rgb(80, 70, 60, 0.6), 0.4)
            seg(&c, [P(281, ly), P(296, ly)], rgb(80, 70, 60, 0.6), 0.4)
        }
        c.fill(ell(310, 465, 6, 5), with: .color(hx("1A1A22")))
        seg(&c, [P(310, 462), P(326, 430)], rgb(250, 250, 245), 1.2)
        c.fill(poly([P(318, 446), P(332, 424), P(326, 444)]), with: .color(rgb(250, 250, 245)))
    }

    private func studyLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        // 窗口斜进来的光，和光里浮着的尘埃
        var beam = c
        beam.addFilter(.blur(radius: 10))
        let a = 0.1 + 0.03 * sin(t * 0.6)
        beam.fill(poly([P(250, 250), P(372, 250), P(240, 560), P(60, 560)]), with: .color(rgb(255, 235, 190, a)))
        var rnd = LyRand(21)
        for k in 0..<36 {
            let x0 = rnd.r(70, 360), y0 = rnd.r(260, 540), sp = rnd.r(3, 8)
            let y = 260 + (y0 - 260 + CGFloat(t) * sp).truncatingRemainder(dividingBy: 280)
            let x = x0 + 6 * CGFloat(sin(t * 0.5 + Double(k)))
            let inBeam = x > 60 + (y - 250) * -0.6 && x < 372 - (y - 250) * 0.42
            if inBeam { c.fill(ell(x, y, 0.9, 0.9), with: .color(rgb(255, 240, 210, 0.55))) }
        }
        // 浮在半空的「7 + 5 = 12」：讲到它时亮起来，「12」单独发金光
        let on = focus == "sum" || focus == "synthetic"
        let k = on ? 1.0 : 0.55
        let gold = rgb(255, 214, 140)
        glow(&c, 196, 352, 90, rgb(255, 220, 160), on ? 0.28 : 0.12)
        let eq = Text("7 + 5 = ").font(.system(size: 40, weight: .light, design: .serif)).foregroundColor(.white.opacity(0.85 * k))
        c.draw(eq, at: P(176, 352))
        if focus == "synthetic" { glow(&c, 268, 352, 34, gold, 0.6 + 0.2 * sin(t * 3)) }
        c.draw(Text("12").font(.system(size: 40, weight: .regular, design: .serif)).foregroundColor(gold.opacity(k)), at: P(268, 352))
    }

    // MARK: 普列戈尔河边的林荫道（时空是镜片）

    private func avenueBack(_ c: inout GraphicsContext) {
        let hz: CGFloat = 432
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: hz + 20), [(0, hx("3B2A4A")), (0.22, hx("8A4E52")), (0.42, hx("E08A5A")), (0.52, hx("F6C27A")), (0.56, hx("FBE2A8")), (1, hx("FBE2A8"))])
        glow(&c, 214, hz - 8, 110, rgb(255, 200, 120), 0.35)
        glow(&c, 214, hz - 8, 30, rgb(255, 236, 180), 0.8)
        c.fill(ell(214, hz - 8, 12, 12), with: .color(rgb(255, 244, 214)))
        var cl = c
        cl.addFilter(.blur(radius: 3))
        for (cx, cy, rx) in [(90.0, 360.0, 34.0), (124, 356, 28), (150, 362, 22), (300, 330, 30), (326, 326, 22)] {
            cl.fill(ell(CGFloat(cx), CGFloat(cy), CGFloat(rx), 7), with: .color(rgb(236, 160, 130, 0.55)))
        }
        // 地平线上的柯尼斯堡
        let sil = hx("8C5A5E")
        for (x0, w, h) in [(0.0, 40.0, 14.0), (36, 30, 20), (64, 44, 12), (104, 26, 18), (176, 40, 16), (214, 30, 22), (240, 50, 12)] {
            let X = CGFloat(x0), Wd = CGFloat(w), H = CGFloat(h)
            fillBox(&c, X, hz - H, X + Wd, hz, sil)
            c.fill(poly([P(X, hz - H), P(X + Wd / 2, hz - H - 8), P(X + Wd, hz - H)]), with: .color(sil))
        }
        fillBox(&c, 130, hz - 40, 146, hz, sil)
        c.fill(poly([P(128, hz - 40), P(138, hz - 70), P(148, hz - 40)]), with: .color(sil))
        fillBox(&c, 150, hz - 22, 176, hz, sil)
        // 地面、河、林荫道
        vgrad(&c, CGRect(x: -20, y: hz, width: 433, height: 980 - hz), [(0, hx("9C7A4E")), (1, hx("4E3A2A"))])
        c.fill(poly([P(250, hz), P(413, hz), P(413, 562), P(330, 562)]), with: .color(hx("C98E5E")))
        c.fill(poly([P(140, hz), P(160, hz), P(250, 562), P(20, 562)]), with: .color(hx("D8B888")))
        for k in 0..<14 {
            let tt = pow(CGFloat(k) / 14, 1.6), y = hz + (562 - hz) * tt
            seg(&c, [P(140 - 120 * tt, y), P(160 + 90 * tt, y)], rgb(120, 90, 60, 0.2), 0.6 + 1.2 * tt)
        }
        tufts(&c, 120, CGRect(x: 0, y: hz + 4, width: 140, height: 562 - hz - 4), rgb(90, 110, 60, 0.8), seed: 3)
        // 两排椴树，往远处收拢
        for i in stride(from: 6, through: 0, by: -1) {
            let tt = pow((CGFloat(i) + 0.5) / 7, 1.7), y = hz + (562 - hz) * tt, s = 0.18 + 1.25 * tt
            linden(&c, 140 - 135 * tt - 6 * s, y, s, seed: UInt64(i + 1))
        }
        for i in stride(from: 4, through: 0, by: -1) {
            let tt = pow((CGFloat(i) + 0.5) / 7, 1.7), y = hz + (562 - hz) * tt, s = 0.18 + 1.0 * tt
            linden(&c, 162 + 70 * tt + 8 * s, y, s, seed: UInt64(i + 21))
        }
        var sh = c
        sh.addFilter(.blur(radius: 3))
        sh.fill(poly([P(60, 552), P(76, 550), P(30, 600), P(6, 600)]), with: .color(rgb(60, 36, 20, 0.35)))
        sh.fill(poly([P(136, 556), P(154, 554), P(108, 604), P(84, 604)]), with: .color(rgb(60, 36, 20, 0.35)))
    }

    private func linden(_ c: inout GraphicsContext, _ x: CGFloat, _ foot: CGFloat, _ s: CGFloat, seed: UInt64) {
        var r = LyRand(seed)
        fillBox(&c, x - 2.2 * s, foot - 26 * s, x + 2.2 * s, foot, hx("3E2A20"))
        let cy = foot - 44 * s
        let leaf = hx("5E6A36")
        for _ in 0..<9 {
            let a = r.r(0, 6.28), rr = r.r(8, 14) * s
            c.fill(ell(x + cos(a) * 10 * s, cy + sin(a) * 12 * s, rr, rr * 1.05), with: .color(leaf))
        }
        c.fill(ell(x, cy - 3 * s, 16 * s, 21 * s), with: .color(leaf))
        for _ in 0..<5 {
            let a = r.r(-0.9, 0.4), rr = r.r(5, 9) * s
            c.fill(ell(x + 10 * s + cos(a) * 6 * s, cy - 8 * s + sin(a) * 12 * s, rr, rr), with: .color(rgb(214, 190, 92, 0.55)))
        }
    }

    private func avenueLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        let hz: CGFloat = 432
        var rnd = LyRand(60)
        for k in 0..<60 {
            let y = rnd.r(hz + 2, 556), tt = (y - hz) / (562 - hz), xl = 250 + 80 * tt
            let x = rnd.r(xl + 4, 393), w = 4 + 18 * tt
            let a = 0.35 + 0.35 * sin(t * 1.3 + Double(k) * 0.7)
            seg(&c, [P(x, y), P(x + w, y)], rgb(255, 236, 190, a), 0.6 + 0.8 * tt)
        }
        // 傍晚的飞鸟
        for k in 0..<3 {
            let x = 160 + CGFloat((t * 6 + Double(k) * 14).truncatingRemainder(dividingBy: 120)) + CGFloat(k) * 4
            let y = 392 - CGFloat(k % 2) * 6 + CGFloat(sin(t + Double(k))) * 2
            birdV(&c, x, y, 3.2, CGFloat(sin(t * 7 + Double(k))) * 0.8 + 0.6, rgb(70, 40, 50, 0.8))
        }
        // 金色的花粉和尘埃
        var r2 = LyRand(9)
        for k in 0..<60 {
            let x0 = r2.r(0, 393), y0 = r2.r(360, 600)
            let x = (x0 + CGFloat(t) * r2.r(2, 6)).truncatingRemainder(dividingBy: 400)
            let y = y0 + 4 * CGFloat(sin(t * 0.7 + Double(k)))
            c.fill(ell(x, y, 0.9, 0.9), with: .color(rgb(255, 240, 200, 0.4 + 0.3 * sin(t + Double(k)))))
        }
        // 时空镜片：透过它看出去，景物都带上了网格
        let lx: CGFloat = 290, ly: CGFloat = 376, lr: CGFloat = 54
        let lit = focus == "lens" || focus == "space" || focus == "time"
        glow(&c, lx, ly, lr * 1.5, rgb(255, 214, 150), lit ? 0.35 : 0.18)
        var lens = c
        lens.clip(to: ell(lx, ly, lr, lr))
        lens.fill(ell(lx, ly, lr, lr), with: .color(rgb(60, 40, 30, 0.28)))
        let wob = CGFloat(sin(t * 0.7)) * 2
        for k in -5...5 {
            let d = CGFloat(k) * 10
            let gx = rgb(255, 236, 190, focus == "space" ? 0.8 : 0.45)
            let gy = rgb(255, 236, 190, focus == "time" ? 0.8 : 0.45)
            var v = Path(); v.move(to: P(lx + d + wob, ly - lr)); v.addQuadCurve(to: P(lx + d + wob, ly + lr), control: P(lx + d * 1.25 + wob, ly))
            lens.stroke(v, with: .color(gx), lineWidth: 0.8)
            var hh = Path(); hh.move(to: P(lx - lr, ly + d)); hh.addQuadCurve(to: P(lx + lr, ly + d), control: P(lx, ly + d * 1.25))
            lens.stroke(hh, with: .color(gy), lineWidth: 0.8)
        }
        lens.fill(ell(lx - 18, ly - 20, 16, 9), with: .color(.white.opacity(0.22)))
        c.stroke(ell(lx, ly, lr, lr), with: .color(rgb(214, 170, 90)), lineWidth: lit ? 4 : 3)
        c.stroke(ell(lx, ly, lr - 3, lr - 3), with: .color(rgb(255, 236, 190, 0.6)), lineWidth: 0.8)
        seg(&c, [P(lx + lr * 0.7, ly + lr * 0.7), P(lx + lr * 1.05, ly + lr * 1.05)], rgb(140, 100, 50), 3)
    }

    // MARK: 夜里的讲堂（范畴表）

    private func hallBack(_ c: inout GraphicsContext) {
        vgrad(&c, CGRect(x: -20, y: -20, width: 433, height: 980), [(0, hx("0E1022")), (0.5, hx("1E1C34")), (0.66, hx("2E2436")), (1, hx("1A1418"))])
        for wx in [CGFloat(34), 300] {
            c.fill(Path(roundedRect: CGRect(x: wx, y: 116, width: 60, height: 334), cornerRadius: 30), with: .color(hx("1B2A52")))
            vgrad(&c, CGRect(x: wx + 4, y: 146, width: 52, height: 300), [(0, hx("2C4682")), (1, hx("172446"))])
            c.fill(upperHalf(wx + 30, 146, 26, 26), with: .color(hx("2C4682")))
            for k in 1..<4 { seg(&c, [P(wx + 4, 146 + CGFloat(k) * 75), P(wx + 56, 146 + CGFloat(k) * 75)], hx("3A2C2A"), 2) }
            seg(&c, [P(wx + 30, 120), P(wx + 30, 446)], hx("3A2C2A"), 2)
        }
        var mb = c
        mb.addFilter(.blur(radius: 14))
        mb.fill(poly([P(34, 450), P(94, 450), P(150, 580), P(60, 580)]), with: .color(rgb(150, 180, 255, 0.16)))
        mb.fill(poly([P(300, 450), P(360, 450), P(340, 580), P(250, 580)]), with: .color(rgb(150, 180, 255, 0.16)))
        fillBox(&c, -20, 450, 413, 458, hx("4A3426"))
        vgrad(&c, CGRect(x: -20, y: 458, width: 433, height: 520), [(0, hx("3A2A22")), (1, hx("1A120E"))])
        for i in 0..<14 {
            let fx = CGFloat(i * 36 - 60)
            seg(&c, [P(196 + (fx - 196) * 0.5, 458), P(196 + (fx - 196) * 2.2, 860)], .black.opacity(0.24), 0.8)
        }
    }

    private func hallLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        var rnd = LyRand(2)
        for k in 0..<60 {
            let side: CGFloat = k % 2 == 0 ? 34 : 300
            let x = side + rnd.r(4, 56), y = rnd.r(126, 440)
            c.fill(ell(x, y, 0.7, 0.7), with: .color(rgb(220, 230, 255, 0.4 + 0.4 * sin(t * 1.1 + Double(k)))))
        }
    }

    private func lectern(_ c: inout GraphicsContext, _ t: Double) {
        c.fill(poly([P(196, 516), P(246, 516), P(240, 528), P(202, 528)]), with: .color(hx("6A4A32")))
        fillBox(&c, 206, 528, 236, 572, hx("5A3E2A"))
        fillBox(&c, 198, 568, 244, 574, hx("4A3222"))
        c.fill(poly([P(200, 516), P(242, 516), P(236, 510), P(206, 510)]), with: .color(hx("EDE3C8")))
        for cx in [CGFloat(196), 248] {
            fillBox(&c, cx - 2, 500, cx + 2, 516, hx("F0E6CC"))
            let fl = CGFloat(sin(t * 9 + Double(cx))) * 0.6
            glow(&c, cx, 494, 12, rgb(255, 190, 100), 0.6)
            c.fill(ell(cx + fl, 497, 1.8, 4), with: .color(rgb(255, 230, 170)))
        }
    }

    // MARK: 一半黎明一半夜（第三个二律背反）

    private func splitBack(_ c: inout GraphicsContext) {
        let sx: CGFloat = 196
        vgrad(&c, CGRect(x: -20, y: -20, width: sx + 20, height: 980), [(0, hx("4A5A8E")), (0.25, hx("E89A8C")), (0.42, hx("FAD7A0")), (0.62, hx("F4E6C2")), (1, hx("C9B98E"))])
        vgrad(&c, CGRect(x: sx, y: -20, width: 413 - sx, height: 980), [(0, hx("080C1E")), (0.4, hx("15204A")), (0.62, hx("243466")), (1, hx("121830"))])
        glow(&c, 60, 452, 90, rgb(255, 210, 140), 0.47)
        c.fill(ell(60, 452, 18, 18), with: .color(rgb(255, 240, 200)))
        var h1 = Path(); h1.move(to: P(-20, 980))
        var x: CGFloat = -20
        while x <= sx { h1.addLine(to: P(x, 462 - 10 * sin(x / 30) - 6 * sin(x / 11))); x += 4 }
        h1.addLine(to: P(sx, 980)); h1.closeSubpath()
        c.fill(h1, with: .color(hx("9FB07A")))
        var h2 = Path(); h2.move(to: P(-20, 980)); x = -20
        while x <= sx { h2.addLine(to: P(x, 494 - 8 * sin(x / 24 + 1))); x += 4 }
        h2.addLine(to: P(sx, 980)); h2.closeSubpath()
        c.fill(h2, with: .color(hx("7E9460")))
        let path = hx("E6CFA0")
        c.fill(poly([P(110, 590), P(170, 590), P(128, 520), P(118, 520)]), with: .color(path))
        c.fill(poly([P(118, 522), P(128, 522), P(84, 494), P(78, 496)]), with: .color(path))
        c.fill(poly([P(118, 522), P(128, 522), P(160, 492), P(154, 490)]), with: .color(path))
        tufts(&c, 60, CGRect(x: 0, y: 500, width: sx - 4, height: 90), rgb(70, 100, 50, 0.86), seed: 4)
        fillBox(&c, 121, 500, 124, 524, hx("6A4A2E"))
        c.fill(poly([P(106, 502), P(121, 502), P(121, 508), P(106, 508), P(102, 505)]), with: .color(hx("8A6440")))
        c.fill(poly([P(124, 506), P(140, 506), P(144, 509), P(140, 512), P(124, 512)]), with: .color(hx("8A6440")))
        vgrad(&c, CGRect(x: sx, y: 560, width: 413 - sx, height: 420), [(0, hx("1E2648")), (1, hx("0E1226"))])
        seg(&c, [P(sx, 560), P(413, 560)], rgb(150, 170, 230, 0.35), 1)
    }

    private func splitLive(_ c: inout GraphicsContext, _ t: Double, _ focus: String?) {
        let sx: CGFloat = 196
        var rnd = LyRand(5)
        for k in 0..<90 {
            let x = rnd.r(sx + 4, 393), y = rnd.r(100, 470), r = rnd.r(0.3, 0.9)
            c.fill(ell(x, y, r, r), with: .color(rgb(230, 235, 255, 0.4 + 0.4 * sin(t * 1.2 + Double(k)))))
        }
        // 必然：齿轮一个咬一个地转
        let w = t * 0.35
        let gears: [(CGFloat, CGFloat, CGFloat, Int, String, Double)] = [(300, 360, 44, 14, "3A4A7E", w), (356, 428, 28, 10, "4A5A90", -w * 1.4 + 0.2),
                                                                            (244, 444, 30, 10, "34447A", -w * 1.4 + 0.1), (330, 520, 40, 12, "2E3C6E", w * 1.17 + 0.3)]
        let lit = focus == "antithesis"
        for g in gears {
            let col = hx(g.4)
            gear(&c, g.0, g.1, g.2, g.3, lit ? col.mix(with: .white, by: 0.12) : col, col.mix(with: .black, by: 0.1), rot: g.5)
            var rim = Path(); rim.addArc(center: P(g.0, g.1), radius: g.2 + 5, startAngle: .degrees(200), endAngle: .degrees(290), clockwise: false)
            c.stroke(rim, with: .color(rgb(190, 210, 255, lit ? 0.8 : 0.45)), lineWidth: 1.2)
        }
        // 自由：鸟往高处飞
        let free = focus == "thesis"
        for k in 0..<6 {
            let ph = (t * 0.05 + Double(k) * 0.17).truncatingRemainder(dividingBy: 1)
            let x = 40 + CGFloat(ph) * 140 + CGFloat(k % 2) * 10
            let y = 400 - CGFloat(ph) * 160 + CGFloat(sin(t + Double(k))) * 4
            let s: CGFloat = k < 4 ? 7 : 4
            birdV(&c, x, y, s, CGFloat(sin(t * 6 + Double(k))) * 0.8 + 0.5, rgb(70, 50, 60, free ? 0.95 : 0.75))
        }
        // 中间的光缝：两边并存时更亮
        let both = focus == "both"
        var seam = c
        seam.addFilter(.blur(radius: 6))
        seam.fill(Path(CGRect(x: sx - 4, y: 96, width: 8, height: 900)), with: .color(rgb(255, 236, 200, both ? 0.85 : 0.45 + 0.1 * sin(t))))
        seg(&c, [P(sx, 96), P(sx, 990)], rgb(255, 246, 226, both ? 1 : 0.8), both ? 1.6 : 1)
        // 讲到一边时，另一边暗下去
        if focus == "thesis" { fillBox(&c, sx, -20, 413, 872, .black.opacity(0.28)) }
        if focus == "antithesis" { fillBox(&c, -20, -20, sx, 872, .black.opacity(0.22)) }
    }
}

// MARK: - 人物：18 世纪的圆头卡通，会呼吸、眨眼、说话

fileprivate let kiSkin = Color(red: 0.953, green: 0.835, blue: 0.71)
fileprivate let kiWig = Color(red: 0.925, green: 0.91, blue: 0.878)
fileprivate let kiWigShade = Color(red: 0.788, green: 0.765, blue: 0.722)

func kiDrawFigure(_ c: inout GraphicsContext, _ f: KiFigure, t: Double, talking: Bool) {
    let h = f.h, x = f.x, foot = f.foot, face = f.face, pl = f.plump
    let seed = Double(x) * 0.37
    let breath = CGFloat(sin(t * 1.6 + seed)) * 0.006 * h
    func pt(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        let uu = abs(v) > 0.2 ? u * pl : u
        return CGPoint(x: x + uu * h * face, y: foot + v * h - (v < -0.25 ? breath : 0))
    }
    func shape(_ a: [(CGFloat, CGFloat)]) -> Path { poly(a.map { pt($0.0, $0.1) }) }
    func pts(_ a: [(CGFloat, CGFloat)]) -> [CGPoint] { a.map { pt($0.0, $0.1) } }
    let coat = f.coat, trim = f.trim
    let breeches = coat.mix(with: .black, by: 0.12)
    let sleeve = coat.mix(with: .black, by: 0.07)
    let gold = Color(red: 0.788, green: 0.635, blue: 0.29)
    c.fill(ell(x, foot, 0.26 * h, 0.03 * h), with: .color(.black.opacity(0.27)))
    // 腿：白长袜、及膝裤、扣鞋；走路时两腿前后交替
    let stride: CGFloat = f.pose == .walk ? 0.06 * CGFloat(sin(t * 3)) : 0
    for s in [CGFloat(-1), 1] {
        let lx = s * 0.06 + s * stride
        c.fill(shape([(lx - 0.035, -0.21), (lx + 0.035, -0.21), (lx + 0.03, -0.02), (lx - 0.03, -0.02)]), with: .color(Color(red: 0.949, green: 0.933, blue: 0.894)))
        c.fill(shape([(lx - 0.05, -0.025), (lx + 0.075, -0.025), (lx + 0.08, 0), (lx - 0.05, 0)]), with: .color(Color(red: 0.118, green: 0.102, blue: 0.102)))
        let b = pt(lx, -0.0225)
        c.fill(Path(CGRect(x: b.x - 0.015 * h, y: b.y - 0.0075 * h, width: 0.03 * h, height: 0.015 * h)), with: .color(gold))
        c.fill(shape([(lx - 0.045, -0.33), (lx + 0.045, -0.33), (lx + 0.04, -0.2), (lx - 0.04, -0.2)]), with: .color(breeches))
    }
    // 长外套与马甲
    c.fill(shape([(-0.1, -0.64), (0.1, -0.64), (0.19, -0.6), (0.2, -0.42), (0.24, -0.2), (0.06, -0.22), (0, -0.36), (-0.06, -0.22), (-0.24, -0.2), (-0.2, -0.42), (-0.19, -0.6)]), with: .color(coat))
    c.fill(shape([(-0.07, -0.62), (0.07, -0.62), (0.085, -0.36), (0, -0.3), (-0.085, -0.36)]), with: .color(f.vest))
    for k in 0..<5 {
        let b = pt(0, -0.58 + CGFloat(k) * 0.05)
        c.fill(ell(b.x, b.y, 0.008 * h, 0.008 * h), with: .color(Color(red: 0.69, green: 0.541, blue: 0.227)))
    }
    seg(&c, pts([(-0.07, -0.62), (-0.1, -0.36), (-0.06, -0.22)]), trim, 0.018 * h)
    seg(&c, pts([(0.07, -0.62), (0.1, -0.36), (0.06, -0.22)]), trim, 0.018 * h)
    seg(&c, pts([(-0.24, -0.2), (-0.06, -0.22)]), trim, 0.012 * h)
    seg(&c, pts([(0.24, -0.2), (0.06, -0.22)]), trim, 0.012 * h)
    for s in [CGFloat(-1), 1] { seg(&c, pts([(s * 0.12, -0.4), (s * 0.18, -0.39)]), trim, 0.012 * h) }
    c.fill(shape([(-0.05, -0.645), (0.05, -0.645), (0.03, -0.58), (0, -0.55), (-0.03, -0.58)]), with: .color(Color(red: 0.984, green: 0.973, blue: 0.941)))
    // 手臂：指点的手在说话时上下比划
    let lift: CGFloat = talking ? CGFloat(sin(t * 5)) * 0.02 : 0
    var back: (CGFloat, CGFloat), front: (CGFloat, CGFloat)
    switch f.pose {
    case .point: back = (-0.16, -0.36); front = (0.36, -0.66 - lift)
    case .hold: back = (-0.16, -0.36); front = (0.2, -0.56)
    case .walk: back = (-0.16, -0.34 + stride * 0.3); front = (0.24, -0.38 - stride * 0.3)
    case .stand: back = (-0.16, -0.34); front = (0.24, -0.38 - lift * 0.6)
    }
    for (s, hand) in [(CGFloat(-1), back), (CGFloat(1), front)] {
        let sxu = s * 0.17, syv: CGFloat = -0.6
        let mu = (sxu + hand.0) / 2 + s * 0.04, mv = (syv + hand.1) / 2 + 0.02
        seg(&c, pts([(sxu, syv), (mu, mv), hand]), sleeve, 0.09 * h)
        let cuff = pt(hand.0 * 0.97 + (mu - hand.0) * 0.12, hand.1 + (mv - hand.1) * 0.12)
        c.fill(ell(cuff.x, cuff.y, 0.05 * h, 0.05 * h), with: .color(trim))
        let hp = pt(hand.0, hand.1)
        c.fill(ell(hp.x, hp.y, 0.032 * h, 0.032 * h), with: .color(kiSkin))
    }
    // 头：扑粉假发、耳边两卷、脑后缎带小辫
    let hr = 0.125 * h
    let bob = talking ? CGFloat(sin(t * 6)) * 0.006 * h : 0
    let hc = CGPoint(x: x, y: foot - 0.77 * h - breath - bob)
    seg(&c, [P(hc.x - face * hr * 0.6, hc.y + 0.04 * h), P(hc.x - face * hr * 1.05, hc.y + 0.15 * h)], kiWig, 0.035 * h)
    let bow = P(hc.x - face * hr * 0.85, hc.y + 0.1 * h)
    for sg in [CGFloat(-1), 1] {
        c.fill(poly([bow, P(bow.x + sg * 0.026 * h, bow.y - 0.018 * h), P(bow.x + sg * 0.026 * h, bow.y + 0.018 * h)]), with: .color(Color(red: 0.1, green: 0.1, blue: 0.1)))
    }
    c.fill(ell(hc.x, hc.y, hr, hr), with: .color(kiSkin))
    c.fill(upperHalf(hc.x, hc.y - 0.385 * hr, 1.05 * hr, 0.735 * hr), with: .color(kiWig))
    for s in [CGFloat(-1), 1] {
        for k in 0..<2 {
            let e = ell(hc.x + s * hr * 1.08, hc.y + (0.035 + CGFloat(k) * 0.042) * h, 0.032 * h, 0.02 * h)
            c.fill(e, with: .color(kiWig))
            c.stroke(e, with: .color(kiWigShade), lineWidth: 0.004 * h)
        }
    }
    if f.hat {
        c.fill(poly([P(hc.x - 0.2 * h, hc.y - 0.08 * h), P(hc.x, hc.y - 0.12 * h), P(hc.x + 0.2 * h, hc.y - 0.08 * h),
                     P(hc.x + 0.13 * h, hc.y - 0.2 * h), P(hc.x, hc.y - 0.23 * h), P(hc.x - 0.13 * h, hc.y - 0.2 * h)]),
               with: .color(Color(red: 0.11, green: 0.102, blue: 0.118)))
        seg(&c, [P(hc.x - 0.2 * h, hc.y - 0.08 * h), P(hc.x + 0.2 * h, hc.y - 0.08 * h)], gold, 0.008 * h)
    }
    // 眼睛：每四五秒眨一次
    let ex = 0.045 * h, ey = hc.y + 0.015 * h, off = 0.02 * h * face
    let blink = (t + seed).truncatingRemainder(dividingBy: 4.3) < 0.13
    for s in [CGFloat(-1), 1] {
        c.fill(ell(hc.x + s * ex + off, ey, 0.012 * h, blink ? 0.002 * h : 0.014 * h), with: .color(Color(red: 0.157, green: 0.125, blue: 0.118)))
        if !blink { c.fill(ell(hc.x + s * ex + off - 0.003 * h, ey - 0.007 * h, 0.003 * h, 0.003 * h), with: .color(.white)) }
        c.fill(ell(hc.x + s * ex * 1.45 + off, ey + 0.04 * h, 0.022 * h, 0.01 * h), with: .color(Color(red: 0.965, green: 0.729, blue: 0.651)))
    }
    seg(&c, [P(hc.x + off + 0.01 * h * face, ey + 0.008 * h), P(hc.x + off + 0.022 * h * face, ey + 0.03 * h)], Color(red: 0.784, green: 0.588, blue: 0.47), 0.008 * h)
    let mc = Color(red: 0.47, green: 0.235, blue: 0.196)
    if talking && (t * 6).truncatingRemainder(dividingBy: 2) < 1 {
        c.fill(ell(hc.x + off, hc.y + 0.064 * h, 0.018 * h, 0.014 * h), with: .color(mc))
    } else {
        var m = Path()
        m.addArc(center: CGPoint(x: hc.x + off, y: hc.y + 0.0525 * h), radius: 0.028 * h, startAngle: .degrees(25), endAngle: .degrees(155), clockwise: false)
        c.stroke(m, with: .color(mc), style: StrokeStyle(lineWidth: 0.01 * h, lineCap: .round))
    }
    // 手杖
    if f.cane {
        let hp = pt(front.0, front.1)
        seg(&c, [P(hp.x, hp.y - 0.03 * h), P(x + (front.0 + 0.06) * h * face, foot)], Color(red: 0.227, green: 0.141, blue: 0.094), 0.016 * h)
        c.fill(ell(hp.x, hp.y - 0.035 * h, 0.022 * h, 0.02 * h), with: .color(gold))
    }
    // 兰珀的伞：随步子轻轻晃
    if let u = f.umbrella {
        let hp = pt(front.0, front.1)
        let sway = CGFloat(sin(t * 1.3 + seed)) * 0.012 * h
        let top = P(hp.x + 0.05 * h * face + sway, foot - 1.18 * h)
        seg(&c, [P(hp.x, hp.y + 0.02 * h), top], Color(red: 0.165, green: 0.125, blue: 0.125), 0.014 * h)
        let R = 0.42 * h, cx = top.x, cy = top.y + 0.04 * h
        c.fill(upperHalf(cx, cy, R, R * 0.62), with: .color(u))
        let rib = u.mix(with: .black, by: 0.25)
        for k in 1...5 {
            let a = CGFloat.pi + CGFloat(k) * .pi / 6
            seg(&c, [P(cx, cy - R * 0.62), P(cx + R * cos(a), cy)], rib, 0.006 * h)
        }
        for k in 0..<6 {
            let a0 = cx - R + CGFloat(k) * 2 * R / 6
            var sc = Path()
            sc.addArc(center: P(a0 + R / 6, cy), radius: R / 6, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            c.stroke(sc, with: .color(rib), lineWidth: 0.008 * h)
        }
        c.fill(ell(cx, cy - R * 0.62 - 0.015 * h, 0.012 * h, 0.015 * h), with: .color(Color(red: 0.165, green: 0.125, blue: 0.125)))
    }
}
