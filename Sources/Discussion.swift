import SwiftUI

// MARK: - 讨论的对象：某本书里的某一段（以后扩展到句、篇）

struct DiscussionTarget: Identifiable, Hashable {
    let textId: String
    let text: String          // 被讨论的原文
    let title: String         // 书名或章节名，显示用
    var anchor: String { Nostr.anchor(textId: textId, text: text) }
    var id: String { anchor }
}

// MARK: - 数据：按书一次取回全部评论，本地按段分组

@Observable
@MainActor
final class DiscussionStore {
    static let shared = DiscussionStore()

    private(set) var byAnchor: [String: [NostrEvent]] = [:]
    private(set) var likes: [String: Set<String>] = [:]          // 评论 id → 点赞者
    private(set) var names: [String: String] = [:]               // 公钥 → 昵称
    private(set) var loading: Set<String> = []
    /// 每本书上一次成功从中继取回的时间（秒）。以前每本书每次启动只取一次，
    /// App 一直开着时，别处（网页、别的手机）后来发的评论和回复就永远看不到。
    private var fetchedAt: [String: Int] = [:]
    private var inflight: [String: Task<Void, Never>] = [:]
    private var deleted: Set<String> = []
#if DEBUG
    /// 截图用：`-discussStale <时间戳>` 假装这本书的缓存停在那一刻（第一次只取那之前的评论），用来验证之后能补回新回复
    private var staleAt: Int? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-discussStale"), i + 1 < a.count else { return nil }
        return Int(a[i + 1])
    }()
