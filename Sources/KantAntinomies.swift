import SwiftUI

// MARK: - 二律背反正反对照
// 《纯粹理性批判》先验辩证论的四组冲突：正题、反题左右并排，两边的反证法一步一步对上，
// 最后是康德自己的解决。中文的命题和论证步骤是 Pure 的 AI 解读，原文点开就能读。
// 段号是全文 JSON 里的段号（英译 kant-cpr-en、德文 kant-cpr-de 各一套）。

struct KantConflict: Identifiable {
    let id: Int
    let short: String               // 分段控件上的名字
    let idea: String                // 宇宙论理念
    let thesis: String
    let antithesis: String
    let steps: [(String, String)]   // 正题证明 | 反题证明，一行对一行
    let mathematical: Bool
    let verdict: String
    /// 段号：正题、正题证明、反题、反题证明、康德的解决
    let en: [Int]
    let de: [Int]
}

let kantConflicts: [KantConflict] = [
    KantConflict(
        id: 0, short: "时空", idea: "世界在时间、空间上的大小",
        thesis: "世界在时间上有开端，在空间上也有界限。",
        antithesis: "世界没有开端，也没有空间界限，在时间和空间上都是无限的。",
        steps: [
            ("假设世界没有开端", "假设世界有开端"),
            ("那么到此刻为止，已经流逝了一个无限的系列", "那么开端之前，是一段什么都没有的空时间"),
            ("无限的系列永远不能一步步综合完成", "空时间里没有任何东西能让世界在此刻而不是别时开始"),
            ("已经完成的无限是矛盾的", "世界根本无从开始，也是矛盾的"),
            ("所以世界有开端；空间同理，有界", "所以世界没有开端；空间同理，无界"),
        ],
        mathematical: true,
        verdict: "两边都错。它们都把“世界”当成一个本身已经给定的整体；可世界只是现象，回溯永远在进行、从不完成，既谈不上有限，也谈不上无限。",
        en: [751, 753, 757, 759, 898],
        de: [663, 664, 669, 670, 803]),
    KantConflict(
        id: 1, short: "单纯", idea: "物质的分割",
        thesis: "世界上每个复合实体都由单纯部分组成，存在的只有单纯的东西或由单纯组成的东西。",
        antithesis: "世界上没有复合物由单纯部分组成，世界上根本不存在单纯的东西。",
        steps: [
            ("假设复合实体不由单纯部分组成", "假设复合物由单纯部分组成"),
            ("在思想中去掉一切组合", "组合只能在空间中，空间的每一部分仍是空间"),
            ("就什么也不剩，连实体也没有了", "占据空间的部分本身又是复合的"),
            ("这和“复合实体存在”矛盾", "这和“单纯”矛盾"),
            ("所以必有单纯部分", "所以单纯部分不可能"),
        ],
        mathematical: true,
        verdict: "两边都错。分割只是在现象中一步步进行，既不会分到最后的单纯部分，也不能说无限多个部分已经现成地摆在那里。",
        en: [773, 775, 778, 780, 912],
        de: [683, 684, 687, 688, 817]),
    KantConflict(
        id: 2, short: "自由", idea: "事件的因果来源",
        thesis: "按自然法则的因果性不是唯一的，要解释世界上的现象，还必须承认一种自由的因果性。",
        antithesis: "没有自由，世界上的一切只按自然法则发生。",
        steps: [
            ("假设只有按自然法则的因果性", "假设存在先验意义上的自由"),
            ("每件事都以前一个状态为原因，前一个又有原因", "自由能绝对地开始一个序列，它的开端不由先前状态决定"),
            ("原因的系列永远没有第一个开端，永远不完整", "这就切断了因果法则，经验的统一不再可能"),
            ("可自然法则正是要求原因充分地先天确定，矛盾", "这样的自由在经验里找不到，只是思想中的空物，矛盾"),
            ("所以必须承认自发开始一个序列的自由", "所以只有自然，没有自由"),
        ],
        mathematical: false,
        verdict: "两边可以都对。自然因果管的是现象（经验的品格），自由属于物自体（理知的品格）。同一个行动，在现象中被决定，作为本体却可以是自由的。",
        en: [789, 791, 794, 796, 924],
        de: [697, 698, 701, 702, 830]),
    KantConflict(
        id: 3, short: "必然", idea: "现象存在的依赖",
        thesis: "世界里有某种东西，作为它的部分或原因，是绝对必然的存在者。",
        antithesis: "无论在世界之内还是之外，都不存在作为世界原因的绝对必然存在者。",
        steps: [
            ("感性世界里有一个变化的系列", "假设世界本身或其中有一个必然存在者"),
            ("每个变化都有条件，条件系列需要一个无条件者", "那么变化系列要么有一个无原因的开端，要么整体必然"),
            ("这个无条件者必须在时间中，属于感性世界", "前者违背时间中的规定，后者让偶然的部分组成必然的整体"),
            ("否则它无法开始时间中的变化", "放到世界之外也不行：它一开始起作用，就进入了时间和世界"),
            ("所以世界中有必然存在者", "所以没有必然存在者"),
        ],
        mathematical: false,
        verdict: "两边可以都对。现象的系列里一切都是偶然的；必然存在者如果有，只能在整个系列之外，作为理知的条件，不属于感性世界。",
        en: [805, 807, 810, 812, 955],
        de: [710, 711, 714, 715, 863]),
]

