import SwiftUI

// MARK: - 《纯粹理性批判》全书结构图
// 康德自己说这本书是按“建筑术”盖起来的：序言和导论是山墙，先验要素论的感性论、分析论、辩证论是三根柱子，
// 先验方法论是台基。每一块标出读到哪里：读过的亮，正在读的是金色，点哪块跳到哪里。
// 段号是全文 JSON 里的段号（英译 kant-cpr-en、德文 kant-cpr-de 各一套），由 tools/structure/kant.py 核对。

struct KantPart: Identifiable {
    let id: String          // 中文名
    let note: String        // 一句白话（AI 解读）
    let en: Int
    let de: Int
}

enum KantStructure {
    static let pediment: [KantPart] = [
        KantPart(id: "序言", note: "形而上学的困境与“哥白尼式革命”", en: 78, de: 8),
        KantPart(id: "导论", note: "先天综合判断如何可能", en: 129, de: 33),
    ]
    /// 先验要素论的三根柱子：标题、对应的能力、各块
    static let columns: [(title: String, faculty: String, parts: [KantPart])] = [
        ("先验感性论", "感性", [
            KantPart(id: "空间", note: "外感官的先天形式", en: 168, de: 74),
            KantPart(id: "时间", note: "内感官的先天形式", en: 189, de: 97),
        ]),
        ("先验分析论", "知性", [
            KantPart(id: "逻辑导论", note: "普遍逻辑与先验逻辑", en: 222, de: 127),
            KantPart(id: "范畴", note: "从判断表推出十二范畴", en: 243, de: 150),
            KantPart(id: "演绎", note: "范畴为什么对经验有效", en: 285, de: 194),
            KantPart(id: "图型法", note: "范畴怎样用到直观上", en: 358, de: 270),
            KantPart(id: "原理", note: "知性的先天原理，如因果律", en: 390, de: 302),
            KantPart(id: "现象与本体", note: "知识的边界", en: 542, de: 452),
        ]),
        ("先验辩证论", "理性", [
            KantPart(id: "先验幻相", note: "理性自然会产生的错觉", en: 603, de: 514),
            KantPart(id: "谬误推理", note: "关于灵魂的错误推理", en: 666, de: 579),
            KantPart(id: "二律背反", note: "关于世界整体的正反冲突", en: 718, de: 629),
            KantPart(id: "理想", note: "上帝存在的证明为什么都失败", en: 966, de: 874),
            KantPart(id: "调节性使用", note: "理念不构成知识，却能指引研究", en: 1079, de: 990),
        ]),
    ]
    static let base: [KantPart] = [
        KantPart(id: "训练", note: "防止理性越界", en: 1144, de: 1057),
        KantPart(id: "法规", note: "理性的实践目的", en: 1244, de: 1163),
        KantPart(id: "建筑术", note: "知识怎样成为体系", en: 1302, de: 1226),
        KantPart(id: "历史", note: "纯粹理性的历史", en: 1330, de: 1255),
    ]
    static var all: [KantPart] { pediment + columns.flatMap(\.parts) + base }

    static func start(_ p: KantPart, _ textId: String) -> Int { textId.hasSuffix("-de") ? p.de : p.en }
    /// 这一块的段落范围（到下一块开始为止）
    static func range(_ p: KantPart, _ textId: String, total: Int) -> Range<Int> {
        let list = all
        let i = list.firstIndex { $0.id == p.id } ?? 0
        let s = start(p, textId)
        let e = i + 1 < list.count ? start(list[i + 1], textId) : total
        return s..<max(s + 1, e)
    }
}

