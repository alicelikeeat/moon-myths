import SwiftUI

// MARK: - 全书概念星图
// 从阅读页“目录”菜单打开：整本书的概念星图，读到当前位置为止的段落都算读过，
// 当前这一段的概念点亮成金色。下面列出全书的概念，点“下一处”跳到后面第一段讲它的地方。
// 没有动画的书（几本数学书）也靠这里看到星图。

struct BookConceptMapView: View {
    let doc: ConceptDoc
    let texts: [String]
    let current: Int
    let jump: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fps: [String] = []
    /// 概念 → 讲到它的段号（升序）
    @State private var spots: [String: [Int]] = [:]

    private var here: [String] {
        guard fps.indices.contains(current) else { return [] }
        return doc.items[fps[current]] ?? []
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if fps.isEmpty {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 320)
                        } else {
                            ConceptMapCard(doc: doc, here: here,
                                           fp: here.isEmpty ? "" : fps[current],
                                           readUpTo: Set(fps.prefix(current + 1)))
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(doc.concepts) { c in
                                row(c)
                                if c.id != doc.concepts.last?.id { Divider().opacity(0.4) }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    }
                    .padding(20)
                }
            }
            .navigationTitle("概念星图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
        }
        .task {
            let t = texts, items = doc.items
            let (f, s) = await Task.detached { () -> ([String], [String: [Int]]) in
                let f = t.map(Nostr.fingerprint)
                var s: [String: [Int]] = [:]
                for (i, fp) in f.enumerated() { for c in items[fp] ?? [] { s[c, default: []].append(i) } }
                return (f, s)
            }.value
            fps = f
            spots = s
        }
        .accessibilityIdentifier("concepts.book")
    }

    private func row(_ c: ConceptNode) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(c.id)
                        .font(.system(size: 17, weight: here.contains(c.id) ? .semibold : .regular, design: .serif))
                        .foregroundStyle(here.contains(c.id) ? Moon.gold : Color.primary)
                    if let t = c.term {
                        Text(t).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Text("\(c.note) · 全书 \(c.n) \(doc.unitName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let p = next(c.id) {
                Button("下一处") { dismiss(); jump(p) }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.glass)
                    .accessibilityLabel("跳到下一段讲\(c.id)的地方")
            }
        }
        .padding(.vertical, 10)
    }

    /// 当前位置之后第一段讲这个概念的；后面没有了就从头找
    private func next(_ id: String) -> Int? {
        guard let s = spots[id], !s.isEmpty else { return nil }
        return s.first { $0 > current } ?? s.first
    }
}
