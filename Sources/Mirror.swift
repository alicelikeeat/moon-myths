import SwiftUI

// MARK: - 下载线路
// 全文、动画、注疏、词典原来只从 raw.githubusercontent.com 下载，在一些地区很慢。
// 现在同一个文件有多条线路（jsDelivr 的三个 CDN 节点 + GitHub 原站）：
// 每天第一次联网时，用一个很小的文件同时测一遍各线路，记下最快的；之后都先走最快的，失败再依次换下一条。

enum MirrorRoute: String, CaseIterable, Identifiable {
    case auto, fastly, gcore, jsdelivr, github
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "自动（测速选最快）"
        case .fastly: "jsDelivr · Fastly"
        case .gcore: "jsDelivr · Gcore（亚洲节点多）"
        case .jsdelivr: "jsDelivr · 默认"
        case .github: "GitHub 原站"
        }
    }
    func url(_ path: String) -> URL? {
        let repo = "alicelikeeat/moon-myths"
        switch self {
        case .auto: return nil
        case .fastly: return URL(string: "https://fastly.jsdelivr.net/gh/\(repo)@main/\(path)")
        case .gcore: return URL(string: "https://gcore.jsdelivr.net/gh/\(repo)@main/\(path)")
        case .jsdelivr: return URL(string: "https://cdn.jsdelivr.net/gh/\(repo)@main/\(path)")
        case .github: return URL(string: "https://raw.githubusercontent.com/\(repo)/main/\(path)")
        }
    }
    static let concrete: [MirrorRoute] = [.gcore, .fastly, .jsdelivr, .github]
}

actor Mirror {
    static let shared = Mirror()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 12          // 12 秒没有数据就换线路
        c.timeoutIntervalForResource = 300
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()
    private var probing: Task<MirrorRoute, Never>?

    /// 测速结果（毫秒），给设置页显示
    private(set) var lastProbe: [String: Int] = [:]

    private var chosen: MirrorRoute? {
        get { MirrorRoute(rawValue: UserDefaults.standard.string(forKey: "mirrorFastest") ?? "") }
    }

    /// 每天测一次：同时下载一个很小的文件，最快返回的线路胜出
    func fastest(force: Bool = false) async -> MirrorRoute {
        let day = Int(Date().timeIntervalSince1970 / 86400)
        if !force, let c = chosen, UserDefaults.standard.integer(forKey: "mirrorProbeDay") == day { return c }
        if let probing { return await probing.value }
        let s = session
        let p = Task<MirrorRoute, Never> {
            let results: [(MirrorRoute, Int)] = await withTaskGroup(of: (MirrorRoute, Int)?.self) { g in
                for r in MirrorRoute.concrete {
                    g.addTask {
                        guard let u = r.url("VERSION") else { return nil }
                        let t0 = Date()
                        guard let res = try? await s.data(from: u), (res.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                        return (r, Int(Date().timeIntervalSince(t0) * 1000))
                    }
                }
                var out: [(MirrorRoute, Int)] = []
                for await x in g { if let x { out.append(x) } }
                return out.sorted { $0.1 < $1.1 }
            }
            await self.record(results)
            return results.first?.0 ?? .gcore
        }
        probing = p
        let r = await p.value
        UserDefaults.standard.set(r.rawValue, forKey: "mirrorFastest")
        UserDefaults.standard.set(day, forKey: "mirrorProbeDay")
        probing = nil
        return r
    }

    private func record(_ r: [(MirrorRoute, Int)]) {
        lastProbe = Dictionary(r.map { ($0.0.rawValue, $0.1) }, uniquingKeysWith: { a, _ in a })
    }

    /// 按线路顺序下载，返回数据与 HTTP 状态码（404 时不再换线路）
    func fetch(_ path: String) async -> (Data, Int)? {
        let pref = MirrorRoute(rawValue: UserDefaults.standard.string(forKey: "mirrorRoute") ?? "auto") ?? .auto
        let first = pref == .auto ? await fastest() : pref
        let order = [first] + MirrorRoute.concrete.filter { $0 != first }
        var lastStatus = 0
        for r in order {
            guard let u = r.url(path) else { continue }
            if let res = try? await session.data(from: u), let h = res.1 as? HTTPURLResponse {
                if h.statusCode == 200 { return (res.0, 200) }
                lastStatus = h.statusCode
                if h.statusCode == 404 && r == .github { break }
            }
        }
        return lastStatus == 0 ? nil : (Data(), lastStatus)
    }
}

/// 设置页里的“下载线路”
struct MirrorSettingsSection: View {
    @AppStorage("mirrorRoute") private var route = "auto"
    @AppStorage("mirrorFastest") private var fastest = ""
    @State private var probe: [String: Int] = [:]
    @State private var testing = false

    var body: some View {
        Section {
            Picker("下载线路", selection: $route) {
                ForEach(MirrorRoute.allCases) { r in Text(r.title).tag(r.rawValue) }
            }
            .accessibilityIdentifier("settings.mirror")
            Button {
                testing = true
                Task {
                    _ = await Mirror.shared.fastest(force: true)
                    probe = await Mirror.shared.lastProbe
                    testing = false
                }
            } label: {
                HStack {
                    Label(testing ? "测速中…" : "重新测速", systemImage: "speedometer")
                    Spacer()
                    if let f = MirrorRoute(rawValue: fastest) { Text("最快：\(f.title)").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .disabled(testing)
            ForEach(MirrorRoute.concrete) { r in
                if let ms = probe[r.rawValue] {
                    HStack { Text(r.title).font(.caption); Spacer(); Text("\(ms) ms").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                }
            }
        } header: { Text("下载") } footer: {
            Text("全文、动画、注疏和拉丁词典都可以从 jsDelivr 的 CDN 节点下载，通常比 GitHub 原站快得多。“自动”每天测一次速，选最快的线路；某条线路失败时会自动换下一条。")
        }
    }
}
