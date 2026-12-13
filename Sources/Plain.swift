import SwiftUI

// MARK: - 白话版：给普通读者的现代汉语译文 + 一句话要点
// 数据在仓库 plain/<文本id>.json，按段落指纹（与全球讨论同一算法）索引，重新分章也不会错位。

struct PlainItem: Codable, Hashable {
    let i: Int        // 写稿时的段号（仅供核对）
    let t: String     // 白话译文
    let s: String     // 一句话要点
}

struct PlainDoc: Codable {
    let textId: String
    let count: Int
    let total: Int
    let label: String?          // 如“AI 解读”：讲解是 AI 写的，界面上要注明
    let items: [String: PlainItem]
}

@MainActor
final class PlainStore {
    static let shared = PlainStore()
    private var docs: [String: PlainDoc] = [:]
    private var fetched: Set<String> = []
    private let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("plain", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func load(_ id: String) async -> PlainDoc? {
        let file = dir.appendingPathComponent("\(id).json")
        if docs[id] == nil, let data = try? Data(contentsOf: file), let doc = try? JSONDecoder().decode(PlainDoc.self, from: data) {
            docs[id] = doc
        }
        if !fetched.contains(id) {
            let result = await DataRef.fetch("plain/\(id).json")
            if let res = result, res.1 == 200, let doc = try? JSONDecoder().decode(PlainDoc.self, from: res.0) {
                try? res.0.write(to: file, options: .atomic)
                docs[id] = doc
                fetched.insert(id)
            } else if result?.1 == 404 {
                fetched.insert(id)          // 这本书还没有白话稿
            }
        }
        return docs[id]
    }

    /// 已载入的白话稿的标注（如“AI 解读”）
    func label(_ id: String) -> String? { docs[id]?.label }

    /// 只查一段（播放页用）
    func item(_ id: String, text: String) async -> PlainItem? {
        await load(id)?.items[Nostr.fingerprint(text)]
    }
}

/// 白话块：对照模式下排在原文下面；只看白话时代替原文
struct PlainBlock: View {
    let item: PlainItem
    var fontSize: Double = 17
    var alone = false
    var label: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.t)
                .font(.system(size: alone ? fontSize : fontSize - 1))
                .foregroundStyle(Color.primary.opacity(alone ? 0.92 : 0.82))
                .lineSpacing(fontSize * 0.32)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Label { Text(item.s) } icon: { Image(systemName: "lightbulb.fill") }
                .font(.system(size: fontSize - 3, weight: .medium))
                .foregroundStyle(Moon.gold)
                .fixedSize(horizontal: false, vertical: true)
            if let label {
                Text("\(label) · 以原文为准")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(alone ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if !alone { RoundedRectangle(cornerRadius: 14).fill(Moon.gold.opacity(0.07)) }
        }
        .accessibilityIdentifier("plain.block")
    }
}
