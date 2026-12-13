import Foundation

// MARK: - 人工译本与白话优先
// 《论语》原文、理雅各英译、Pure 白话按章逐一对齐。翻译时先用这些人工译文，
// 不再把文言直接交给现代机器翻译；德语、法语等没有人工译本的语言，从英译或白话转译。

/// 一段话的人工译文
struct TranslationRef: Hashable {
    let lang: String       // "en" / "zh"
    let text: String
    let credit: String     // 出处：“理雅各 James Legge 译”“Pure 白话”“原文”
    var human = true       // 白话和人工译本为 true
}

@MainActor
enum AlignedTexts {
    /// 已确认逐段对齐的版本：同一组里第 i 段互为翻译
    static let groups: [[String: (id: String, credit: String)]] = [
        ["zh": ("lunyu-zh", "原文"), "en": ("lunyu-en", "理雅各 James Legge 译")],
    ]
    private static var cache: [String: [String]] = [:]

    private static func group(of textId: String) -> [String: (id: String, credit: String)]? {
        groups.first { $0.values.contains { $0.id == textId } }
    }

    /// 这个版本有没有另一种语言的人工译本（不用下载就能判断）
    static func hasHuman(_ textId: String, target: String) -> Bool {
        guard let g = group(of: textId), let t = g[target] else { return false }
        return t.id != textId
    }

    /// 全书段落；没下载过就先下载
    static func paragraphs(_ id: String, download: Bool = true) async -> [String]? {
        if let c = cache[id] { return c }
        var doc = TextStore.readDoc(id)
        if doc == nil, download {
            await TextStore.shared.download(id)
            doc = TextStore.readDoc(id)
        }
        guard let doc else { return nil }
        let p = doc.sections.flatMap(\.paragraphs)
        cache[id] = p
        return p
    }

    /// 整本书的人工译文（按段号）；段数对不上就不用，退回机器翻译
    static func human(for textId: String, target: String) async -> (paras: [String], credit: String)? {
        guard let g = group(of: textId), let t = g[target], t.id != textId,
              let src = await paragraphs(textId), let dst = await paragraphs(t.id), src.count == dst.count else { return nil }
        return (dst, t.credit)
    }

    /// 一整段话对应的人工译文和白话。只认整段（或几乎整段），
    /// 段里挑出的一句不能拿整章译文来顶替
    static func refs(for text: String) async -> [TranslationRef] {
        let needle = squeeze(text)
        guard needle.count >= 4 else { return [] }
        for g in groups {
            // 只在已经下载的版本里找这段话，不为了查找去下载别的书
            for (lang, v) in g {
                guard let ps = await paragraphs(v.id, download: false),
                      let i = ps.firstIndex(where: { covers(needle, squeeze($0)) }) else { continue }
                var out: [TranslationRef] = []
                // 白话（原文是中文时按原文段落的指纹索引）
                if let zh = g["zh"], let zp = zh.id == v.id ? Optional(ps) : await paragraphs(zh.id), zp.indices.contains(i),
                   let item = await PlainStore.shared.item(zh.id, text: zp[i]) {
                    out.append(TranslationRef(lang: "zh", text: item.t, credit: "Pure 白话"))
                }
                for (l, other) in g where l != lang {
                    guard let op = await paragraphs(other.id), op.count == ps.count else { continue }
                    // 中文已有白话时，原文排在白话后面，只作对照
                    out.append(TranslationRef(lang: l, text: op[i], credit: other.credit, human: true))
                }
                return out
            }
        }
        return []
    }

    private static func squeeze(_ s: String) -> String {
        String(s.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.map(Character.init))
    }

    /// 选中的文字占了这一段的绝大部分
    private static func covers(_ needle: String, _ para: String) -> Bool {
        guard !para.isEmpty else { return false }
        if needle == para { return true }
        return para.contains(needle) && Double(needle.count) >= Double(para.count) * 0.8
    }
}
