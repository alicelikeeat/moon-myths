import SwiftUI

// MARK: - 字会动：原文就是动画
// 每一拍，原文里的关键字从句子里浮起成一小块玻璃，下面浮出朱熹集注的字义（如“習，鳥數飛也”），
// 这一拍讲完再落回原位。字义取自集注原文，由 tools/keys/build.py 提取，放在仓库 keys/<文本id>.json，
// 按段落指纹索引；和白话一样按需下载，增补不需要发新版。

struct KeyGloss: Codable, Hashable {
    let c: String     // 原文里的字或词
    let g: String     // 集注原文片段
    let b: Int        // 第几拍
    let bh: String?   // AI 撰写的白话解释（不是集注原文，界面上单独标明）
}

struct KeyGlossDoc: Codable {
    let textId: String
    let source: String
    let items: [String: [KeyGloss]]
}

@MainActor
final class KeyGlossStore {
    static let shared = KeyGlossStore()
    /// 有字义数据的书
    static let books = ["lunyu-zh"]
    private var docs: [String: KeyGlossDoc] = [:]
    private var fetched: Set<String> = []
    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("keys", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func load(_ id: String) async -> KeyGlossDoc? {
        let file = dir.appendingPathComponent("\(id).json")
        if docs[id] == nil, let data = try? Data(contentsOf: file), let doc = try? JSONDecoder().decode(KeyGlossDoc.self, from: data) {
            docs[id] = doc
        }
        if !fetched.contains(id) {
            let result = await Self.fetch("keys/\(id).json")
            if let res = result, res.1 == 200, let doc = try? JSONDecoder().decode(KeyGlossDoc.self, from: res.0) {
                try? res.0.write(to: file, options: .atomic)
                docs[id] = doc
                fetched.insert(id)
            } else if result?.1 == 404 {
                fetched.insert(id)
            }
        }
        return docs[id]
    }

    private static func fetch(_ path: String) async -> (Data, Int)? {
        #if DEBUG
        // 截图用：`-keysRef <分支>` 从还没合并的分支读字义数据
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-keysRef"), args.indices.contains(i + 1),
           let u = URL(string: "https://raw.githubusercontent.com/alicelikeeat/moon-myths/\(args[i + 1])/\(path)") {
            if let res = try? await URLSession.shared.data(from: u), let h = res.1 as? HTTPURLResponse {
                return (res.0, h.statusCode)
            }
            return nil
        }
        #endif
        return await Task.detached { await Mirror.shared.fetch(path) }.value
    }

    /// 这一段的字义；只给中文原文查（不为外文段落去下载）
    func item(text: String) async -> (glosses: [KeyGloss], source: String)? {
        guard text.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) else { return nil }
        let fp = Nostr.fingerprint(text)
        for id in Self.books {
            if let d = await load(id), let g = d.items[fp], !g.isEmpty { return (g, d.source) }
        }
        return nil
    }
}

// MARK: - 逐字动画

/// 标记要浮起的字
struct KeyLift: TextAttribute {}

/// 关键字浮起、放大，背后是一小块仿玻璃；其余文字稍稍变淡
struct KeyLiftRenderer: TextRenderer, Animatable {
    var lift: Double
    var move: Bool

    var animatableData: Double {
        get { lift }
        set { lift = newValue }
    }

    var displayPadding: EdgeInsets { EdgeInsets(top: 44, leading: 14, bottom: 10, trailing: 14) }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        for line in layout {
            for run in line {
                guard run[KeyLift.self] != nil else {
                    var c = ctx
                    c.opacity = 1 - 0.45 * lift
                    c.draw(run)
                    continue
                }
                let r = run.typographicBounds.rect
                var c = ctx
                if move {
                    c.translateBy(x: 0, y: -lift * r.height * 0.8)
                    let s = 1 + 0.25 * lift
                    c.translateBy(x: r.midX, y: r.midY)
                    c.scaleBy(x: s, y: s)
                    c.translateBy(x: -r.midX, y: -r.midY)
                }
                if lift > 0.01 {
                    let chip = Path(roundedRect: r.insetBy(dx: -7, dy: -5), cornerRadius: 10)
                    var g = c
                    g.addFilter(.shadow(color: .black.opacity(0.16 * lift), radius: 6, y: 3))
                    g.fill(chip, with: .linearGradient(
                        Gradient(colors: [.white.opacity(0.55 * lift), .white.opacity(0.18 * lift)]),
                        startPoint: CGPoint(x: r.midX, y: r.minY - 5), endPoint: CGPoint(x: r.midX, y: r.maxY + 5)))
                    c.stroke(chip, with: .color(.white.opacity(0.7 * lift)), lineWidth: 0.8)
                }
                c.draw(run)
            }
        }
    }
}