struct AntinomyCompareView: View {
    let textId: String
    var go: (Int) -> Void = { _ in }
    @State private var index = 0
    @State private var step = -1
    @State private var playing = false
    @State private var token = 0
    @State private var showVerdict = false
    @State private var paras: [String] = []
    @Namespace private var ns
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.glassStyle) private var glassStyle
    @Environment(\.dismiss) private var dismiss

    private var c: KantConflict { kantConflicts[index] }
    private var ids: [Int] { textId.hasSuffix("-de") ? c.de : c.en }

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Picker("冲突", selection: $index) {
                            ForEach(kantConflicts) { Text("\(["一", "二", "三", "四"][$0.id]) · \($0.short)").tag($0.id) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("antinomy.picker")

                        Text("第\(["一", "二", "三", "四"][index])个冲突：\(c.idea)")
                            .font(.system(size: 20, weight: .semibold, design: .serif))
                            .foregroundStyle(Color.primary)

                        claims
                        stepsCard
                        verdictCard
                        Text("中文命题、论证步骤和解决是 Pure 的 AI 解读，以原文为准。点卡片读原文。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("二律背反对照")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
        }
        .onChange(of: index) { _, _ in reset() }
        .task {
            paras = TextStore.readDoc(textId)?.sections.flatMap(\.paragraphs) ?? []
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-antinomy"), args.indices.contains(i + 1), let n = Int(args[i + 1]) { index = n }
            if args.contains("-antinomyDone") {
                step = c.steps.count - 1
                showVerdict = true
                return
            }
            #endif
            await play()
        }
    }

    // MARK: 正题 | 反题

    private var claims: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                claim("正题", c.thesis, para: ids[0], ok: !c.mathematical)
                claim("反题", c.antithesis, para: ids[2], ok: !c.mathematical)
            }
        }
    }

    private func claim(_ title: String, _ text: String, para: Int, ok: Bool) -> some View {
        Button { go(para) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(.caption.weight(.bold)).foregroundStyle(Moon.gold)
                    Spacer()
                    if showVerdict {
                        Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(ok ? Moon.gold : Color.primary.opacity(0.4))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if paras.indices.contains(para) {
                    Text(paras[para])
                        .font(.system(size: 12, design: .serif))
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
        .accessibilityHint("读原文")
    }

    // MARK: 论证对照

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("论证对照 · 都是反证法", systemImage: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Moon.gold)
                Spacer()
                Button {
                    Task { await play() }
                } label: {
                    Label(playing ? "播放中" : "重放", systemImage: playing ? "waveform" : "play.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.glass)
                .disabled(playing)
                .accessibilityIdentifier("antinomy.play")
            }
            GlassEffectContainer(spacing: glassStyle.spacing(6)) {
                VStack(spacing: 8) {
                    ForEach(Array(c.steps.enumerated()), id: \.offset) { i, s in
                        row(i, s.0, s.1)
                    }
                }
            }
            HStack(spacing: 10) {
                Button("读正题证明", systemImage: "text.book.closed") { go(ids[1]) }
                Button("读反题证明", systemImage: "text.book.closed") { go(ids[3]) }
            }
            .font(.caption.weight(.medium))
            .buttonStyle(.glass)
        }
        .padding(14)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private func row(_ i: Int, _ a: String, _ b: String) -> some View {
        let on = i == step
        let seen = i <= step
        return HStack(alignment: .center, spacing: 0) {
            cell(a, on: on, seen: seen)
                .glassEffectID("t\(i)", in: ns)
            ZStack {
                Rectangle()
                    .fill(Moon.gold.opacity(seen ? 0.7 : 0.15))
                    .frame(width: 14, height: on ? 2 : 1)
                Text("\(i + 1)")
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(seen ? Moon.gold : .secondary)
                    .offset(y: -9)
            }
            .frame(width: 18)
            cell(b, on: on, seen: seen)
                .glassEffectID("a\(i)", in: ns)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(i + 1) 步。正题：\(a)。反题：\(b)。")
    }

    private func cell(_ text: String, on: Bool, seen: Bool) -> some View {
        Text(text)
            .font(.system(size: 13, weight: on ? .semibold : .regular))
            .foregroundStyle(seen ? Color.primary : Color.primary.opacity(0.35))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .glassEffect(on ? Glass.regular.tint(Moon.gold.opacity(0.3)) : (seen ? .regular : .clear), in: .rect(cornerRadius: 14))
            .scaleEffect(on && !reduceMotion ? 1.02 : 1)
    }

    // MARK: 康德的解决

    private var verdictCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(c.mathematical ? "数学性的背反：两边都错" : "力学性的背反：两边可以都对",
                      systemImage: c.mathematical ? "xmark.seal" : "checkmark.seal")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Moon.gold)
                Spacer()
            }
            if showVerdict {
                Text(c.verdict)
                    .font(.system(size: 15))
                    .foregroundStyle(Color.primary.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                Button("读康德的解决", systemImage: "book") { go(ids[4]) }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.glass)
            } else {
                Text("两边的论证走完后揭晓。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(showVerdict ? Glass.regular.tint(Moon.gold.opacity(0.15)) : .regular, in: .rect(cornerRadius: 20))
        .accessibilityIdentifier("antinomy.verdict")
    }

    // MARK: 播放

    private func reset() {
        #if DEBUG
        // 截图用：`-antinomyDone` 时切换冲突也直接停在播完的样子
        if ProcessInfo.processInfo.arguments.contains("-antinomyDone") {
            token += 1
            step = c.steps.count - 1
            showVerdict = true
            return
        }
        #endif
        Task { await play() }
    }

    private func play() async {
        token += 1
        let mine = token
        playing = true
        defer { if mine == token { playing = false } }
        withAnimation(.smooth) { step = -1; showVerdict = false }
        if reduceMotion {
            step = c.steps.count - 1
            showVerdict = true
            return
        }
        for i in c.steps.indices {
            try? await Task.sleep(for: .milliseconds(i == 0 ? 400 : 1300))
            guard mine == token, !Task.isCancelled else { return }
            withAnimation(glassStyle.animation(0.6)) { step = i }
        }
        try? await Task.sleep(for: .milliseconds(1100))
        guard mine == token else { return }
        withAnimation(.spring(duration: 0.7, bounce: 0.25)) { showVerdict = true }
    }
}