#endif

    var blocked: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "nostrBlocked") ?? []) {
        didSet { UserDefaults.standard.set(Array(blocked), forKey: "nostrBlocked") }
    }
    var hidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "nostrHidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(hidden), forKey: "nostrHidden") }
    }
    var myName: String = UserDefaults.standard.string(forKey: "nostrName") ?? "" {
        didSet { UserDefaults.standard.set(myName, forKey: "nostrName") }
    }

    var me: String { NostrIdentity.shared.pubkey }

    /// 显示规则：未删除、未屏蔽、未隐藏
    func visible(_ e: NostrEvent) -> Bool {
        !deleted.contains(e.id) && !blocked.contains(e.pubkey) && !hidden.contains(e.id)
    }

    func comments(_ anchor: String) -> [NostrEvent] { (byAnchor[anchor] ?? []).filter(visible) }
    func count(_ anchor: String) -> Int { comments(anchor).count }

    func name(_ pk: String) -> String {
        if pk == me, !myName.isEmpty { return myName }
        return names[pk].flatMap { $0.isEmpty ? nil : $0 } ?? "读者 \(pk.prefix(4))"
    }

    private static let anchorPrefix = "\(Nostr.site)/r/"

    /// 收进一条评论；只收 Pure 自己的讨论（标签 #pure 是常见词，别的应用的帖子也会带上）。返回是否是新的
    @discardableResult
    func add(_ e: NostrEvent) -> Bool {
        guard e.kind == 1111, let a = e.tag("I"), a.hasPrefix(Self.anchorPrefix) else { return false }
        if byAnchor[a]?.contains(where: { $0.id == e.id }) ?? false { return false }
        byAnchor[a, default: []].append(e)
        return true
    }

    /// 这本书已知的全部评论 id
    private func ids(of textId: String) -> [String] {
        let p = "\(Self.anchorPrefix)\(textId)/"
        return byAnchor.filter { $0.key.hasPrefix(p) }.flatMap { $0.value.map(\.id) }
    }

    /// 取回一本书的讨论。第一次取全部；之后只取上次之后的新评论，再刷新整本书的点赞与撤回。
    /// 30 秒内重复调用直接跳过；force（打开讨论页、下拉刷新）总是去取。
    func loadBook(_ textId: String, force: Bool = false) async {
        if let t = inflight[textId] {
            await t.value
            if !force { return }
        }
        let now = Int(Date().timeIntervalSince1970)
        if !force, let t = fetchedAt[textId], now - t < 30 { return }
        let task = Task { await fetch(textId, now: now) }
        inflight[textId] = task
        loading.insert(textId)
        await task.value
        if inflight[textId] == task { inflight[textId] = nil; loading.remove(textId) }
    }

    private func fetch(_ textId: String, now: Int) async {
        var filter: [String: Any] = ["kinds": [1111], "#t": ["pure-\(textId)"], "limit": 2000]
        var stamp = now
        if let t = fetchedAt[textId] {
            filter["since"] = t - 600                     // 留出手机与中继之间的时钟误差
            filter["limit"] = 500
        } else {
#if DEBUG
            if let s = staleAt { filter["until"] = s; stamp = s }
#endif
        }
        let (evs, answered) = await RelayPool.queryReport(filter)
        for e in evs { add(e) }
        if answered > 0 { fetchedAt[textId] = max(fetchedAt[textId] ?? 0, stamp) }
        await loadExtras(ids(of: textId), authors: Array(Set(evs.map(\.pubkey))))
    }

    /// 讨论页打开期间保持连接：别处新发的评论和回复马上出现（直到调用方的 Task 取消）
    func watch(_ textId: String) async {
        let since = Int(Date().timeIntervalSince1970) - 60
        await RelayPool.subscribe(["kinds": [1111], "#t": ["pure-\(textId)"], "since": since]) { [weak self] e in
            guard let self, self.add(e) else { return }
            if self.names[e.pubkey] == nil {
                Task { await self.loadExtras([e.id], authors: [e.pubkey]) }
            }
        }
    }

    /// 点赞、撤回、昵称
    func loadExtras(_ ids: [String], authors: [String]) async {
        guard !ids.isEmpty else { return }
        for chunk in stride(from: 0, to: ids.count, by: 200).map({ Array(ids[$0..<min($0 + 200, ids.count)]) }) {
            let evs = await RelayPool.query(["kinds": [5, 7], "#e": chunk, "limit": 5000], timeout: 4)
            var authorOf: [String: String] = [:]
            for list in byAnchor.values { for e in list { authorOf[e.id] = e.pubkey } }
            for e in evs {
                for t in e.tags("e") {
                    if e.kind == 7, e.content != "-" { likes[t, default: []].insert(e.pubkey) }
                    if e.kind == 5, authorOf[t] == e.pubkey { deleted.insert(t) }   // 只有作者本人能撤回
                }
            }
        }
        let need = authors.filter { names[$0] == nil }
        guard !need.isEmpty else { return }
        let profiles = await RelayPool.query(["kinds": [0], "authors": Array(need.prefix(300))], timeout: 4)
        for p in profiles.sorted(by: { $0.created_at < $1.created_at }) {
            if let d = p.content.data(using: .utf8),
               let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                names[p.pubkey] = (o["display_name"] as? String) ?? (o["name"] as? String) ?? ""
            }
        }
    }

    // MARK: 写

    /// 发表评论；parent 为 nil 时是对段落的直接评论
    func post(_ target: DiscussionTarget, _ text: String, parent: NostrEvent?) async -> Bool {
        let a = target.anchor
        var tags: [[String]] = [["I", a], ["K", "web"]]
        if let p = parent {
            tags += [["e", p.id, Nostr.relays[0], p.pubkey], ["k", "1111"], ["p", p.pubkey]]
        } else {
            tags += [["i", a], ["k", "web"]]
        }
        tags += [["t", "pure"], ["t", "pure-\(target.textId)"], ["client", "Pure"]]
        guard let ev = try? NostrIdentity.shared.sign(kind: 1111, tags: tags, content: text) else { return false }
        let ok = await RelayPool.publish(ev)
        guard ok > 0 else { return false }
        add(ev)                                           // 订阅可能已经先收到了这条，add 会去重
        await publishProfileIfNeeded()
        return true
    }

    func toggleLike(_ e: NostrEvent) async {
        guard !(likes[e.id]?.contains(me) ?? false) else { return }
        likes[e.id, default: []].insert(me)
        if let ev = try? NostrIdentity.shared.sign(kind: 7, tags: [["e", e.id], ["p", e.pubkey], ["k", "1111"]], content: "+") {
            _ = await RelayPool.publish(ev)
        }
    }

    /// 撤回自己的评论（NIP-09）：各中继多半会删，但无法保证
    func delete(_ e: NostrEvent) async {
        guard e.pubkey == me else { return }
        deleted.insert(e.id)
        if let ev = try? NostrIdentity.shared.sign(kind: 5, tags: [["e", e.id], ["k", "1111"]], content: "撤回") {
            _ = await RelayPool.publish(ev)
        }
    }

    /// 举报（NIP-56），同时在本机隐藏
    func report(_ e: NostrEvent, reason: String) async {
        hidden.insert(e.id)
        if let ev = try? NostrIdentity.shared.sign(kind: 1984, tags: [["e", e.id, reason], ["p", e.pubkey]], content: "") {
            _ = await RelayPool.publish(ev)
        }
    }

    func setName(_ n: String) async {
        myName = n.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(false, forKey: "nostrProfileSent")
        await publishProfileIfNeeded()
    }

    private func publishProfileIfNeeded() async {
        guard !myName.isEmpty, !UserDefaults.standard.bool(forKey: "nostrProfileSent") else { return }
        let content = String(data: (try? JSONSerialization.data(withJSONObject: ["name": myName, "about": "在 Pure 里读哲学"])) ?? Data(), encoding: .utf8) ?? ""
        if let ev = try? NostrIdentity.shared.sign(kind: 0, tags: [], content: content), await RelayPool.publish(ev) > 0 {
            UserDefaults.standard.set(true, forKey: "nostrProfileSent")
            names[me] = myName
        }
    }
}

