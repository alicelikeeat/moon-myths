import SwiftUI

// MARK: - 概念星图
// 《论语》18 个核心概念排成一张固定的星图（仁居中，内圈德目，外圈人、学与政）。
// 《纯粹理性批判》20 个概念按全书结构排：感性 | 知性 | 理性三列，顶上“先天综合”，底下现象与物自体的边界。
// 其余每本书也都有一张（tools/concepts/books.py），十几个概念按各书的结构排。
// 每读一章（一段），涉及的概念变成金色玻璃并连线，相邻的会融在一起；读过的留下的概念和连线保留下来，
// 读得越多，星图越完整。数据由 tools/concepts/build.py、kant.py、books.py 生成，放在仓库 concepts/<文本id>.json，按需下载。

struct ConceptNode: Codable, Hashable, Identifiable {
    let id: String
    let note: String
    let x: Double
    let y: Double
    let n: Int          // 全书出现的章（段）数
    var term: String?   // 这个版本里的原词，如“Ding an sich”；《论语》没有
}

struct ConceptDoc: Codable {
    let textId: String
    let concepts: [ConceptNode]
    let edges: [[ConceptEdgeValue]]
    let items: [String: [String]]
    var unit: String?   // “章”或“段”，缺省是章

    var unitName: String { unit ?? "章" }
}

