import Foundation
import CryptoKit
import Security
import P256K

// MARK: - 全球讨论：基于 Nostr 公开网络
//
// 不需要服务器、不需要注册、不需要密钥：App 在本机生成一个身份，评论签名后发到几个公共中继。
// 每条评论是 NIP-22 的 kind 1111，挂在一个“外部内容”标识上（NIP-73 的网址）：
//   https://alicelikeeat.github.io/moon-myths/r/<文本id>/<段落指纹>
// 段落指纹取原文（去掉空白）的 SHA-256 前 16 位，所以以后重新分章也不会错位；网页版用同一算法。

enum Nostr {
    static let relays = ["wss://relay.damus.io", "wss://nos.lol", "wss://relay.primal.net", "wss://nostr.mom"]
    static let site = "https://alicelikeeat.github.io/moon-myths"

    /// 段落（或句子、篇）的指纹
    static func fingerprint(_ text: String) -> String {
        let s = text.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
        let d = SHA256.hash(data: Data(String(String.UnicodeScalarView(s)).utf8))
        return d.map { String(format: "%02x", $0) }.joined().prefix(16).description
    }

    static func anchor(textId: String, text: String) -> String { "\(site)/r/\(textId)/\(fingerprint(text))" }
}

// MARK: 事件

struct NostrEvent: Codable, Identifiable, Hashable {
    let id: String
    let pubkey: String
    let created_at: Int
    let kind: Int
    let tags: [[String]]
    let content: String
    let sig: String

    func tag(_ name: String) -> String? { tags.first { $0.first == name && $0.count > 1 }?[1] }
    func tags(_ name: String) -> [String] { tags.filter { $0.first == name && $0.count > 1 }.map { $0[1] } }
    var date: Date { Date(timeIntervalSince1970: TimeInterval(created_at)) }

    /// NIP-01 规定的序列化：紧凑 JSON，只转义规定的字符
    static func serialize(pubkey: String, createdAt: Int, kind: Int, tags: [[String]], content: String) -> String {
        let t = "[" + tags.map { "[" + $0.map(quote).joined(separator: ",") + "]" }.joined(separator: ",") + "]"
        return "[0,\(quote(pubkey)),\(createdAt),\(kind),\(t),\(quote(content))]"
    }

    static func quote(_ s: String) -> String {
        var o = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\n": o += "\\n"
            case "\"": o += "\\\""
            case "\\": o += "\\\\"
            case "\r": o += "\\r"
            case "\t": o += "\\t"
            case "\u{08}": o += "\\b"
            case "\u{0C}": o += "\\f"
            default:
                if u.value < 0x20 { o += String(format: "\\u%04x", u.value) } else { o.unicodeScalars.append(u) }
            }
        }
        return o + "\""
    }

    /// 收到的事件核对 id（防止中继篡改内容）
    var idIsValid: Bool {
        let s = Self.serialize(pubkey: pubkey, createdAt: created_at, kind: kind, tags: tags, content: content)
        return SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() == id
    }
}

// MARK: 身份（私钥存在钥匙串）

final class NostrIdentity {
    static let shared = NostrIdentity()
    private let service = "com.alicelikeeat.purephilosophy.nostr"

    private(set) lazy var secret: Data = load() ?? create()

    var pubkey: String {
        (try? P256K.Schnorr.PrivateKey(dataRepresentation: secret))?.xonly.dataRepresentation.hex ?? ""
    }
    var npub: String { Bech32.encode("npub", Data(hex: pubkey) ?? Data()) }
    var nsec: String { Bech32.encode("nsec", secret) }

    func sign(kind: Int, tags: [[String]], content: String) throws -> NostrEvent {
        let key = try P256K.Schnorr.PrivateKey(dataRepresentation: secret)
        let pk = key.xonly.dataRepresentation.hex
        let now = Int(Date().timeIntervalSince1970)
        let ser = NostrEvent.serialize(pubkey: pk, createdAt: now, kind: kind, tags: tags, content: content)
        let digest = Data(SHA256.hash(data: Data(ser.utf8)))
        let sig = try key.signature(message: digest)
        return NostrEvent(id: digest.hex, pubkey: pk, created_at: now, kind: kind, tags: tags, content: content,
                          sig: sig.dataRepresentation.hex)
    }

    /// 导入已有的 Nostr 身份（nsec… 或 64 位十六进制）
    func importKey(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw: Data? = t.hasPrefix("nsec") ? Bech32.decode(t)?.1 : Data(hex: t)
        guard let raw, raw.count == 32, (try? P256K.Schnorr.PrivateKey(dataRepresentation: raw)) != nil else { return false }
        save(raw); secret = raw
        return true
    }

    private func create() -> Data {
        let key = (try? P256K.Schnorr.PrivateKey())!
        let d = key.dataRepresentation
        save(d)
        return d
    }

    private func load() -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: "secret", kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data, d.count == 32 else { return nil }
        return d
    }

    private func save(_ d: Data) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: "secret"]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = d
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: 中继：每次查询 / 发布都新开连接，用完即关

