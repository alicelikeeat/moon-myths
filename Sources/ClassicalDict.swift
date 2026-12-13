import SwiftUI

// MARK: - 文言字典
// 逐字翻译读《论语》时，按字（和集注解释过的词）排开原文，不用现代分词器；
// 点一个字，释义卡先给它在这一章的意思（朱熹《论语集注》的训诂原文），再给机器翻译。
// 字义由 tools/dict/build.py 提取，放在仓库 dict/<文本id>.json，按段落指纹索引，按需下载，增补不用发版。

struct ClassicalEntry: Codable, Hashable {
    let c: String     // 原文里的字或词
    let g: String     // 集注原文，如“習，鳥數飛也”
    let bh: String?   // AI 撰写的白话解释（不是集注原文，界面上单独标明）
    /// 去掉开头的字和逗号，只留解释：“鳥數飛也”
    var meaning: String {
        if let r = g.range(of: "，") { return String(g[r.upperBound...]) }
        return g
    }
}

struct ClassicalDictDoc: Codable {
    let textId: String
    let source: String
    let items: [String: [ClassicalEntry]]
}

@MainActor
final class ClassicalDictStore {
    static let shared = ClassicalDictStore()
    /// 有字典的书
    static let books: Set<String> = ["lunyu-zh"]
    private var docs: [String: ClassicalDictDoc] = [:]
    private var fetched: Set<String> = []
    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("dict", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func load(_ id: String) async -> ClassicalDictDoc? {
        let file = dir.appendingPathComponent("\(id).json")
        if docs[id] == nil, let data = try? Data(contentsOf: file), let doc = try? JSONDecoder().decode(ClassicalDictDoc.self, from: data) {
            docs[id] = doc
        }
        if !fetched.contains(id) {
            let result = await Self.fetch("dict/\(id).json")
            if let res = result, res.1 == 200, let doc = try? JSONDecoder().decode(ClassicalDictDoc.self, from: res.0) {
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
        // 截图用：`-dictRef <分支>` 从还没合并的分支读字典数据
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-dictRef"), args.indices.contains(i + 1),
           let u = URL(string: "https://raw.githubusercontent.com/alicelikeeat/moon-myths/\(args[i + 1])/\(path)") {
            if let res = try? await URLSession.shared.data(from: u), let h = res.1 as? HTTPURLResponse {
                return (res.0, h.statusCode)
            }
            return nil
        }
        #endif
        return await Task.detached { await Mirror.shared.fetch(path) }.value
    }

    /// 这一段的字义（没有就是空）
    func entries(book: String, text: String) async -> (list: [ClassicalEntry], source: String) {
        guard Self.books.contains(book), let d = await load(book) else { return ([], "") }
        return (d.items[Nostr.fingerprint(text)] ?? [], d.source)
    }
}

/// 文言按字切：集注解释过的词（如“北辰”“疏食”）整体算一个，其余一字一个；标点挂在字后，左引号挂在字前
func classicalTokens(_ text: String, words: [String]) -> [GlossToken] {
    let chars = Array(text)
    let multi = words.filter { $0.count > 1 }.sorted { $0.count > $1.count }
    let stops: Set<Character> = ["。", "？", "！", "；"]
    func isHan(_ c: Character) -> Bool { c.unicodeScalars.contains { $0.properties.isIdeographic } }
    var out: [GlossToken] = []
    var lead = ""
    var sentence = 0
    var i = 0
    while i < chars.count {
        let c = chars[i]
        guard isHan(c) else {
            if c.isWhitespace { i += 1; continue }
            if ["「", "『", "（", "《", "“"].contains(c) || out.isEmpty {
                lead.append(c)
            } else if let last = out.popLast() {
                out.append(GlossToken(id: last.id, text: last.text + String(c), word: last.word, sentence: last.sentence))
            }
            if stops.contains(c) { sentence += 1 }
            i += 1
            continue
        }
        var w = String(c)
        for m in multi where i + m.count <= chars.count && String(chars[i..<(i + m.count)]) == m {
            w = m
            break
        }
        out.append(GlossToken(id: out.count, text: lead + w, word: w, sentence: sentence))
        lead = ""
        i += w.count
    }
    return out
}