/// edges 里是 ["仁", "知", 16]：两个字符串加一个数
enum ConceptEdgeValue: Codable, Hashable {
    case s(String), n(Int)
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { self = .n(i) } else { self = .s(try c.decode(String.self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self { case .s(let s): try c.encode(s); case .n(let i): try c.encode(i) }
    }
    var string: String? {
        switch self {
        case .s(let s): return s
        case .n: return nil
        }
    }
}

@MainActor
final class ConceptStore {
    static let shared = ConceptStore()
    /// 不知道全文 id 时按语言去找的几本（老入口）；知道 id 时每本书都直接查自己的
    static let books = ["lunyu-zh", "kant-cpr-de", "kant-cpr-en"]
    private var docs: [String: ConceptDoc] = [:]
    private var fetched: Set<String> = []
    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("concepts", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func load(_ id: String) async -> ConceptDoc? {
        let file = dir.appendingPathComponent("\(id).json")
        if docs[id] == nil, let data = try? Data(contentsOf: file), let doc = try? JSONDecoder().decode(ConceptDoc.self, from: data) {
            docs[id] = doc
        }
        if !fetched.contains(id) {
            let result = await Self.fetch("concepts/\(id).json")
            if let res = result, res.1 == 200, let doc = try? JSONDecoder().decode(ConceptDoc.self, from: res.0) {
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
        // 截图用：`-conceptsRef <分支>` 从还没合并的分支读数据
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-conceptsRef"), args.indices.contains(i + 1),
           let u = URL(string: "https://raw.githubusercontent.com/alicelikeeat/moon-myths/\(args[i + 1])/\(path)") {
            if let res = try? await URLSession.shared.data(from: u), let h = res.1 as? HTTPURLResponse {
                return (res.0, h.statusCode)
            }
            return nil
        }
        #endif
        return await Task.detached { await Mirror.shared.fetch(path) }.value
    }

    /// 这一段属于哪本有星图的书，以及这段涉及的概念（知道全文 id 时，这段没讲到核心概念就是空的）。
    /// 知道全文 id 时只查那一本；不知道时按语言查（不会为别的书下载数据）。
    func lookup(text: String, textId: String? = nil, lang: String) async -> (doc: ConceptDoc, here: [String], fp: String)? {
        let candidates = textId.map { [$0] } ?? Self.books.filter { $0.hasSuffix("-" + lang) }
        guard !candidates.isEmpty else { return nil }
        let fp = Nostr.fingerprint(text)
        for id in candidates {
            guard let d = await load(id) else { continue }
            if let tags = d.items[fp], !tags.isEmpty { return (d, tags, fp) }
            // 知道是哪本书时，这段没讲到核心概念也照样给出整本书的星图（不点亮任何概念）
            if textId != nil { return (d, [], fp) }
        }
        return nil
    }

    // MARK: 读过的章（只存在本机）

    private let seenKey = "conceptSeen"
    var seen: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? [])
    }
    func markSeen(_ fp: String) {
        var s = seen
        guard !s.contains(fp) else { return }
        s.insert(fp)
        UserDefaults.standard.set(Array(s), forKey: seenKey)
    }
    #if DEBUG
    /// 截图用：`-conceptSeed N` 先把书里前 N 段记为读过
    func seed(_ doc: ConceptDoc) {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-conceptSeed"), args.indices.contains(i + 1), let n = Int(args[i + 1]),
              let paras = TextStore.readDoc(doc.textId)?.sections.flatMap(\.paragraphs) else { return }
        for p in paras.prefix(n) { markSeen(Nostr.fingerprint(p)) }
    }
    #endif
}

/// 动画下面的星图卡
struct ConceptMapCard: View {
    let doc: ConceptDoc
    let here: [String]
    let fp: String
    /// 全书星图里：读到当前位置为止的段落也算读过（不写进本机记录）
    var readUpTo: Set<String> = []
    @State private var seen: Set<String> = []
    @State private var lit = false
    @State private var selected: String?
    @Namespace private var ns
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.glassStyle) private var glassStyle

    private var hereSet: Set<String> { Set(here) }

    /// 读过的章：概念 → 章数；读过的连线
    private var history: (count: [String: Int], pairs: Set<String>) {
        var count: [String: Int] = [:]
        var pairs = Set<String>()
        for f in seen {
            guard let tags = doc.items[f] else { continue }
            for t in tags { count[t, default: 0] += 1 }
            for (i, a) in tags.enumerated() { for b in tags.dropFirst(i + 1) { pairs.insert(key(a, b)) } }
        }
        return (count, pairs)
    }
    private func key(_ a: String, _ b: String) -> String { a < b ? a + "|" + b : b + "|" + a }

    var body: some View {
        let h = history
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("概念星图", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Moon.gold)
                Spacer()
                Text(here.isEmpty ? "全书 \(doc.concepts.count) 个概念" : "这一\(doc.unitName)：" + here.joined(separator: " · "))
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(.secondary)
            }
            map(h)
                .frame(height: 290)
            caption(h)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .task(id: fp) {
            #if DEBUG
            ConceptStore.shared.seed(doc)
            #endif
            seen = ConceptStore.shared.seen.union(readUpTo)
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
            withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : glassStyle.animation(0.9)) { lit = true }
            if !fp.isEmpty { ConceptStore.shared.markSeen(fp) }
            seen = ConceptStore.shared.seen.union(readUpTo)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("概念星图。" + (here.isEmpty ? "" : "这一\(doc.unitName)涉及：" + here.joined(separator: "、") + "。") + "已读过 \(seen.filter { doc.items[$0] != nil }.count) \(doc.unitName)。")
        .accessibilityIdentifier("anim.conceptMap")
    }

    // MARK: 星图

    private func map(_ h: (count: [String: Int], pairs: Set<String>)) -> some View {
        GeometryReader { geo in
            let size = geo.size
            let pt = { (c: ConceptNode) -> CGPoint in
                CGPoint(x: 22 + c.x * (size.width - 44), y: 14 + c.y * (size.height - 28))
            }
            let byId = Dictionary(uniqueKeysWithValues: doc.concepts.map { ($0.id, $0) })
            ZStack(alignment: .topLeading) {
                // 1. 连线：全书常见连线很淡；读过的稍亮；这一章的是金线
                Canvas { ctx, _ in
                    for e in doc.edges {
                        guard e.count == 3, let a = e[0].string, let b = e[1].string, let pa = byId[a], let pb = byId[b] else { continue }
                        var path = Path(); path.move(to: pt(pa)); path.addLine(to: pt(pb))
                        let known = h.pairs.contains(key(a, b))
                        ctx.stroke(path, with: .color(.primary.opacity(known ? 0.16 : 0.05)), lineWidth: known ? 1 : 0.6)
                    }
                    if lit {
                        for (i, a) in here.enumerated() {
                            for b in here.dropFirst(i + 1) {
                                guard let pa = byId[a], let pb = byId[b] else { continue }
                                var path = Path(); path.move(to: pt(pa)); path.addLine(to: pt(pb))
                                ctx.stroke(path, with: .color(Moon.gold.opacity(0.75)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                            }
                        }
                    }
                    // 还没读到的概念：虚线小圈
                    for c in doc.concepts where h.count[c.id] == nil && !hereSet.contains(c.id) {
                        let p = pt(c)
                        ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)),
                                   with: .color(.secondary.opacity(0.5)), style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
                    }
                }
                // 2. 玻璃：读过的概念是小玻璃珠，这一章的放大成金色，靠得近的融在一起
                GlassEffectContainer(spacing: glassStyle.spacing(16)) {
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(doc.concepts.filter { h.count[$0.id] != nil || hereSet.contains($0.id) }) { c in
                            let on = lit && hereSet.contains(c.id)
                            let d: CGFloat = on ? 46 : 26
                            bead(on: on, d: d)
                                .glassEffectID(c.id, in: ns)
                                .position(pt(c))
                        }
                    }
                }
                // 光随手动：玻璃珠上的高光随手机倾斜移动（放在容器外面，不会被玻璃吃掉）。
                // 只给当前段落点亮的那几颗加：每颗珠子都加的话，节点一多就掉帧
                ForEach(doc.concepts.filter { lit && hereSet.contains($0.id) }) { c in
                    Color.clear.frame(width: 46, height: 46)
                        .tiltSheen(Circle(), strength: 0.9)
                        .position(pt(c))
                        .allowsHitTesting(false)
                }
                // 3. 字写在玻璃上面（放在容器里会被玻璃吃掉）
                ForEach(doc.concepts) { c in
                    let on = lit && hereSet.contains(c.id)
                    let known = h.count[c.id] != nil || hereSet.contains(c.id)
                    Text(c.id)
                        .font(.system(size: on ? 17 : 13, weight: on ? .semibold : .regular, design: .serif))
                        .foregroundStyle(on ? Color.primary : (known ? Color.primary.opacity(0.7) : Color.secondary.opacity(0.6)))
                        .fixedSize()
                        .position(pt(c))
                        .allowsHitTesting(false)
                }
                // 4. 点一个概念看它在全书的分量
                ForEach(doc.concepts) { c in
                    Circle().fill(Color.clear).frame(width: 44, height: 44).contentShape(.circle)
                        .position(pt(c))
                        .onTapGesture { withAnimation(.smooth) { selected = selected == c.id ? nil : c.id } }
                        .accessibilityHidden(true)
                }
            }
        }
    }

