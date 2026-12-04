import SwiftUI
import AVFoundation

// MARK: - 数学动画（精致级）
// 每一步公式按它的主运算符演一小段：⊕ 两块合并、≠ 分开、≤ 数轴先后、∀ 逐个扫过、∃ 亮起一个、
// ∅ 空环、→ 推出、∈ 落入、⊂ 包含、¬ 翻转、∧/∨ 两盏灯……覆盖全书所有带公式的段落，不需要逐段写剧本。

enum MathGlyph: String {
    case merge, equal, notEqual, order, forAll, exists, empty, implies, member, subset, negate, and, or, product, generic

    static func of(_ part: String) -> MathGlyph {
        let table: [(String, MathGlyph)] = [
            ("≠", .notEqual), ("∉", .notEqual), ("⇒", .implies), ("→", .implies), ("⊢", .implies), ("⊨", .implies), ("↦", .implies),
            ("⇔", .equal), ("↔", .equal), ("≡", .equal), ("≈", .equal),
            ("≤", .order), ("≥", .order), ("<", .order), (">", .order), ("≺", .order), ("≻", .order),
            ("∀", .forAll), ("∃", .exists), ("∅", .empty), ("∈", .member),
            ("⊂", .subset), ("⊆", .subset), ("⊃", .subset), ("⊇", .subset),
            ("¬", .negate), ("∧", .and), ("∨", .or), ("⊕", .merge), ("∪", .merge), ("+", .merge), ("∩", .and),
            ("×", .product), ("·", .product), ("∘", .product), ("=", .equal),
        ]
        for (k, g) in table where part.contains(k) { return g }
        return .generic
    }

    var caption: String {
        switch self {
        case .merge: "两部分合在一起"
        case .equal: "两边分量相等"
        case .notEqual: "两边不是一回事"
        case .order: "在先后 / 大小上有次序"
        case .forAll: "逐个检查：每一个都成立"
        case .exists: "至少找到一个"
        case .empty: "这个集合里什么都没有"
        case .implies: "由前者推出后者"
        case .member: "这一个属于那一类"
        case .subset: "小的类整个在大的类里"
        case .negate: "真假翻转"
        case .and: "两个条件同时成立"
        case .or: "至少一个成立"
        case .product: "两者组合成新的东西"
        case .generic: "这一步的关键量"
        }
    }
}

/// 精致级的小舞台：随公式当前步骤切换，每步循环演示
struct MathMotionStage: View {
    let part: String
    let stepID: Int

