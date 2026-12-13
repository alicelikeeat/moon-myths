import SwiftUI

// MARK: - 康德术语卡
// 读《纯粹理性批判》时，每段末尾列出这段出现的关键术语（最多 4 个，康德特有的词优先）。
// 点一下弹出术语卡：通行中文译名、德文、Meiklejohn 英译用词、一句白话说明（AI 解读）。
// 数据在仓库 terms/<文本id>.json，由 tools/terms/kant.py 按德文、英文正则逐段标出。

struct KantTerm: Codable, Hashable, Identifiable {
    let zh: String
    let de: String
    let en: String
    let note: String
    let tier: Int
    var id: String { zh }
}

struct TermDoc: Codable {
    let textId: String
    let label: String?
    let terms: [KantTerm]
    let paras: [String: [Int]]

    func terms(at para: Int) -> [KantTerm] {
        (paras[String(para)] ?? []).compactMap { terms.indices.contains($0) ? terms[$0] : nil }
    }
    /// 这个术语出现在哪些段
    func occurrences(_ t: KantTerm) -> [Int] {
        guard let k = terms.firstIndex(of: t) else { return [] }
        return paras.compactMap { $0.value.contains(k) ? Int($0.key) : nil }.sorted()
    }
}

@MainActor
final class TermStore {
    static let shared = TermStore()
    private var docs: [String: TermDoc] = [:]
    private var fetched: Set<String> = []
    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("terms", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    static func hasTerms(_ textId: String) -> Bool { textId.hasPrefix("kant-cpr") }

    func load(_ id: String) async -> TermDoc? {
        guard Self.hasTerms(id) else { return nil }
        let file = dir.appendingPathComponent("\(id).json")
        if docs[id] == nil, let data = try? Data(contentsOf: file), let doc = try? JSONDecoder().decode(TermDoc.self, from: data) {
            docs[id] = doc
        }
        if !fetched.contains(id) {
            if let res = await DataRef.fetch("terms/\(id).json"), res.1 == 200,
               let doc = try? JSONDecoder().decode(TermDoc.self, from: res.0) {
                try? res.0.write(to: file, options: .atomic)
                docs[id] = doc
                fetched.insert(id)
            }
        }
        return docs[id]
    }
}

/// 读仓库数据；截图时 `-dataRef <分支>` 改读还没合并的分支
enum DataRef {
    static func fetch(_ path: String) async -> (Data, Int)? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-dataRef"), args.indices.contains(i + 1),
           let u = URL(string: "https://raw.githubusercontent.com/alicelikeeat/moon-myths/\(args[i + 1])/\(path)") {
            if let res = try? await URLSession.shared.data(from: u), let h = res.1 as? HTTPURLResponse {
                return (res.0, h.statusCode)
            }
            return nil
        }
        #endif
        return await Task.detached { await Mirror.shared.fetch(path) }.value
    }
}

/// 段末的一排术语小签
struct TermChips: View {
    let terms: [KantTerm]
    let english: Bool
    var open: (KantTerm) -> Void

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(terms) { t in
                    Button { open(t) } label: {
                        HStack(spacing: 4) {
                            Text(t.zh).font(.system(size: 12, weight: .semibold))
                            Text(english ? t.en : t.de)
                                .font(.system(size: 11, design: .serif).italic())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(t.tier == 1 ? Glass.regular.tint(Moon.gold.opacity(0.14)).interactive() : Glass.regular.interactive(), in: .capsule)
                    .accessibilityLabel("术语 \(t.zh)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("reader.terms")
    }
}

/// 术语卡
struct TermCardView: View {
    let term: KantTerm
    let doc: TermDoc
    let current: Int
    var go: (Int) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let occ = doc.occurrences(term)
        let next = occ.first { $0 > current }
        let prev = occ.last { $0 < current }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(term.zh).font(.system(size: 30, weight: .semibold, design: .serif))
                    Spacer()
                    Text("全书 \(occ.count) 段").font(.caption).foregroundStyle(.secondary)
                }
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        lang("德文", term.de)
                        lang("Meiklejohn 英译", term.en)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Label("一句话", systemImage: "lightbulb.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Moon.gold)
                    Text(term.note)
                        .font(.system(size: 17))
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if let p = prev {
                        Button("上一次出现", systemImage: "chevron.up") { go(p) }
                    }
                    if let n = next {
                        Button("下一次出现", systemImage: "chevron.down") { go(n) }
                    }
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.glass)
                Text("中文译名参照李秋零、邓晓芒译本；说明是 Pure 的\(doc.label ?? "AI 解读")，以原文为准。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(22)
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("term.card")
    }

    private func lang(_ label: String, _ word: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(word).font(.system(size: 16, design: .serif).italic())
                .lineLimit(2).minimumScaleFactor(0.8)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }
}

/// 术语表：全部术语，可搜中、德、英
struct TermGlossaryView: View {
    let doc: TermDoc
    let current: Int
    var go: (Int) -> Void = { _ in }
    @State private var query = ""
    @State private var open: KantTerm?
    @Environment(\.dismiss) private var dismiss

    private var shown: [KantTerm] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return doc.terms }
        return doc.terms.filter { [$0.zh, $0.de, $0.en].contains { $0.lowercased().contains(q) } }
    }

    var body: some View {
        NavigationStack {
            List(shown) { t in
                Button { open = t } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(t.zh).font(.system(size: 17, weight: .semibold))
                            Text(t.de).font(.system(size: 13, design: .serif).italic()).foregroundStyle(.secondary)
                        }
                        Text(t.note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $query, prompt: "中文、德文或英文")
            .navigationTitle("康德术语 \(doc.terms.count) 条")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
            .sheet(item: $open) { t in
                TermCardView(term: t, doc: doc, current: current) { p in open = nil; go(p) }
            }
        }
        .task {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-glossaryQuery"), args.indices.contains(i + 1) { query = args[i + 1] }
            #endif
        }
    }
}
