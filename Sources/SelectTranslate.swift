import SwiftUI
import UIKit
import Translation

// MARK: - 选中翻译
// 正文改用可选中的原生文本：长按选词、拖动选择长句或整段，菜单里有“翻译”“欧路词典”“书签”。
// “欧路词典”在 App 内以画中画小窗打开（DictPiP.swift）。翻译结果在一张 Liquid Glass 底部面板里显示，可切换目标语言；单词还会列出词典释义。

/// 可选中的正文段落（UITextView），选中后菜单带自定义操作
struct SelectableText: UIViewRepresentable {
    let text: String
    let size: CGFloat
    var serif = true
    var opacity: CGFloat = 0.9
    var lineSpacing: CGFloat
    var onTranslate: (String) -> Void
    var onEudic: (String) -> Void
    var bookmark: (String, () -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isScrollEnabled = false
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.delegate = context.coordinator
        v.tintColor = UIColor(Moon.gold)
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentHuggingPriority(.defaultHigh, for: .vertical)
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        context.coordinator.parent = self
        let key = "\(text.hashValue)|\(size)|\(serif)|\(opacity)"
        guard context.coordinator.key != key else { return }
        context.coordinator.key = key
        var desc = UIFont.systemFont(ofSize: size).fontDescriptor
        if serif, let d = desc.withDesign(.serif) { desc = d }
        let ps = NSMutableParagraphStyle()
        ps.lineSpacing = lineSpacing
        let a = opacity
        let color = UIColor { tc in UIColor.label.resolvedColor(with: tc).withAlphaComponent(a) }
        v.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont(descriptor: desc, size: size), .foregroundColor: color, .paragraphStyle: ps])
        v.invalidateIntrinsicContentSize()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let w = proposal.width ?? 320
        let s = uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude))
        return CGSize(width: w, height: ceil(s.height))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SelectableText
        var key = ""
        init(_ p: SelectableText) { parent = p }

        func textView(_ tv: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            let sel = (tv.text as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sel.isEmpty else { return UIMenu(children: suggestedActions) }
            let p = parent
            var mine: [UIMenuElement] = [
                UIAction(title: "翻译", image: UIImage(systemName: "character.bubble")) { _ in p.onTranslate(sel) },
                UIAction(title: "欧路词典", image: UIImage(systemName: "book")) { [weak tv] _ in
                    // 优先走系统“默认翻译 App”：把欧路设为默认翻译后，欧路的翻译界面直接浮在本 App 里，不跳转
                    let sys = NSSelectorFromString("_translate:")
                    if UserDefaults.standard.object(forKey: "eudicSystem") as? Bool ?? true,
                       let tv, tv.responds(to: sys) {
                        tv.perform(sys, with: nil)
                    } else {
                        p.onEudic(sel)
                    }
                },
                UIAction(title: "网页词典", image: UIImage(systemName: "pip")) { _ in p.onEudic(sel) },
            ]
            if let b = p.bookmark {
                mine.append(UIAction(title: b.0, image: UIImage(systemName: "bookmark")) { _ in b.1() })
            }
            return UIMenu(children: [UIMenu(options: .displayInline, children: mine)] + suggestedActions)
        }
    }
}

/// 打开欧路词典查词；没装时返回 false
@MainActor
func openEudic(_ s: String) async -> Bool {
    let q = s.trimmingCharacters(in: .whitespacesAndNewlines).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
    for u in ["eudic://dict/\(q)", "eudic://x-callback-url/searchword?word=\(q)"] {
        if let url = URL(string: u), await UIApplication.shared.open(url) { return true }
    }
    return false
}

struct TranslateRequest: Identifiable {
    let id = UUID()
    let text: String
    let docLang: String
    var context: String? = nil      // 单词所在的句子
}

/// 底部翻译面板（系统 Liquid Glass 底部面板）
struct TranslatePanel: View {
    let req: TranslateRequest
    let engine: GlossEngine
    @State private var target: GlossLang

    init(req: TranslateRequest, engine: GlossEngine) {
        self.req = req
        self.engine = engine
        _target = State(initialValue: engine.target)
    }
    @State private var result: String?
    @State private var dict: [(String, [String])] = []
    @State private var latin: [LatinSense] = []
    @State private var source: GlossLang = .en
    @State private var config: TranslationSession.Configuration?
    @State private var note: String?
    @State private var copied = false
    /// 译文出处：人工译本、白话或机器翻译
    @State private var credit: String?
    /// 实际送去机器翻译的文字（论语从英译或白话转译，不直接翻文言）
    @State private var input = ""
    /// 参考译文只查一次；放在独立任务里，切换语言时不会被取消（否则下载一半就退回机器翻译）
    @State private var refsTask: Task<[TranslationRef], Never>?