    var body: some View {
        let g = MathGlyph.of(part)
        VStack(spacing: 6) {
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    draw(g, &ctx, size, tl.date.timeIntervalSinceReferenceDate)
                }
            }
            .frame(height: 118)
            .id(stepID)
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
            Text(g.caption).font(.caption).foregroundStyle(.secondary)
        }
        .animation(.smooth(duration: 0.45), value: stepID)
        .accessibilityIdentifier("math.motion")
    }

    // 工具 ---------------------------------------------------------------
    private func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
    private func glow(_ ctx: inout GraphicsContext, _ p: CGPoint, _ r: Double, _ c: Color, _ a: Double = 1) {
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 2.2, y: p.y - r * 2.2, width: r * 4.4, height: r * 4.4)),
                 with: .radialGradient(Gradient(colors: [c.opacity(0.35 * a), .clear]), center: p, startRadius: 0, endRadius: r * 2.2))
    }
    private func ball(_ ctx: inout GraphicsContext, _ p: CGPoint, _ r: Double, _ c: Color, _ a: Double = 1) {
        glow(&ctx, p, r, c, a)
        let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        ctx.fill(Path(ellipseIn: rect), with: .radialGradient(Gradient(colors: [c.opacity(0.35 * a), c.opacity(0.95 * a)]),
                                                              center: CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.4), startRadius: 0, endRadius: r * 1.4))
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.5, y: p.y - r * 0.75, width: r * 0.7, height: r * 0.4)), with: .color(.white.opacity(0.75 * a)))
        ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.5 * a)), lineWidth: 0.8)
    }
    private func block(_ ctx: inout GraphicsContext, _ r: CGRect, _ c: Color, _ label: String? = nil) {
        let p = Path(roundedRect: r, cornerRadius: 9)
        ctx.fill(p, with: .linearGradient(Gradient(colors: [c.opacity(0.55), c.opacity(0.25)]),
                                          startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)))
        ctx.stroke(p, with: .color(.white.opacity(0.6)), lineWidth: 1)
        if let label {
            ctx.draw(Text(label).font(.system(size: 15, weight: .semibold, design: .serif)).foregroundColor(.white), at: CGPoint(x: r.midX, y: r.midY))
        }
    }
    private func text(_ ctx: inout GraphicsContext, _ s: String, _ p: CGPoint, _ size: Double = 15, _ c: Color = Moon.gold) {
        ctx.draw(Text(s).font(.system(size: size, weight: .semibold, design: .serif)).foregroundColor(c), at: p)
    }
    private func arrow(_ ctx: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ c: Color, _ k: Double) {
        let e = CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
        var p = Path(); p.move(to: a); p.addLine(to: e)
        ctx.stroke(p, with: .color(c.opacity(0.25)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        ctx.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        let ang = atan2(b.y - a.y, b.x - a.x)
        var h = Path()
        h.move(to: CGPoint(x: e.x - 9 * cos(ang - 0.45), y: e.y - 9 * sin(ang - 0.45)))
        h.addLine(to: e)
        h.addLine(to: CGPoint(x: e.x - 9 * cos(ang + 0.45), y: e.y - 9 * sin(ang + 0.45)))
        ctx.stroke(h, with: .color(c), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }

    // 主体 ---------------------------------------------------------------
    private func draw(_ g: MathGlyph, _ ctx: inout GraphicsContext, _ size: CGSize, _ now: Double) {
        let W = size.width, H = size.height, cx = W / 2, cy = H / 2
        let T = 3.6
        let q = (now.truncatingRemainder(dividingBy: T)) / T        // 0…1 循环
        let gold = Moon.gold, blue = Color(red: 0.32, green: 0.42, blue: 0.78)
        // 底：一条细地平线 + 微光
        var base = Path(); base.move(to: CGPoint(x: 20, y: H - 14)); base.addLine(to: CGPoint(x: W - 20, y: H - 14))
        ctx.stroke(base, with: .linearGradient(Gradient(colors: [.clear, Color.primary.opacity(0.15), .clear]),
                                               startPoint: CGPoint(x: 20, y: 0), endPoint: CGPoint(x: W - 20, y: 0)), lineWidth: 1)
        switch g {
        case .merge:
            let k = ease(q / 0.55)
            let w = 64.0, h = 44.0
            let l = CGRect(x: cx - w - 40 * (1 - k) - 1, y: cy - h / 2, width: w, height: h)
            let r = CGRect(x: cx + 40 * (1 - k) + 1, y: cy - h / 2, width: w, height: h)
            block(&ctx, l, blue, "E"); block(&ctx, r, gold, "A")
            if k > 0.95 {
                let a = ease((q - 0.55) / 0.2)
                ctx.stroke(Path(roundedRect: l.union(r).insetBy(dx: -5, dy: -5), cornerRadius: 13), with: .color(gold.opacity(a)), lineWidth: 1.5)
                text(&ctx, "⊕", CGPoint(x: cx, y: cy - h / 2 - 14), 16)
            }
        case .equal:
            let tilt = 0.28 * (1 - ease(q / 0.6)) * cos(q * 18)
            let pivot = CGPoint(x: cx, y: cy + 10)
            var tri = Path(); tri.move(to: pivot); tri.addLine(to: CGPoint(x: cx - 12, y: H - 16)); tri.addLine(to: CGPoint(x: cx + 12, y: H - 16)); tri.closeSubpath()
            ctx.fill(tri, with: .color(Color.primary.opacity(0.18)))
            let L = 90.0
            let a = CGPoint(x: pivot.x - L * cos(tilt), y: pivot.y - L * sin(tilt))
            let b = CGPoint(x: pivot.x + L * cos(tilt), y: pivot.y + L * sin(tilt))
            var beam = Path(); beam.move(to: a); beam.addLine(to: b)
            ctx.stroke(beam, with: .color(Color.primary.opacity(0.5)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            ball(&ctx, CGPoint(x: a.x, y: a.y - 14), 13, blue); ball(&ctx, CGPoint(x: b.x, y: b.y - 14), 13, gold)
            if q > 0.65 { text(&ctx, "=", CGPoint(x: cx, y: 18), 20) }
        case .notEqual:
            let k = ease(q / 0.5)
            ball(&ctx, CGPoint(x: cx - 20 - 50 * k, y: cy), 16, blue)
            ball(&ctx, CGPoint(x: cx + 20 + 50 * k, y: cy), 16, gold)
            if k > 0.6 {
                let a = ease((q - 0.35) / 0.3)
                var sl = Path(); sl.move(to: CGPoint(x: cx + 10, y: cy - 22)); sl.addLine(to: CGPoint(x: cx + 10 - 20 * a, y: cy - 22 + 44 * a))
                ctx.stroke(sl, with: .color(Color.red.opacity(0.7)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                text(&ctx, "=", CGPoint(x: cx, y: cy), 22, Color.primary.opacity(0.5))
            }
        case .order:
            var axis = Path(); axis.move(to: CGPoint(x: 30, y: cy + 14)); axis.addLine(to: CGPoint(x: W - 30, y: cy + 14))
            ctx.stroke(axis, with: .color(Color.primary.opacity(0.35)), lineWidth: 1.2)
            for i in 0...8 {
                let x = 30 + (W - 60) * Double(i) / 8
                var tk = Path(); tk.move(to: CGPoint(x: x, y: cy + 10)); tk.addLine(to: CGPoint(x: x, y: cy + 18))
                ctx.stroke(tk, with: .color(Color.primary.opacity(0.25)), lineWidth: 1)
            }
            let k = ease(q / 0.6)
            let pa = CGPoint(x: 30 + (W - 60) * 0.25, y: cy + 14 - 22 * ease(q / 0.25))
            let pb = CGPoint(x: 30 + (W - 60) * (0.25 + 0.45 * k), y: cy + 14 - 22 * ease((q - 0.1) / 0.25))
            ball(&ctx, pa, 10, blue); ball(&ctx, pb, 10, gold)
            if k > 0.3 { arrow(&ctx, CGPoint(x: pa.x + 14, y: pa.y), CGPoint(x: pb.x - 14, y: pb.y), gold.opacity(0.8), min(1, (k - 0.3) / 0.7)) }
            text(&ctx, "先", CGPoint(x: pa.x, y: cy + 34), 12, Color.secondary); text(&ctx, "后", CGPoint(x: pb.x, y: cy + 34), 12, Color.secondary)
        case .forAll, .exists:
            let n = 7
            let pick = 4
            for i in 0..<n {
                let x = 40 + (W - 80) * Double(i) / Double(n - 1)
                let p = CGPoint(x: x, y: cy)
                let reach = q * 1.25 * Double(n) - Double(i)
                if g == .forAll {
                    let on = ease(reach)
                    ball(&ctx, p, 9 + 2 * on, on > 0.5 ? gold : Color.gray.opacity(0.6), 0.45 + 0.55 * on)
                    if on > 0.9 { text(&ctx, "✓", CGPoint(x: x, y: cy - 24), 12) }
                } else {
                    let on = i == pick ? ease((q - 0.35) / 0.25) : 0
                    ball(&ctx, CGPoint(x: x, y: cy - 10 * on), 9 + 4 * on, on > 0.3 ? gold : Color.gray.opacity(0.55), i == pick ? 1 : 0.55)
                }
            }
            if g == .forAll {
                let sx = 30 + (W - 60) * min(1, q * 1.25)
                var scan = Path(); scan.move(to: CGPoint(x: sx, y: cy - 30)); scan.addLine(to: CGPoint(x: sx, y: cy + 26))
                ctx.stroke(scan, with: .color(gold.opacity(0.6 * (1 - ease((q - 0.8) / 0.2)))), lineWidth: 1.5)
            } else if q > 0.6 {
                text(&ctx, "∃", CGPoint(x: 40 + (W - 80) * Double(pick) / Double(n - 1), y: cy - 40), 16)
            }
        case .empty:
            let k = ease(q / 0.6)
            var ring = Path()
            ring.addArc(center: CGPoint(x: cx, y: cy), radius: 34, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * k), clockwise: false)
            ctx.stroke(ring, with: .color(gold), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            // 想进去的小球被弹开
            let b = ease((q - 0.45) / 0.3)
            ball(&ctx, CGPoint(x: cx + 80 - 30 * sin(b * .pi), y: cy - 6), 7, blue, 0.8)
            if q > 0.7 {
                var sl = Path(); sl.move(to: CGPoint(x: cx - 26, y: cy + 26)); sl.addLine(to: CGPoint(x: cx + 26, y: cy - 26))
                ctx.stroke(sl, with: .color(gold.opacity(ease((q - 0.7) / 0.15))), lineWidth: 2)
            }
        case .implies:
            let a = CGPoint(x: cx - 80, y: cy), b = CGPoint(x: cx + 80, y: cy)
            ball(&ctx, a, 15, blue)
            arrow(&ctx, CGPoint(x: a.x + 20, y: cy), CGPoint(x: b.x - 22, y: cy), gold, ease(q / 0.5))
            let lit = ease((q - 0.45) / 0.2)
            ball(&ctx, b, 15, lit > 0.5 ? gold : Color.gray.opacity(0.5), 0.5 + 0.5 * lit)
            if lit > 0 { glow(&ctx, b, 22 * lit, gold, lit) }
        case .member, .subset:
            let big = CGRect(x: cx + 10, y: cy - 38, width: 110, height: 76)
            ctx.fill(Path(ellipseIn: big), with: .color(gold.opacity(0.10)))
            ctx.stroke(Path(ellipseIn: big), with: .color(gold.opacity(0.7)), lineWidth: 1.5)
            let k = ease(q / 0.6)
            if g == .member {
                let p = CGPoint(x: cx - 90 + (big.midX - (cx - 90)) * k, y: cy - 20 * sin(k * .pi))
                ball(&ctx, p, 10, blue)
            } else {
                let w = 52.0, h = 36.0
                let r = CGRect(x: cx - 110 + (big.midX - w / 2 - (cx - 110)) * k, y: cy - h / 2, width: w, height: h)
                ctx.fill(Path(ellipseIn: r), with: .color(blue.opacity(0.25)))
                ctx.stroke(Path(ellipseIn: r), with: .color(blue), lineWidth: 1.5)
            }
        case .negate:
            let flip = ease((q - 0.3) / 0.3)
            let sc = abs(cos(flip * .pi))
            let r = CGRect(x: cx - 55 * sc, y: cy - 22, width: 110 * sc, height: 44)
            block(&ctx, r, flip < 0.5 ? gold : blue, sc > 0.3 ? (flip < 0.5 ? "真" : "假") : nil)
            text(&ctx, "¬", CGPoint(x: cx, y: 16), 18)
        case .and, .or:
            let la = ease(q / 0.3), lb = g == .and ? ease((q - 0.3) / 0.3) : 0
            ball(&ctx, CGPoint(x: cx - 60, y: cy), 13, la > 0.5 ? gold : .gray, 0.5 + 0.5 * la)
            ball(&ctx, CGPoint(x: cx + 60, y: cy), 13, lb > 0.5 ? gold : .gray, 0.5 + 0.5 * lb)
            let out = g == .and ? min(la, lb) : la
            var w = Path(); w.move(to: CGPoint(x: cx - 46, y: cy)); w.addLine(to: CGPoint(x: cx - 14, y: cy))
            w.move(to: CGPoint(x: cx + 46, y: cy)); w.addLine(to: CGPoint(x: cx + 14, y: cy))
            ctx.stroke(w, with: .color(Color.primary.opacity(0.3)), lineWidth: 1.2)
            ball(&ctx, CGPoint(x: cx, y: cy), 9 + 4 * out, out > 0.5 ? gold : .gray, 0.4 + 0.6 * out)
            text(&ctx, g == .and ? "∧" : "∨", CGPoint(x: cx, y: cy - 28), 16)
        case .product:
            let k = ease(q / 0.7)
            for i in 0..<4 { for j in 0..<3 {
                let idx = Double(i * 3 + j) / 12
                let on = ease((k - idx) * 4)
                let p = CGPoint(x: cx - 45 + Double(i) * 30, y: cy - 30 + Double(j) * 30)
                ball(&ctx, p, 5 + 2 * on, on > 0.5 ? gold : blue, 0.3 + 0.7 * on)
            } }
        case .generic:
            let k = ease(q / 0.5)
            let p = CGPoint(x: cx, y: cy)
            glow(&ctx, p, 30 * k, gold, k)
            text(&ctx, String(part.prefix(14)), p, 20)
        }
    }
}

// MARK: - 符号音标（英式，供英国教授口吻的“读法”）

let symbolPhonetics: [String: (String, String)] = [
    "∀": ("for all", "/fɔːr ɔːl/"), "∃": ("there exists", "/ðeər ɪɡˈzɪsts/"), "∧": ("and", "/ænd/"), "∨": ("or", "/ɔː/"),
    "¬": ("not", "/nɒt/"), "→": ("implies", "/ɪmˈplaɪz/"), "⇒": ("implies", "/ɪmˈplaɪz/"), "↔": ("if and only if", "/ɪf ənd ˈəʊnli ɪf/"),
    "⇔": ("if and only if", "/ɪf ənd ˈəʊnli ɪf/"), "⊢": ("proves", "/pruːvz/"), "⊨": ("entails", "/ɪnˈteɪlz/"),
    "=": ("equals", "/ˈiːkwəlz/"), "≠": ("is not equal to", "/ɪz nɒt ˈiːkwəl tuː/"), "≡": ("is identical to", "/ɪz aɪˈdentɪkəl tuː/"),
    "≈": ("approximately", "/əˈprɒksɪmətli/"), "≤": ("less than or equal to", "/les ðən ɔːr ˈiːkwəl tuː/"),
    "≥": ("greater than or equal to", "/ˈɡreɪtə ðən ɔːr ˈiːkwəl tuː/"), "<": ("less than", "/les ðən/"), ">": ("greater than", "/ˈɡreɪtə ðən/"),
    "∈": ("is an element of", "/ɪz ən ˈelɪmənt ɒv/"), "∉": ("is not an element of", "/ɪz nɒt ən ˈelɪmənt ɒv/"),
    "⊂": ("is a subset of", "/ɪz ə ˈsʌbset ɒv/"), "⊆": ("is a subset of or equal to", "/ˈsʌbset ɒv ɔːr ˈiːkwəl tuː/"),
    "⊃": ("is a superset of", "/ɪz ə ˈsuːpəset ɒv/"), "∪": ("union", "/ˈjuːniən/"), "∩": ("intersection", "/ˌɪntəˈsekʃən/"),
    "∅": ("the empty set", "/ði ˈempti set/"), "⊕": ("direct sum", "/daɪˈrekt sʌm/"), "×": ("times", "/taɪmz/"),
    "·": ("dot", "/dɒt/"), "∘": ("composed with", "/kəmˈpəʊzd wɪð/"), "+": ("plus", "/plʌs/"), "−": ("minus", "/ˈmaɪnəs/"),
    "∞": ("infinity", "/ɪnˈfɪnəti/"), "Σ": ("sigma", "/ˈsɪɡmə/"), "σ": ("sigma", "/ˈsɪɡmə/"), "α": ("alpha", "/ˈælfə/"),
    "β": ("beta", "/ˈbiːtə/"), "γ": ("gamma", "/ˈɡæmə/"), "δ": ("delta", "/ˈdeltə/"), "Δ": ("delta", "/ˈdeltə/"),
    "ι": ("iota", "/aɪˈəʊtə/"), "κ": ("kappa", "/ˈkæpə/"), "λ": ("lambda", "/ˈlæmdə/"), "μ": ("mu", "/mjuː/"),
    "π": ("pi", "/paɪ/"), "φ": ("phi", "/faɪ/"), "ψ": ("psi", "/psaɪ/"), "ω": ("omega", "/ˈəʊmɪɡə/"), "Ω": ("omega", "/ˈəʊmɪɡə/"),
    "θ": ("theta", "/ˈθiːtə/"), "τ": ("tau", "/taʊ/"), "ρ": ("rho", "/rəʊ/"), "ε": ("epsilon", "/ˈepsɪlɒn/"),
    "∴": ("therefore", "/ˈðeəfɔː/"), "∵": ("because", "/bɪˈkɒz/"), "□": ("necessarily", "/ˌnesəˈserəli/"), "◇": ("possibly", "/ˈpɒsəbli/"),
    "∑": ("sum", "/sʌm/"), "∫": ("integral", "/ˈɪntɪɡrəl/"), "∂": ("partial", "/ˈpɑːʃəl/"), "√": ("square root", "/skweə ruːt/"),
]

private let letterIPA: [Character: String] = [
    "a": "eɪ", "b": "biː", "c": "siː", "d": "diː", "e": "iː", "f": "ef", "g": "dʒiː", "h": "eɪtʃ", "i": "aɪ", "j": "dʒeɪ",
    "k": "keɪ", "l": "el", "m": "em", "n": "en", "o": "əʊ", "p": "piː", "q": "kjuː", "r": "ɑː", "s": "es", "t": "tiː",
    "u": "juː", "v": "viː", "w": "ˈdʌbəljuː", "x": "eks", "y": "waɪ", "z": "zed",
]

/// 符号的英式读法与音标；单个字母变量按字母名读（英式 z 读 zed）
func phonetic(_ sym: String) -> (String, String)? {
    if let p = symbolPhonetics[sym] { return p }
    let s = sym.trimmingCharacters(in: .whitespaces)
    if s.count == 1, let c = s.lowercased().first, let ipa = letterIPA[c] {
        return (s.uppercased() == s ? "capital \(s)" : s, "/\(ipa)/")
    }
    if s.count == 2, let c = s.lowercased().first, let ipa = letterIPA[c], s.last == "′" || s.last == "'" {
        return ("\(c) prime", "/\(ipa) praɪm/")
    }
    return nil
}

@MainActor
final class SymbolVoice {
    static let shared = SymbolVoice()
    private let synth = AVSpeechSynthesizer()
    func say(_ s: String) {
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: s)
        u.voice = AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = 0.42
        synth.speak(u)
    }
}