// MARK: - 段落旁的讨论按钮：有人讨论时是金色玻璃胶囊，没有时只是一枚淡淡的小图标

struct DiscussButton: View {
    let target: DiscussionTarget
    let open: (DiscussionTarget) -> Void
    @State private var store = DiscussionStore.shared
    var body: some View {
        let n = store.count(target.anchor)
        if n > 0 {
            Button { open(target) } label: {
                Label("\(n)", systemImage: "bubble.left.and.bubble.right.fill")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Moon.gold)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("discuss.open")
        } else {
            Button { open(target) } label: {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.caption2)
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .padding(.vertical, 4).padding(.trailing, 8)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("讨论这一段")
            .accessibilityIdentifier("discuss.open")
        }
    }
}

/// 播放页里的讨论预览：最热的三条 + 进入完整讨论
struct DiscussPreview: View {
    let target: DiscussionTarget
    let open: (DiscussionTarget) -> Void
    @State private var store = DiscussionStore.shared
    var body: some View {
        let all = store.comments(target.anchor)
        let top = all.filter { $0.tag("e") == nil }
            .sorted { (store.likes[$0.id]?.count ?? 0, $0.created_at) > (store.likes[$1.id]?.count ?? 0, $1.created_at) }
        VStack(alignment: .leading, spacing: 4) {
            if store.loading.contains(target.textId) && all.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
            } else if top.isEmpty {
                Text("还没有人讨论这一段。").font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
            }
            ForEach(top.prefix(3)) { e in
                CommentRow(event: e, store: store, onReply: { open(target) })
            }
            Button { open(target) } label: {
                Label(all.isEmpty ? "写下第一条想法" : "进入讨论（\(all.count)）", systemImage: "bubble.left.and.bubble.right")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.glass)
            .padding(.top, 6)
            .accessibilityIdentifier("player.discuss.open")
        }
        .task { await store.loadBook(target.textId) }
    }
}

// MARK: - 讨论页：类 X 的时间线