enum RelayPool {
    /// 向所有中继发同一个查询，收齐（或超时）后去重返回
    static func query(_ filter: [String: Any], timeout: Double = 5) async -> [NostrEvent] {
        await queryReport(filter, timeout: timeout).events
    }

    /// 同上，另外报告有几个中继完整答复了（收到 EOSE）；一个都没有时调用方不要当作“已经取过”
    static func queryReport(_ filter: [String: Any], timeout: Double = 5) async -> (events: [NostrEvent], answered: Int) {
        await withTaskGroup(of: ([NostrEvent], Bool).self) { g in
            for r in Nostr.relays { g.addTask { await queryOne(r, filter, timeout) } }
            var seen = Set<String>(), out: [NostrEvent] = [], answered = 0
            for await (batch, done) in g {
                if done { answered += 1 }
                for e in batch where !seen.contains(e.id) && e.idIsValid { seen.insert(e.id); out.append(e) }
            }
            return (out, answered)
        }
    }

    private static func queryOne(_ url: String, _ filter: [String: Any], _ timeout: Double) async -> ([NostrEvent], Bool) {
        guard let u = URL(string: url) else { return ([], false) }
        let ws = URLSession.shared.webSocketTask(with: u)
        ws.resume()
        // 中继连不上时 send 会一直等连接，不受下面的 deadline 约束：到点直接关掉，send / receive 立刻出错返回
        let watchdog = Task { try? await Task.sleep(for: .seconds(timeout + 1)); ws.cancel(with: .goingAway, reason: nil) }
        defer { watchdog.cancel(); ws.cancel(with: .goingAway, reason: nil) }
        let sub = String(UUID().uuidString.prefix(8))
        guard let req = try? JSONSerialization.data(withJSONObject: ["REQ", sub, filter]),
              let s = String(data: req, encoding: .utf8) else { return ([], false) }
        do { try await ws.send(.string(s)) } catch { return ([], false) }
        var out: [NostrEvent] = []
        var done = false
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard let msg = await receive(ws, until: deadline) else { break }
            guard case .string(let text) = msg, let data = text.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [Any], let type = arr.first as? String else { continue }
            if type == "EOSE" { done = true; break }
            if type == "EVENT", arr.count >= 3, let obj = arr[2] as? [String: Any],
               let ed = try? JSONSerialization.data(withJSONObject: obj),
               let ev = try? JSONDecoder().decode(NostrEvent.self, from: ed) {
                out.append(ev)
            }
        }
        if let close = try? JSONSerialization.data(withJSONObject: ["CLOSE", sub]), let c = String(data: close, encoding: .utf8) {
            try? await ws.send(.string(c))
        }
        return (out, done)
    }

    /// 长连接订阅：在调用方的 Task 被取消之前一直连着所有中继，新事件一到就交给 onEvent。
    /// 某个中继断开（网络切换、App 进后台）会隔几秒自动重连；重连时只要 since 之后的事件。
    static func subscribe(_ filter: [String: Any], onEvent: @escaping @MainActor (NostrEvent) -> Void) async {
        await withTaskGroup(of: Void.self) { g in
            for r in Nostr.relays {
                g.addTask {
                    var f = filter
                    while !Task.isCancelled {
                        let started = Int(Date().timeIntervalSince1970)
                        await streamOne(r, f, onEvent: onEvent)
                        if Task.isCancelled { break }
                        f["since"] = started - 60            // 断线期间的新评论也补回来
                        f.removeValue(forKey: "limit")
                        try? await Task.sleep(for: .seconds(5))
                    }
                }
            }
        }
    }

    private static func streamOne(_ url: String, _ filter: [String: Any], onEvent: @escaping @MainActor (NostrEvent) -> Void) async {
        guard let u = URL(string: url) else { return }
        let ws = URLSession.shared.webSocketTask(with: u)
        ws.resume()
        let sub = String(UUID().uuidString.prefix(8))
        guard let req = try? JSONSerialization.data(withJSONObject: ["REQ", sub, filter]),
              let s = String(data: req, encoding: .utf8) else { ws.cancel(); return }
        await withTaskCancellationHandler {
            defer { ws.cancel(with: .goingAway, reason: nil) }
            let watchdog = Task { try? await Task.sleep(for: .seconds(10)); ws.cancel(with: .goingAway, reason: nil) }
            do { try await ws.send(.string(s)) } catch { watchdog.cancel(); return }
            watchdog.cancel()
            while !Task.isCancelled {
                guard let msg = try? await ws.receive() else { return }      // 断开或被取消
                guard case .string(let text) = msg, let data = text.data(using: .utf8),
                      let arr = try? JSONSerialization.jsonObject(with: data) as? [Any], let type = arr.first as? String else { continue }
                if type == "CLOSED" { return }
                if type == "EVENT", arr.count >= 3, let obj = arr[2] as? [String: Any],
                   let ed = try? JSONSerialization.data(withJSONObject: obj),
                   let ev = try? JSONDecoder().decode(NostrEvent.self, from: ed), ev.idIsValid {
                    await onEvent(ev)
                }
            }
        } onCancel: {
            ws.cancel(with: .goingAway, reason: nil)
        }
    }

    /// 发布：返回接受这条事件的中继数
    static func publish(_ ev: NostrEvent) async -> Int {
        guard let body = try? JSONEncoder().encode(ev), let obj = try? JSONSerialization.jsonObject(with: body),
              let msg = try? JSONSerialization.data(withJSONObject: ["EVENT", obj]),
              let s = String(data: msg, encoding: .utf8) else { return 0 }
        return await withTaskGroup(of: Bool.self) { g in
            for r in Nostr.relays {
                g.addTask {
                    guard let u = URL(string: r) else { return false }
                    let ws = URLSession.shared.webSocketTask(with: u)
                    ws.resume()
                    let watchdog = Task { try? await Task.sleep(for: .seconds(8)); ws.cancel(with: .goingAway, reason: nil) }
                    defer { watchdog.cancel(); ws.cancel(with: .goingAway, reason: nil) }
                    do { try await ws.send(.string(s)) } catch { return false }
                    let deadline = Date().addingTimeInterval(6)
                    while Date() < deadline {
                        guard let m = await receive(ws, until: deadline) else { return false }
                        if case .string(let t) = m, let d = t.data(using: .utf8),
                           let a = try? JSONSerialization.jsonObject(with: d) as? [Any], a.first as? String == "OK" {
                            return (a.count > 2 ? a[2] as? Bool : false) ?? false
                        }
                    }
                    return false
                }
            }
            var n = 0
            for await ok in g where ok { n += 1 }
            return n
        }
    }

    /// 带超时的接收
    private static func receive(_ ws: URLSessionWebSocketTask, until deadline: Date) async -> URLSessionWebSocketTask.Message? {
        let wait = max(0.1, deadline.timeIntervalSinceNow)
        return await withTaskGroup(of: URLSessionWebSocketTask.Message?.self) { g in
            g.addTask { try? await ws.receive() }
            g.addTask { try? await Task.sleep(for: .seconds(wait)); return nil }
            let first = await g.next() ?? nil
            g.cancelAll()
            if first == nil { ws.cancel(with: .goingAway, reason: nil) }
            return first
        }
    }
}

