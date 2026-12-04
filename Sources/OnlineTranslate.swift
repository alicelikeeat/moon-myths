import SwiftUI

// MARK: - 免费在线翻译（不需要 API Key）
// 不用下载离线语言包。按顺序尝试几家免费的网页翻译接口，哪家通就用哪家：
//   1. 微软 Edge 浏览器内置翻译的接口（中国大陆也能用；中、德、英、法）
//   2. Google 翻译网页接口（支持拉丁文）
//   3. MyMemory（无需注册，每天有字数上限；支持拉丁文）
// 都不通时退回 Apple 离线翻译 / 拉丁文词典。这些都是非官方免费接口，可能随时调整或限速。

enum TranslateMode: String, CaseIterable, Identifiable {
    case online, offline
    var id: String { rawValue }
    var title: String { self == .online ? "在线优先（免费，无需下载）" : "仅 Apple 离线翻译" }
    static var current: TranslateMode { TranslateMode(rawValue: UserDefaults.standard.string(forKey: "translateMode") ?? "online") ?? .online }
}

actor OnlineTranslator {
    static let shared = OnlineTranslator()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 10
        c.timeoutIntervalForResource = 30
        return URLSession(configuration: c)
    }()
    private var msToken: (String, Date)?
    /// 最近一次成功的服务，下次先试它
    private(set) var lastProvider = ""

    private func code(_ l: String, for p: String) -> String {
        switch (l, p) {
        case ("zh", "ms"): "zh-Hans"
        case ("zh", _): "zh-CN"
        default: l
        }
    }

    /// 批量翻译；返回与输入等长的数组，失败返回 nil
    func translate(_ texts: [String], from: String, to: String) async -> [String]? {
        guard !texts.isEmpty else { return [] }
        var order = from == "la" ? ["google", "mymemory"] : ["ms", "google", "mymemory"]
        if let i = order.firstIndex(of: lastProvider), i > 0 { order.remove(at: i); order.insert(lastProvider, at: 0) }
        for p in order {
            let r: [String]?
            switch p {
            case "ms": r = await microsoft(texts, from, to)
            case "google": r = await google(texts, from, to)
            default: r = await myMemory(texts, from, to)
            }
            if let r, r.count == texts.count, r.contains(where: { !$0.isEmpty }) {
                lastProvider = p
                return r
            }
        }
        return nil
    }

    /// 单词的词典释义（Google 网页接口的词典部分）：[(词性, [译词])]
    func dictionary(_ word: String, from: String, to: String) async -> [(String, [String])] {
        var c = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        c.queryItems = [.init(name: "client", value: "gtx"), .init(name: "sl", value: code(from, for: "g")),
                        .init(name: "tl", value: code(to, for: "g")), .init(name: "dt", value: "t"),
                        .init(name: "dt", value: "bd"), .init(name: "q", value: word)]
        guard let u = c.url, let res = try? await session.data(from: u),
              let top = try? JSONSerialization.jsonObject(with: res.0) as? [Any], top.count > 1,
              let entries = top[1] as? [Any] else { return [] }
        return entries.compactMap { e in
            guard let a = e as? [Any], let pos = a.first as? String, a.count > 1, let terms = a[1] as? [String] else { return nil }
            return (pos, terms)
        }
    }

    // 微软：先取一个免费的临时令牌（约 10 分钟有效），再一次翻译一批
    private func microsoft(_ texts: [String], _ from: String, _ to: String) async -> [String]? {
        if msToken == nil || msToken!.1 < Date() {
            guard let u = URL(string: "https://edge.microsoft.com/translate/auth"),
                  let res = try? await session.data(from: u), (res.1 as? HTTPURLResponse)?.statusCode == 200,
                  let tok = String(data: res.0, encoding: .utf8), tok.count > 20 else { return nil }
            msToken = (tok, Date().addingTimeInterval(8 * 60))
        }
        var comps = URLComponents(string: "https://api-edge.cognitive.microsofttranslator.com/translate")!
        comps.queryItems = [.init(name: "api-version", value: "3.0"), .init(name: "from", value: code(from, for: "ms")),
                            .init(name: "to", value: code(to, for: "ms"))]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(msToken!.0)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: texts.map { ["Text": $0] })
        guard let res = try? await session.data(for: req), (res.1 as? HTTPURLResponse)?.statusCode == 200,
              let arr = try? JSONSerialization.jsonObject(with: res.0) as? [[String: Any]] else {
            msToken = nil
            return nil
        }
        return arr.map { (($0["translations"] as? [[String: Any]])?.first?["text"] as? String) ?? "" }
    }

    // Google 网页接口：一次一条（并发）
    private func google(_ texts: [String], _ from: String, _ to: String) async -> [String]? {
        let s = session, sl = code(from, for: "g"), tl = code(to, for: "g")
        return await withTaskGroup(of: (Int, String?).self) { g in
            for (i, t) in texts.enumerated() {
                g.addTask {
                    var c = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
                    c.queryItems = [.init(name: "client", value: "gtx"), .init(name: "sl", value: sl), .init(name: "tl", value: tl),
                                    .init(name: "dt", value: "t"), .init(name: "q", value: t)]
                    guard let u = c.url, let res = try? await s.data(from: u), (res.1 as? HTTPURLResponse)?.statusCode == 200,
                          let top = try? JSONSerialization.jsonObject(with: res.0) as? [Any],
                          let segs = top.first as? [Any] else { return (i, nil) }
                    return (i, segs.compactMap { ($0 as? [Any])?.first as? String }.joined())
                }
            }
            var out = Array<String?>(repeating: nil, count: texts.count)
            for await (i, r) in g { out[i] = r }
            return out.contains { $0 == nil } ? nil : out.map { $0 ?? "" }
        }
    }

    // MyMemory：一次一条（并发），单条不超过 500 字
    private func myMemory(_ texts: [String], _ from: String, _ to: String) async -> [String]? {
        let s = session, pair = "\(code(from, for: "m"))|\(code(to, for: "m"))"
        return await withTaskGroup(of: (Int, String?).self) { g in
            for (i, t) in texts.enumerated() {
                g.addTask {
                    var c = URLComponents(string: "https://api.mymemory.translated.net/get")!
                    c.queryItems = [.init(name: "q", value: String(t.prefix(500))), .init(name: "langpair", value: pair)]
                    guard let u = c.url, let res = try? await s.data(from: u),
                          let obj = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any],
                          let d = obj["responseData"] as? [String: Any], let tx = d["translatedText"] as? String,
                          !tx.uppercased().contains("MYMEMORY WARNING") else { return (i, nil) }
                    return (i, tx)
                }
            }
            var out = Array<String?>(repeating: nil, count: texts.count)
            for await (i, r) in g { out[i] = r }
            return out.contains { $0 == nil } ? nil : out.map { $0 ?? "" }
        }
    }
}