struct DiscussionView: View {
    let target: DiscussionTarget
    @State private var store = DiscussionStore.shared
    @State private var sort = 0                       // 0 热门 1 最新
    @State private var draft = ""
    @State private var replyTo: NostrEvent?
    @State private var sending = false
    @State private var confirm = false
    @State private var error: String?
    @State private var showIdentity = false
    @State private var expanded: Set<String> = []
    @AppStorage("nostrSkipWarning") private var skipWarning = false
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private let limit = 500

    private var all: [NostrEvent] { store.comments(target.anchor) }
    private var top: [NostrEvent] {
        let t = all.filter { $0.tag("e") == nil }
        return sort == 1 ? t.sorted { $0.created_at > $1.created_at }
            : t.sorted { score($0) == score($1) ? $0.created_at > $1.created_at : score($0) > score($1) }
    }
    private func replies(_ e: NostrEvent) -> [NostrEvent] {
        all.filter { $0.tags("e").contains(e.id) }.sorted { $0.created_at < $1.created_at }
    }
    private func score(_ e: NostrEvent) -> Int { (store.likes[e.id]?.count ?? 0) + replies(e).count * 2 }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    quote.padding(.bottom, 12)
                    Picker("排序", selection: $sort) { Text("热门").tag(0); Text("最新").tag(1) }
                        .pickerStyle(.segmented).padding(.bottom, 8)
                    if store.loading.contains(target.textId) && all.isEmpty {
                        ProgressView("正在从全球网络读取…").frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else if top.isEmpty {
                        ContentUnavailableView("还没有人讨论这一段", systemImage: "bubble.left.and.bubble.right",
                                               description: Text("写下第一条想法吧。"))
                            .padding(.vertical, 20)
                    }
                    ForEach(top) { e in
                        CommentRow(event: e, store: store, onReply: { replyTo = e; focused = true })
                        let rs = replies(e)
                        if !rs.isEmpty {
                            let shown = expanded.contains(e.id) ? rs : Array(rs.prefix(2))
                            ForEach(shown) { r in
                                CommentRow(event: r, store: store, isReply: true, onReply: { replyTo = e; focused = true })
                                    .padding(.leading, 44)
                            }
                            if rs.count > 2 && !expanded.contains(e.id) {
                                Button("展开其余 \(rs.count - 2) 条回复") { withAnimation(.smooth) { _ = expanded.insert(e.id) } }
                                    .font(.footnote).padding(.leading, 56).padding(.bottom, 8)
                            }
                        }
                        Divider().opacity(0.4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
            }
            .refreshable { await store.loadBook(target.textId, force: true) }
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle("讨论")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityIdentifier("discuss.close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showIdentity = true } label: { Image(systemName: "person.crop.circle") }
                        .accessibilityIdentifier("discuss.identity")
                }
            }
            .sheet(isPresented: $showIdentity) { IdentitySheet() }
            // 发布前的提示：公开、长期保存、无法保证彻底删除
            .alert("公开发布这条评论？", isPresented: $confirm) {
                Button("发布") { Task { await send() } }
                Button("发布，以后不再提示") { skipWarning = true; Task { await send() } }
                Button("取消", role: .cancel) {}
            } message: {
                Text("评论会以“\(store.name(store.me))”的名义发布到全球公开的 Nostr 网络，任何人都能看到和转载。\n发出后可以撤回，但无法保证所有服务器都删除。\n请勿写入手机号、住址等个人隐私。")
            }
            .alert("发布失败", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("好") {}
            } message: { Text(error ?? "") }
            // 打开时先补取上次之后的新评论，再一直连着中继：网页或别的手机发的回复会自己出现。
            // 回到前台时重新补取并重连（后台期间连接会被系统断开）。
            .task(id: scenePhase == .active) {
                guard scenePhase == .active else { return }
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-discussNoRefresh") { return }   // 截图对照：旧行为
#endif
                await store.loadBook(target.textId, force: true)
                await store.watch(target.textId)
            }
        }
    }

    private var quote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(target.title).font(.caption.weight(.semibold)).foregroundStyle(Moon.gold)
            Text(target.text).font(.system(size: 15, design: .serif)).foregroundStyle(Color.primary.opacity(0.8))
                .lineLimit(6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.12)), in: .rect(cornerRadius: 18))
        .padding(.top, 8)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let r = replyTo {
                HStack(spacing: 6) {
                    Text("回复 \(store.name(r.pubkey))").font(.caption).foregroundStyle(.secondary)
                    Button { replyTo = nil } label: { Image(systemName: "xmark.circle.fill") }.font(.caption)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(replyTo == nil ? "写下你对这一段的想法…" : "写下你的回复…", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($focused)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
                    .accessibilityIdentifier("discuss.field")
                Button {
                    if skipWarning { Task { await send() } } else { confirm = true }
                } label: {
                    if sending { ProgressView().frame(width: 22, height: 22) }
                    else { Image(systemName: "paperplane.fill").frame(width: 22, height: 22) }
                }
                .buttonStyle(.glassProminent)
                .tint(Moon.gold)
                .disabled(trimmed.isEmpty || trimmed.count > limit || sending)
                .accessibilityIdentifier("discuss.send")
            }
            if trimmed.count > limit - 60 {
                Text("\(trimmed.count) / \(limit)").font(.caption2.monospacedDigit())
                    .foregroundStyle(trimmed.count > limit ? .red : .secondary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func send() async {
        sending = true
        defer { sending = false }
        if await store.post(target, trimmed, parent: replyTo) {
            draft = ""; replyTo = nil; focused = false
        } else {
            error = "没有连上任何中继服务器。请检查网络后重试，内容已保留。"
        }
    }
}

// MARK: - 一条评论

struct CommentRow: View {
    let event: NostrEvent
    let store: DiscussionStore
    var isReply = false
    let onReply: () -> Void
    @State private var reporting = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Avatar(pubkey: event.pubkey, name: store.name(event.pubkey), size: isReply ? 28 : 34)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(store.name(event.pubkey)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if event.pubkey == store.me { Text("我").font(.caption2).foregroundStyle(Moon.gold) }
                    Text("· \(event.date, format: .relative(presentation: .named))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 0)
                    menu
                }
                Text(event.content).font(.system(size: 15)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 22) {
                    Button(action: onReply) {
                        Label("回复", systemImage: "bubble.left").labelStyle(.iconOnly)
                    }
                    let liked = store.likes[event.id]?.contains(store.me) ?? false
                    Button { Task { await store.toggleLike(event) } } label: {
                        HStack(spacing: 4) {
                            Image(systemName: liked ? "heart.fill" : "heart")
                            let n = store.likes[event.id]?.count ?? 0
                            if n > 0 { Text("\(n)").monospacedDigit() }
                        }
                        .foregroundStyle(liked ? .pink : .secondary)
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: liked)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 10)
        .confirmationDialog("举报这条评论", isPresented: $reporting) {
            Button("垃圾信息") { Task { await store.report(event, reason: "spam") } }
            Button("骚扰或仇恨言论") { Task { await store.report(event, reason: "other") } }
            Button("违法内容") { Task { await store.report(event, reason: "illegal") } }
            Button("取消", role: .cancel) {}
        } message: { Text("举报后这条评论会在你这里隐藏。") }
    }

    private var menu: some View {
        Menu {
            Button("复制", systemImage: "doc.on.doc") { UIPasteboard.general.string = event.content }
            if event.pubkey == store.me {
                Button("撤回", systemImage: "trash", role: .destructive) { Task { await store.delete(event) } }
            } else {
                Button("隐藏这条", systemImage: "eye.slash") { store.hidden.insert(event.id) }
                Button("屏蔽此人", systemImage: "hand.raised") { store.blocked.insert(event.pubkey) }
                Button("举报", systemImage: "exclamationmark.bubble", role: .destructive) { reporting = true }
            }
        } label: {
            Image(systemName: "ellipsis").font(.footnote).foregroundStyle(.secondary).frame(width: 28, height: 22)
        }
    }
}

struct Avatar: View {
    let pubkey: String
    let name: String
    var size: CGFloat = 34
    var body: some View {
        let h = Double(Int(pubkey.prefix(6), radix: 16) ?? 0) / Double(0xFFFFFF)
        Text(String(name.prefix(1)))
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hue: h, saturation: 0.45, brightness: 0.7)))
    }
}

