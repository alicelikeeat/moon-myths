import SwiftUI

// MARK: - 动画语言
// 动画里的文字（标题、每拍讲解、标签、题注、公式分步说明、数学分析）可以切换成其他语言。
// 用免费的在线翻译，结果按“语言 + 段落”缓存在本机，第二次打开立即可用。

enum AnimLang: String, CaseIterable, Identifiable {
    case zh, en, de, fr, ja, ko, es, ru
    var id: String { rawValue }
    var label: String {
        switch self {
        case .zh: "中文"
        case .en: "English"
        case .de: "Deutsch"
        case .fr: "Français"
        case .ja: "日本語"
        case .ko: "한국어"
        case .es: "Español"
        case .ru: "Русский"
        }
    }
    static var current: AnimLang { AnimLang(rawValue: UserDefaults.standard.string(forKey: "animLang") ?? "zh") ?? .zh }
}

actor AnimTranslator {
    static let shared = AnimTranslator()
    private var memo: [String: AnimScene] = [:]
    private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("animTr", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private func hasCJK(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) || (0xF900...0xFAFF).contains($0.value) }
    }

    /// 把一段动画的文字译成目标语言；原文就是中文，选中文时原样返回
    func translate(_ scene: AnimScene, to lang: AnimLang) async -> AnimScene? {
        if lang == .zh { return scene }
        let key = "\(lang.rawValue)-\(abs(scene.anchor.hashValue &+ scene.title.hashValue))"
        if let m = memo[key] { return m }
        let file = dir.appendingPathComponent(stableName(lang, scene) + ".json")
        if let d = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(AnimScene.self, from: d) {
            memo[key] = s; return s
        }
        guard let data = try? JSONEncoder().encode(scene),
              var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // 1. 收集要翻译的字符串（只收含汉字的）
        var texts: [String] = []
        func want(_ s: String?) { if let s, !s.isEmpty, hasCJK(s), !texts.contains(s) { texts.append(s) } }
        want(root["title"] as? String); want(root["caption"] as? String); want(root["analysis"] as? String)
        for e in root["elements"] as? [[String: Any]] ?? [] { want(e["label"] as? String) }
        for b in root["beats"] as? [[String: Any]] ?? [] {
            want(b["headline"] as? String)
            for (_, p) in b["set"] as? [String: [String: Any]] ?? [:] { want(p["label"] as? String) }
        }
        for s in root["steps"] as? [[String: Any]] ?? [] { want(s["note"] as? String) }
        guard !texts.isEmpty else { return scene }

        // 2. 分批翻译
        var map: [String: String] = [:]
        var i = 0
        while i < texts.count {
            let chunk = Array(texts[i..<min(i + 12, texts.count)])
            guard let r = await OnlineTranslator.shared.translate(chunk, from: "zh", to: lang.rawValue), r.count == chunk.count else { return nil }
            for (a, b) in zip(chunk, r) where !b.isEmpty { map[a] = b }
            i += 12
        }
        func tr(_ v: Any?) -> Any? { (v as? String).flatMap { map[$0] } ?? v }

        // 3. 写回
        root["title"] = tr(root["title"]); root["caption"] = tr(root["caption"]); root["analysis"] = tr(root["analysis"])
        root["elements"] = (root["elements"] as? [[String: Any]])?.map { e in var e = e; e["label"] = tr(e["label"]); return e }
        root["beats"] = (root["beats"] as? [[String: Any]])?.map { b in
            var b = b
            b["headline"] = tr(b["headline"])
            if let set = b["set"] as? [String: [String: Any]] {
                b["set"] = set.mapValues { p in var p = p; if p["label"] != nil { p["label"] = tr(p["label"]) }; return p }
            }
            return b
        }
        root["steps"] = (root["steps"] as? [[String: Any]])?.map { s in var s = s; s["note"] = tr(s["note"]); return s }
        // 去掉翻译时补出的 nil
        for k in ["caption", "analysis", "steps"] where root[k] is NSNull { root.removeValue(forKey: k) }
        guard let out = try? JSONSerialization.data(withJSONObject: root.compactMapValues { $0 }),
              let s = try? JSONDecoder().decode(AnimScene.self, from: out) else { return nil }
        memo[key] = s
        try? out.write(to: file, options: .atomic)
        return s
    }

    private func stableName(_ lang: AnimLang, _ s: AnimScene) -> String {
        // 文件名要跨启动稳定：用 FNV-1a 散列，而不是 hashValue
        var h: UInt64 = 0xcbf29ce484222325
        for b in (s.anchor + "|" + s.title + "|" + (s.beats.first?.headline ?? "")).utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return "\(lang.rawValue)-\(String(h, radix: 36))"
    }
}

/// 动画语言菜单（玻璃圆钮）
struct AnimLangMenu: View {
    @AppStorage("animLang") private var lang = "zh"
    var busy = false
    var body: some View {
        Menu {
            Picker("动画语言", selection: $lang) {
                ForEach(AnimLang.allCases) { l in Text(l.label).tag(l.rawValue) }
            }
        } label: {
            ZStack {
                if busy { ProgressView().controlSize(.small) }
                else {
                    Text(lang == "zh" ? "中" : lang.uppercased())
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                }
            }
            .frame(width: 36, height: 36)
        }
        .buttonStyle(.glass)
        .accessibilityLabel("动画语言")
        .accessibilityIdentifier("anim.lang")
    }
}