struct KantStructureView: View {
    let textId: String
    let total: Int
    let current: Int
    var go: (Int) -> Void = { _ in }
    @State private var selected: String?
    @State private var appeared = false
    @Namespace private var ns
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var furthest: Int { max(ReaderPrefs.furthest(textId), current) }

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(spacing: 14) {
                        summary
                        GlassEffectContainer(spacing: 8) {
                            VStack(spacing: 12) {
                                pediment
                                elements
                                methodBase
                            }
                        }
                        detail
                        Text("每块一句话的说明是 Pure 的 AI 解读。读过的块变亮，金色是你现在读到的地方。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("全书结构")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
        }
        .task {
            selected = KantStructure.all.first { KantStructure.range($0, textId, total: total).contains(current) }?.id
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.9, bounce: 0.2)) { appeared = true }
        }
    }

    private var summary: some View {
        let pct = Int(Double(min(furthest + 1, total)) / Double(max(total, 1)) * 100)
        let here = KantStructure.all.first { KantStructure.range($0, textId, total: total).contains(current) }
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(here.map { "你在：\($0.id)" } ?? "还没开始读")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                Text("最远读到第 \(min(furthest + 1, total)) 段 · 全书 \(total) 段")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(pct)%")
                .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(Moon.gold)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    // MARK: 山墙：序言 · 导论

    private var pediment: some View {
        VStack(spacing: 8) {
            Text("纯粹理性批判")
                .font(.system(size: 15, weight: .semibold, design: .serif))
                .foregroundStyle(Color.primary.opacity(0.8))
            HStack(spacing: 8) {
                ForEach(KantStructure.pediment) { block($0, wide: true) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background {
            // 三角山墙的轮廓
            Canvas { ctx, size in
                var p = Path()
                p.move(to: CGPoint(x: 6, y: size.height - 4))
                p.addLine(to: CGPoint(x: size.width / 2, y: 2))
                p.addLine(to: CGPoint(x: size.width - 6, y: size.height - 4))
                ctx.stroke(p, with: .color(Moon.gold.opacity(0.35)), lineWidth: 1)
            }
        }
    }

    // MARK: 三根柱子：感性 | 知性 | 理性

    private var elements: some View {
        VStack(spacing: 8) {
            Text("一 · 先验要素论")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Moon.gold)
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(KantStructure.columns.enumerated()), id: \.offset) { i, col in
                    VStack(spacing: 6) {
                        VStack(spacing: 1) {
                            Text(col.title).font(.system(size: 12, weight: .semibold))
                            Text(col.faculty).font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        ForEach(Array(col.parts.enumerated()), id: \.element.id) { k, p in
                            block(p, wide: false)
                                .offset(y: appeared || reduceMotion ? 0 : CGFloat(30 + k * 12))
                                .opacity(appeared ? 1 : 0)
                                .animation((reduceMotion ? Animation.easeInOut(duration: 0.2) : .spring(duration: 0.8, bounce: 0.25))
                                    .delay(reduceMotion ? 0 : Double(i) * 0.08 + Double(k) * 0.05), value: appeared)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: 台基：先验方法论

    private var methodBase: some View {
        VStack(spacing: 8) {
            Text("二 · 先验方法论")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Moon.gold)
            HStack(spacing: 6) {
                ForEach(KantStructure.base) { block($0, wide: false) }
            }
        }
    }

    // MARK: 一块

    private enum Mark { case read, here, ahead }

    private func state(_ p: KantPart) -> Mark {
        let r = KantStructure.range(p, textId, total: total)
        if r.contains(current) { return .here }
        if r.upperBound <= furthest + 1 { return .read }
        return .ahead
    }

    private func block(_ p: KantPart, wide: Bool) -> some View {
        let s = state(p)
        let r = KantStructure.range(p, textId, total: total)
        let partial = s == .ahead && furthest >= r.lowerBound
        let on = selected == p.id
        return Button {
            withAnimation(.smooth) { selected = selected == p.id ? nil : p.id }
        } label: {
            HStack(spacing: 4) {
                if s == .here {
                    Circle().fill(Moon.gold).frame(width: 6, height: 6)
                } else if s == .read {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Moon.gold.opacity(0.8))
                }
                Text(p.id)
                    .font(.system(size: 13, weight: s == .here ? .semibold : .regular))
                    .foregroundStyle(s == .ahead && !partial ? Color.primary.opacity(0.55) : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.vertical, wide ? 10 : 9)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(glass(s, on: on), in: .rect(cornerRadius: 12))
        .glassEffectID(p.id, in: ns)
        .accessibilityLabel("\(p.id)，\(s == .here ? "正在读" : s == .read ? "读过" : "未读")")
        .accessibilityIdentifier("structure.\(p.id)")
    }

    private func glass(_ s: Mark, on: Bool) -> Glass {
        switch s {
        case .here: return Glass.regular.tint(Moon.gold.opacity(0.4)).interactive()
        case .read: return Glass.regular.tint(Moon.gold.opacity(on ? 0.2 : 0.1)).interactive()
        case .ahead: return (on ? Glass.regular : Glass.clear).interactive()
        }
    }

    // MARK: 点开的块

    @ViewBuilder
    private var detail: some View {
        if let id = selected, let p = KantStructure.all.first(where: { $0.id == id }) {
            let r = KantStructure.range(p, textId, total: total)
            let read = max(0, min(furthest + 1, r.upperBound) - r.lowerBound)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(p.id).font(.system(size: 18, weight: .semibold, design: .serif))
                    Spacer()
                    Text("第 \(r.lowerBound + 1)–\(r.upperBound) 段").font(.caption).foregroundStyle(.secondary)
                }
                Text(p.note).font(.subheadline).foregroundStyle(Color.primary.opacity(0.85))
                ProgressView(value: Double(read), total: Double(r.count)).tint(Moon.gold)
                HStack {
                    Button("从头读", systemImage: "book") { go(r.lowerBound) }
                    if r.contains(current) {
                        Button("回到读到的地方", systemImage: "bookmark") { go(current) }
                    }
                }
                .font(.caption.weight(.medium))
                .buttonStyle(.glass)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
            .transition(.opacity.combined(with: .move(edge: .bottom)))
            .accessibilityIdentifier("structure.detail")
        }
    }
}