// MARK: - 我的身份：昵称、公钥、导入导出、屏蔽名单

struct IdentitySheet: View {
    @State private var store = DiscussionStore.shared
    @State private var name = DiscussionStore.shared.myName
    @State private var showSecret = false
    @State private var importing = false
    @State private var importText = ""
    @State private var importFailed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("昵称", text: $name)
                        .accessibilityIdentifier("identity.name")
                    Button("保存昵称") { Task { await store.setName(name) } }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: { Text("昵称") } footer: { Text("昵称会公开显示在你的评论旁。不需要注册，身份保存在本机钥匙串里。") }

                Section("公开身份") {
                    Text(NostrIdentity.shared.npub).font(.footnote.monospaced()).textSelection(.enabled)
                    Button("复制") { UIPasteboard.general.string = NostrIdentity.shared.npub }
                }

                Section {
                    if showSecret {
                        Text(NostrIdentity.shared.nsec).font(.footnote.monospaced()).textSelection(.enabled)
                        Button("复制私钥") { UIPasteboard.general.string = NostrIdentity.shared.nsec }
                    } else {
                        Button("显示私钥（用于备份）") { showSecret = true }
                    }
                    Button("导入已有的 Nostr 身份") { importing = true }
                } header: { Text("备份与迁移") } footer: {
                    Text("私钥就是你的身份：谁拿到它就能以你的名义发言。换手机前请备份；不要发给任何人。")
                }

