import SwiftUI
import UIKit
import WebKit
import NaturalLanguage

// MARK: - 欧路词典画中画
// 不跳出 App：在一个浮在所有界面（包括底部面板）之上的小玻璃窗里打开欧路词典网页版。
// 可拖动、松手吸附到最近的角；可收成一枚小圆钮；可放大；右上角仍保留“在欧路 App 中打开”。

@Observable @MainActor
final class DictPiP {
    static let shared = DictPiP()
    var word: String?
    var lang = "en"
    var collapsed = false
    var large = false
    private var window: PassthroughWindow?

    /// 打开画中画查词
    func show(_ text: String, lang hint: String? = nil) {
        let w = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty else { return }
        lang = hint ?? Self.detect(w)
        withAnimation(.smooth(duration: 0.35)) { word = w; collapsed = false }
        attach()
    }

    func close() { withAnimation(.smooth(duration: 0.3)) { word = nil } }

    /// 欧路系网页词典：英语用欧路，德语用德语助手，法语用法语助手（同一家公司）
    var url: URL? {
        guard let w = word?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        switch lang {
        case "de": return URL(string: "https://www.godic.net/dicts/de/\(w)")
        case "fr": return URL(string: "https://www.frdic.com/dicts/fr/\(w)")
        default: return URL(string: "https://dict.eudic.net/dicts/en/\(w)")
        }
    }

    static func detect(_ s: String) -> String {
        let r = NLLanguageRecognizer()
        r.languageConstraints = [.english, .german, .french, .simplifiedChinese]
        r.processString(s)
        if s.contains(where: { "äöüßÄÖÜ".contains($0) }) { return "de" }
        if s.contains(where: { "éèêàçœùâîô".contains($0) }) { return "fr" }
        switch r.dominantLanguage {
        case .german?: return "de"
        case .french?: return "fr"
        default: return "en"
        }
    }

    /// 挂一个透明的顶层窗口：只有小窗本身接收触摸，其余区域穿透到下面
    private func attach() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        else { return }
        let w = PassthroughWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.backgroundColor = .clear
        let host = UIHostingController(rootView: DictPiPOverlay())
        host.view.backgroundColor = .clear
        w.rootViewController = host
        w.isHidden = false
        window = w
    }
}

final class PassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let v = super.hitTest(point, with: event) else { return nil }
        return v === rootViewController?.view ? nil : v
    }
}

struct DictPiPOverlay: View {
    @State private var pip = DictPiP.shared
    @State private var corner = CGPoint(x: 1, y: 1)    // 0/1：左右、上下
    @State private var drag: CGSize = .zero
    @Namespace private var ns

    var body: some View {
        GeometryReader { geo in
            if let word = pip.word {
                let size = pip.collapsed ? CGSize(width: 56, height: 56)
                    : (pip.large ? CGSize(width: geo.size.width - 24, height: geo.size.height * 0.62)
                                 : CGSize(width: min(320, geo.size.width - 40), height: 400))
                let pad: CGFloat = 12
                let x = corner.x == 0 ? pad + size.width / 2 : geo.size.width - pad - size.width / 2
                let y = corner.y == 0 ? geo.safeAreaInsets.top + 56 + size.height / 2
                                      : geo.size.height - geo.safeAreaInsets.bottom - 70 - size.height / 2
                Group {
                    if pip.collapsed { bubble } else { panel(word) }
                }
                .frame(width: size.width, height: size.height)
                .position(x: x + drag.width, y: y + drag.height)
                .gesture(DragGesture(minimumDistance: 6)
                    .onChanged { drag = $0.translation }
                    .onEnded { v in
                        let p = CGPoint(x: x + v.predictedEndTranslation.width, y: y + v.predictedEndTranslation.height)
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                            corner = CGPoint(x: p.x < geo.size.width / 2 ? 0 : 1, y: p.y < geo.size.height / 2 ? 0 : 1)
                            drag = .zero
                        }
                    })
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .ignoresSafeArea(.container, edges: [])
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: pip.collapsed)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: pip.large)
    }

    private var bubble: some View {
        Button { pip.collapsed = false } label: {
            Image(systemName: "character.book.closed.fill")
                .font(.title3).foregroundStyle(Moon.gold)
                .frame(width: 56, height: 56)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityIdentifier("pip.bubble")
    }

    private func panel(_ word: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Capsule().fill(.secondary.opacity(0.5)).frame(width: 30, height: 4).padding(.leading, 6)
                Text(word).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(pip.lang == "de" ? "德语助手" : pip.lang == "fr" ? "法语助手" : "欧路词典")
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                icon("arrow.up.forward.app") { Task { _ = await openEudic(word) } }
                icon(pip.large ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") { pip.large.toggle() }
                icon("minus") { pip.collapsed = true }
                icon("xmark") { pip.close() }
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
            if let u = pip.url {
                DictWebView(url: u)
                    .clipShape(.rect(cornerRadius: 18))
                    .padding([.horizontal, .bottom], 6)
            }
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
        .accessibilityIdentifier("pip.panel")
    }

    private func icon(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.caption.weight(.semibold)).frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }
}

struct DictWebView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.defaultWebpagePreferences.preferredContentMode = .mobile
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.isOpaque = false
        v.backgroundColor = .systemBackground
        v.allowsBackForwardNavigationGestures = true
        v.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {
        if v.url?.absoluteString != url.absoluteString, context.coordinator.last != url {
            context.coordinator.last = url
            v.load(URLRequest(url: url))
        }
    }
    func makeCoordinator() -> C { C() }
    final class C { var last: URL? }
}