/// 设置页：翻译方式
struct TranslateSettingsSection: View {
    @AppStorage("translateMode") private var mode = "online"
    @AppStorage("eudicSystem") private var eudicSystem = true
    var body: some View {
        Section {
            Toggle("欧路词典走系统翻译（不跳转）", isOn: $eudicSystem)
            if let u = URL(string: UIApplication.openDefaultApplicationsSettingsURLString) {
                Link("把欧路词典设为默认翻译 App", destination: u)
            }
        } header: { Text("欧路词典") } footer: {
            Text("在 iPhone 设置 › App › 默认 App › 翻译 里选“欧路词典”后，选中文字点“欧路词典”，欧路自己的翻译界面会直接浮在 Pure 里，用的是你手机上的欧路 App，不会跳走。关掉此开关则改用 App 内的网页词典小窗。")
        }
        Section {
            Picker("翻译方式", selection: $mode) {
                ForEach(TranslateMode.allCases) { m in Text(m.title).tag(m.rawValue) }
            }
            .accessibilityIdentifier("settings.translate")
        } header: { Text("翻译") } footer: {
            Text("在线优先：不用下载语言包，依次使用微软 Edge 翻译、Google 翻译、MyMemory 的免费接口，拉丁文也能整句翻译；没网或接口不通时自动改用 Apple 离线翻译。这些免费接口不是官方服务，可能偶尔限速。")
        }
    }
}