                if !store.blocked.isEmpty {
                    Section("已屏蔽") {
                        ForEach(Array(store.blocked), id: \.self) { pk in
                            HStack {
                                Text(store.name(pk))
                                Spacer()
                                Button("解除") { store.blocked.remove(pk) }.font(.caption)
                            }
                        }
                    }
                }
                if !store.hidden.isEmpty {
                    Section { Button("恢复 \(store.hidden.count) 条已隐藏的评论") { store.hidden = [] } }
                }
                Section {
                    Text("评论通过 Nostr 公开网络传播，存放在 \(Nostr.relays.count) 个公共中继上，不经过任何 Pure 自有的服务器。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的讨论身份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .alert("导入身份", isPresented: $importing) {
                TextField("nsec1… 或 64 位十六进制", text: $importText)
                Button("导入") { importFailed = !NostrIdentity.shared.importKey(importText); importText = "" }
                Button("取消", role: .cancel) { importText = "" }
            } message: { Text("导入后，本机原来的身份会被替换。") }
            .alert("无法识别这个私钥", isPresented: $importFailed) { Button("好") {} }
        }
    }
}

// MARK: - 截图用：直接打开某一段的讨论（`-openDiscussion <全文 id> <段号>`）

struct DiscussLaunchView: View {
    let textId: String
    let index: Int
    @State private var target: DiscussionTarget?

    var body: some View {
        Group {
            if let target { DiscussionView(target: target) } else { ProgressView() }
        }
        .task {
            var doc = TextStore.readDoc(textId)
            if doc == nil {
                await TextStore.shared.download(textId)
                doc = TextStore.readDoc(textId)
            }
            guard let doc else { return }
            let paras = doc.sections.flatMap(\.paragraphs)
            guard paras.indices.contains(index) else { return }
            await DiscussionStore.shared.loadBook(textId)          // 像阅读页那样先取一次（每段的评论数）
            target = DiscussionTarget(textId: textId, text: paras[index], title: doc.title)
        }
    }
}