/// 动画下面的“字义”卡：跟着节拍走
struct KeyCharsCard: View {
    let text: String
    let glosses: [KeyGloss]
    let source: String
    let clock: PlaybackClock
    let durations: [Double]
    @AppStorage("keyCharsMove") private var moveChars = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !clock.playing)) { ctx in
            let p = position(clock.time(ctx.date.timeIntervalSinceReferenceDate))
            let ks = self.keys(for: p.beat)
            content(keys: ks.list, lift: ks.current ? lift(p.phase, p.dur) : 0)
        }
    }

    @ViewBuilder
    private func content(keys: [KeyGloss], lift: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("字义", systemImage: "character.book.closed")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Moon.gold)
            clauseText(keys)
                .font(.system(size: 22, design: .serif))
                .foregroundStyle(Color.primary)
                .textRenderer(KeyLiftRenderer(lift: lift, move: moveChars && !reduceMotion))
                .padding(.top, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(keys, id: \.self) { k in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(k.g)
                            .font(.system(size: 16, design: .serif))
                            .foregroundStyle(Color.primary.opacity(0.85))
                        if let bh = k.bh {
                            Text(bh)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .frame(minHeight: glosses.contains { $0.bh != nil } ? 96 : 46, alignment: .topLeading)   // 有白话时留够两条的高度，换拍不跳
            .opacity(lift)
            .offset(y: moveChars && !reduceMotion ? (1 - lift) * 8 : 0)
            Label(glosses.contains { $0.bh != nil } ? source + " · 白话为 AI 解释" : source, systemImage: "book.closed")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("字义：" + keys.map { k in k.bh.map { k.g + "。白话（AI 解释）：" + $0 } ?? k.g }.joined(separator: "；"))
        .accessibilityIdentifier("anim.keyChars")
    }

    // MARK: 节拍（与 SceneRuntime 相同：每轮末尾停 2.5 秒）

    private func position(_ t: Double) -> (beat: Int, phase: Double, dur: Double) {
        let total = durations.reduce(0, +) + 2.5
        guard total > 0, !durations.isEmpty else { return (0, 0, 1) }
        var u = (t / total - (t / total).rounded(.down)) * total
        for (i, d) in durations.enumerated() {
            if u < d { return (i, u, d) }
            u -= d
        }
        return (durations.count - 1, .infinity, durations.last ?? 1)   // 末尾停顿：字已落回
    }

    /// 这一拍的字；这一拍没有就显示下一组（不浮起），卡片不跳动
    private func keys(for beat: Int) -> (list: [KeyGloss], current: Bool) {
        let last = max(0, durations.count - 1)
        let now = glosses.filter { min($0.b, last) == beat }
        if !now.isEmpty { return (now, true) }
        let next = glosses.first { min($0.b, last) > beat } ?? glosses.first
        return (glosses.filter { $0.b == next?.b }, false)
    }

    /// 浮起 0.3→1.0 秒，落回在这一拍最后 0.9 秒
    private func lift(_ p: Double, _ d: Double) -> Double {
        guard p.isFinite else { return 0 }
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
            let t = min(1, max(0, (x - a) / (b - a)))
            return t * t * (3 - 2 * t)
        }
        return smooth(0.3, 1.0, p) * (1 - smooth(d - 0.9, d - 0.2, p))
    }

    // MARK: 句子

    /// 关键字所在的那一句（到句号、问号、引号为止；太长就收到逗号）
    private func clauseText(_ keys: [KeyGloss]) -> Text {
        let s = text
        guard let first = keys.first, let r0 = s.range(of: first.c) else { return Text(verbatim: s) }
        var ranges = [r0]
        for k in keys.dropFirst() {
            if let r = s.range(of: k.c, range: ranges.last!.upperBound..<s.endIndex) { ranges.append(r) }
        }
        let stops: Set<Character> = ["。", "？", "！", "；", "「", "」", "『", "』", "\n"]
        let commas: Set<Character> = stops.union(["，", "："])
        func bounds(_ set: Set<Character>) -> Range<String.Index> {
            var lo = r0.lowerBound
            while lo > s.startIndex, !set.contains(s[s.index(before: lo)]) { lo = s.index(before: lo) }
            var hi = ranges.last!.upperBound
            while hi < s.endIndex, !set.contains(s[hi]) { hi = s.index(after: hi) }
            if hi < s.endIndex, s[hi] != "「", s[hi] != "『" { hi = s.index(after: hi) }
            return lo..<hi
        }
        var clause = bounds(stops)
        if s.distance(from: clause.lowerBound, to: clause.upperBound) > 30 { clause = bounds(commas) }
        var t = Text(verbatim: "")
        var cursor = clause.lowerBound
        for r in ranges where r.lowerBound >= cursor && r.upperBound <= clause.upperBound {
            t = t + Text(verbatim: String(s[cursor..<r.lowerBound])) + Text(verbatim: String(s[r])).customAttribute(KeyLift())
            cursor = r.upperBound
        }
        return t + Text(verbatim: String(s[cursor..<clause.upperBound]))
    }
}