// MARK: 小工具

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
    init?(hex: String) {
        guard hex.count % 2 == 0 else { return nil }
        var d = Data(capacity: hex.count / 2)
        var i = hex.startIndex
        while i < hex.endIndex {
            let j = hex.index(i, offsetBy: 2)
            guard let b = UInt8(hex[i..<j], radix: 16) else { return nil }
            d.append(b); i = j
        }
        self = d
    }
}

/// npub / nsec 的 bech32 编码（NIP-19）
enum Bech32 {
    private static let charset = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")

    private static func polymod(_ v: [UInt8]) -> UInt32 {
        let g: [UInt32] = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3]
        var chk: UInt32 = 1
        for x in v {
            let b = chk >> 25
            chk = (chk & 0x1ffffff) << 5 ^ UInt32(x)
            for i in 0..<5 where (b >> i) & 1 == 1 { chk ^= g[i] }
        }
        return chk
    }

    private static func expand(_ hrp: String) -> [UInt8] {
        let u = Array(hrp.utf8)
        return u.map { $0 >> 5 } + [0] + u.map { $0 & 31 }
    }

    private static func convert(_ data: [UInt8], from: Int, to: Int, pad: Bool) -> [UInt8]? {
        var acc = 0, bits = 0, out: [UInt8] = []
        let maxv = (1 << to) - 1
        for v in data {
            acc = (acc << from) | Int(v); bits += from
            while bits >= to { bits -= to; out.append(UInt8((acc >> bits) & maxv)) }
        }
        if pad { if bits > 0 { out.append(UInt8((acc << (to - bits)) & maxv)) } }
        else if bits >= from || ((acc << (to - bits)) & maxv) != 0 { return nil }
        return out
    }

    static func encode(_ hrp: String, _ data: Data) -> String {
        let d = convert(Array(data), from: 8, to: 5, pad: true) ?? []
        let pm = polymod(expand(hrp) + d + [0, 0, 0, 0, 0, 0]) ^ 1
        let chk = (0..<6).map { UInt8((pm >> (5 * (5 - $0))) & 31) }
        return hrp + "1" + String((d + chk).map { charset[Int($0)] })
    }

    static func decode(_ s: String) -> (String, Data)? {
        let s = s.lowercased()
        guard let p = s.lastIndex(of: "1") else { return nil }
        let hrp = String(s[..<p])
        let vals = s[s.index(after: p)...].compactMap { c in charset.firstIndex(of: c).map(UInt8.init) }
        guard vals.count >= 6, polymod(expand(hrp) + vals) == 1,
              let d = convert(Array(vals.dropLast(6)), from: 5, to: 8, pad: false) else { return nil }
        return (hrp, Data(d))
    }
}
