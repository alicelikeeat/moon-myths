import SwiftUI

// MARK: - 至高级段落：形式化公式 + 数学分析
// 剧本里的 formula 被切成几段（steps），随动画节拍逐段点亮；下面是整段的数学分析和符号读法。

struct FormulaStep: Codable, Hashable {
    let part: String        // 公式里的原文片段（忽略空格比较）
    let note: String        // 通俗说明
}

struct ParagraphMathPanel: View {
    let scene: AnimScene
    let clock: PlaybackClock
    let durations: [Double]
    var onTranslate: (String) -> Void = { _ in }
    var onEudic: (String) -> Void = { _ in }

    private var steps: [FormulaStep] { scene.steps ?? [] }

    /// 与 SceneRuntime 相同的节拍划分（每轮末尾停 2.5 秒）
    private func beatIndex(_ t: Double) -> Int {
        let total = durations.reduce(0, +) + 2.5
        guard total > 0 else { return 0 }
        var u = fract(t / total) * total
        for (i, d) in durations.enumerated() { if u < d { return i }; u -= d }
        return durations.count - 1
    }

    /// 这一拍点亮第几段：剧本写了 f 就用 f，否则按节拍比例
    private func stepIndex(_ beat: Int) -> Int? {
        guard !steps.isEmpty else { return nil }
        if scene.beats.indices.contains(beat), let f = scene.beats[beat].f { return min(max(0, f), steps.count - 1) }
        let nb = max(1, scene.beats.count)
        return min(steps.count - 1, beat * steps.count / nb)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let f = scene.formula {
                TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                    let b = beatIndex(clock.time(ctx.date.timeIntervalSinceReferenceDate))
                    formulaCard(f, step: stepIndex(b))
                }
            }
            if let a = scene.analysis {
                VStack(alignment: .leading, spacing: 8) {
                    Label("数学分析", systemImage: "function")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Moon.gold)
                    SelectableText(text: a, size: 15, serif: false, opacity: 0.85, lineSpacing: 5,
                                   onTranslate: onTranslate, onEudic: onEudic)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
            }
            let syms = symbolRows
            if !syms.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label("符号读法", systemImage: "character.book.closed")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Moon.gold)
                    ForEach(syms, id: \.0) { row in
                        let ph = phonetic(row.0)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(row.0).font(.system(size: 17, design: .serif)).frame(minWidth: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                if let ph {
                                    // 英式读法 + 音标，点一下用英音读出来
                                    Button { SymbolVoice.shared.say(ph.0) } label: {
                                        HStack(spacing: 5) {
                                            Text(ph.0).font(.system(size: 13, design: .serif)).italic()
                                            Text(ph.1).font(.system(size: 13)).foregroundStyle(Moon.gold)
                                            Image(systemName: "speaker.wave.2.fill").font(.caption2).foregroundStyle(Moon.gold.opacity(0.8))
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("math.phonetic")
                                }
                                if !row.1.isEmpty && row.1 != row.0 { Text(row.1).font(.caption).foregroundStyle(.secondary) }
                                Text(row.2).font(.system(size: 14))
                            }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
            }
        }
        .accessibilityIdentifier("anim.math")
    }

    private func formulaCard(_ f: String, step: Int?) -> some View {
        let tokens = formulaTokens(f)
        let lit: Set<Int> = step.map { Set(stepTokenRanges(tokens, steps[$0].part)) } ?? []
        return VStack(alignment: .leading, spacing: 12) {
            FlowLayout(spacing: 3, lineSpacing: 8) {
                ForEach(Array(tokens.enumerated()), id: \.offset) { i, tok in
                    Text(tok)
                        .font(.system(size: 19, design: .serif))
                        .foregroundStyle(lit.isEmpty || lit.contains(i) ? Moon.gold : Color.primary.opacity(0.35))
                        .scaleEffect(lit.contains(i) ? 1.08 : 1)
                        .animation(.smooth(duration: 0.5), value: step)
                }
            }
            .frame(maxWidth: .infinity)
            // 精致级数学动画：跟着当前步骤演示主运算符
            MathMotionStage(part: step.map { steps[$0].part } ?? f, stepID: step ?? -1)
            if !steps.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(s.part).font(.system(size: 13, design: .serif))
                                .foregroundStyle(i == step ? Moon.gold : Color.primary.opacity(0.5))
                            Text(s.note).font(.system(size: 13))
                                .foregroundStyle(Color.primary.opacity(i == step ? 0.9 : 0.45))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .animation(.smooth(duration: 0.4), value: step)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    /// 剧本自带的读法优先；再补上公式里出现的、全局词表认识的符号
    private var symbolRows: [(String, String, String)] {
        var out: [(String, String, String)] = []
        var seen = Set<String>()
        for (k, v) in (scene.symbols ?? [:]).sorted(by: { $0.key < $1.key }) {
            let parts = v.components(separatedBy: "｜")
            out.append((k, parts.count > 1 ? parts[0] : "", parts.last ?? v)); seen.insert(k)
        }
        if let f = scene.formula {
            for tok in formulaTokens(f) {
                if seen.contains(tok) { continue }
                if let g = symbolGlossary.first(where: { $0.0 == tok }) { out.append(g); seen.insert(tok) }
            }
        }
        return out
    }
}