    private var isWord: Bool { !req.text.contains(" ") && req.text.count <= 24 || (source == .zh && req.text.count <= 4) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 原文
                    Text(req.text)
                        .font(.system(size: isWord ? 26 : 17, weight: isWord ? .semibold : .regular, design: .serif))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let c = req.context, c != req.text {
                        Text(c).font(.footnote).foregroundStyle(.secondary).lineLimit(4)
                    }
                    // 目标语言
                    HStack(spacing: 6) {
                        Text("\(source.name) →").font(.caption).foregroundStyle(.secondary)
                        ForEach(GlossLang.targets) { l in
                            let on = l == target
                            Button(l.label) { target = l }
                                .font(.footnote.weight(on ? .semibold : .regular))
                                .foregroundStyle(on ? Moon.gold : Color.primary)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .glassEffect(on ? Glass.regular.tint(Moon.gold.opacity(0.25)).interactive() : Glass.regular.interactive(), in: .capsule)
                                .buttonStyle(.plain)
                        }
                    }
                    // 译文
                    VStack(alignment: .leading, spacing: 8) {
                        Text(result ?? "翻译中…")
                            .font(.system(size: isWord ? 22 : 17, weight: isWord ? .semibold : .regular))
                            .foregroundStyle(result == nil ? Color.secondary : (isWord ? Moon.gold : Color.primary))
                            .textSelection(.enabled)
                            .contentTransition(.opacity)
                            .animation(.smooth, value: result)
                        if let credit, result != nil {
                            Label(credit, systemImage: credit.contains("机器") ? "translate" : "book.closed")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        if let note { Text(note).font(.caption).foregroundStyle(.orange) }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    // 词典释义
                    if !dict.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("词典", systemImage: "character.book.closed").font(.caption.weight(.semibold)).foregroundStyle(Moon.gold)
                            ForEach(dict.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(dict[i].0).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                                    Text(dict[i].1.prefix(8).joined(separator: "；")).font(.callout)
                                }
                            }
                        }
                    }
                    if !latin.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("拉丁文词形（WORDS 词典）", systemImage: "scroll").font(.caption.weight(.semibold)).foregroundStyle(Moon.gold)
                            ForEach(latin.indices, id: \.self) { i in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(latin[i].grammar).font(.caption2).foregroundStyle(.secondary)
                                    Text(latin[i].meaning).font(.callout)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle(isWord ? "查词" : "翻译")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button(copied ? "已复制" : "复制译文", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = result; copied = true
                    }
                    .disabled(result == nil)
                    Spacer()
                    Button("欧路词典", systemImage: "book") {
                        DictPiP.shared.show(req.text, lang: ["de", "fr"].contains(source.rawValue) ? source.rawValue : "en")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .translationTask(config) { session in
            if let r = try? await session.translate(input.isEmpty ? req.text : input) { result = r.targetText; note = nil }
            else { note = "离线翻译也不可用：请联网，或在系统设置中下载语言包。" }
        }
        .task(id: target) { await run() }
        .onAppear {
            source = engine.detect(req.context ?? req.text, docLang: req.docLang)
        }
    }

    private func run() async {
        result = nil; note = nil; dict = []; credit = nil; input = req.text
        let src = engine.detect(req.context ?? req.text, docLang: req.docLang)
        source = src
        if src == .la, isWord { latin = await LatinLexicon.shared.lookup(req.text) }
        // 《论语》等有人工译本的整段：先用理雅各英译、Pure 白话（同一段只查一次）
        if refsTask == nil {
            let text = req.text, word = isWord
            refsTask = Task { word ? [] : await AlignedTexts.refs(for: text) }
        }
        let refs = await refsTask?.value ?? []
        if Task.isCancelled { return }
        if let r = refs.first(where: { $0.lang == target.rawValue }) {
            result = r.text; credit = r.credit
            return
        }
        if src == target { result = req.text; return }
        // 没有这种语言的人工译本：从英译（其次白话）转译，不直接翻文言
        var from = src
        var text = req.text
        if let base = refs.first(where: { $0.lang == "en" }) ?? refs.first(where: { $0.lang == "zh" && $0.credit == "Pure 白话" }),
           let l = GlossLang(rawValue: base.lang), l != target {
            text = base.text; from = l
            credit = "据\(base.credit)转译 · 机器翻译，仅供参考"
        } else if !refs.isEmpty || src == .zh {
            credit = "机器翻译，仅供参考"
        }
        if TranslateMode.current == .online,
           let r = await OnlineTranslator.shared.translate([text], from: from.rawValue, to: target.rawValue)?.first, !r.isEmpty {
            if Task.isCancelled { return }
            result = r
            if isWord { dict = await OnlineTranslator.shared.dictionary(req.text, from: src.rawValue, to: target.rawValue) }
            return
        }
        if Task.isCancelled { return }
        if src == .la {
            result = latin.first.map { $0.meaning } ?? "—"
            note = "在线翻译不可用，显示的是 WORDS 词典的英文释义。"
            return
        }
        #if DEBUG
        note = "在线翻译失败（\(from.rawValue) → \(target.rawValue)，参考译文 \(refs.map(\.lang).joined(separator: ","))），改用 Apple 离线翻译"
        #endif
        input = text
        config = TranslationSession.Configuration(source: from.locale, target: target.locale)
    }
}

// MARK: - 截图用：直接打开某一段的翻译面板

struct TranslateLaunchView: View {
    let textId: String
    let index: Int
    @State private var req: TranslateRequest?
    @State private var engine = GlossEngine()

    var body: some View {
        Color.clear
            .sheet(item: $req) { r in TranslatePanel(req: r, engine: engine) }
            .task {
                guard let ps = await AlignedTexts.paragraphs(textId), ps.indices.contains(index) else { return }
                req = TranslateRequest(text: ps[index], docLang: String(textId.split(separator: "-").last ?? "en"))
            }
    }
}