    @ViewBuilder
    private func bead(on: Bool, d: CGFloat) -> some View {
        if reduceTransparency {
            Circle().fill(on ? Moon.gold.opacity(0.35) : Color.secondary.opacity(0.18)).frame(width: d, height: d)
        } else {
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(0.1), (on ? Moon.gold : Color.gray).opacity(on ? 0.32 : 0.12)],
                                     center: UnitPoint(x: 0.5, y: 0.62), startRadius: 0, endRadius: d * 0.55))
                .frame(width: d, height: d)
                .glassEffect(Glass.regular.tint((on ? Moon.gold : Color.white).opacity(on ? 0.35 : 0.1)), in: .circle)
        }
    }

    // MARK: 说明

    private func caption(_ h: (count: [String: Int], pairs: Set<String>)) -> some View {
        Group {
            if let s = selected, let c = doc.concepts.first(where: { $0.id == s }) {
                Text("\(c.id)\(c.term.map { "（\($0)）" } ?? "")：\(c.note)。全书 \(c.n) \(doc.unitName)讲到，你读过其中 \(h.count[c.id] ?? 0) \(doc.unitName)。")
            } else {
                Text("已点亮 \(doc.concepts.filter { h.count[$0.id] != nil || hereSet.contains($0.id) }.count) / \(doc.concepts.count) 个概念 · 读过 \(seen.filter { doc.items[$0] != nil }.count) \(doc.unitName)。点一个概念看它在全书的分量。")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
    }
}
