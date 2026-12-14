import SwiftUI

@main
struct PureApp: App {
    /// 调试用启动参数：`-book <id>` 选书（默认康德），`-startChapter N` 直接打开第 N 章（从 0 开始）
    private let launch: (book: Book, index: Int)? = {
        let args = ProcessInfo.processInfo.arguments
        func value(_ key: String) -> String? {
            guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        guard let n = value("-startChapter").flatMap({ Int($0) }),
              let book = findBook(value("-book") ?? "kant-cpr"),
              book.chapters.indices.contains(n) else { return nil }
        return (book, n)
    }()

    @AppStorage("appearance") private var appearance = "dark"

    /// 截图用：`-openBook <bookId>` 直接打开书籍页
    private let bookLaunch: Book? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-openBook"), i + 1 < args.count else { return nil }
        return findBook(args[i + 1])
    }()

    /// 截图用：`-openReader <bookId>`（可加 `-readerQuery <文本>`）直接打开全文
    private let readerLaunch: (book: Book, query: String?)? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-openReader"), i + 1 < args.count, let b = findBook(args[i + 1]) else { return nil }
        var q: String? = nil
        if let j = args.firstIndex(of: "-readerQuery"), j + 1 < args.count { q = args[j + 1] }
        return (b, q)
    }()

    /// 截图用：`-openTranslate <全文 id> <段号>` 直接打开某一段的翻译面板（目标语言用 `-glossTarget`）
    private let translateLaunch: (String, Int)? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-openTranslate"), i + 2 < args.count, let n = Int(args[i + 2]) else { return nil }
        return (args[i + 1], n)
    }()

    /// 截图用：`-openScene <全文 id> <段号>` 直接打开某一段的动画
    private let sceneLaunch: (String, Int)? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-openScene"), i + 2 < args.count, let n = Int(args[i + 2]) else { return nil }
        return (args[i + 1], n)
    }()

    /// 截图用：`-lunyuImmersive <段号>` 直接打开《论语》全屏沉浸模式的样板章
    private let lunyuImmersiveLaunch: Int? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-lunyuImmersive"), i + 1 < args.count else { return nil }
        return Int(args[i + 1])
    }()

    /// 截图用：`-kantImmersive <段号>` 直接打开《纯粹理性批判》全屏沉浸模式的样板段
    private let kantImmersiveLaunch: Int? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-kantImmersive"), i + 1 < args.count else { return nil }
        return Int(args[i + 1])
    }()

    private let animGrid: (String, Int, Int)? = {
        let args = ProcessInfo.processInfo.arguments
        func value(_ key: String) -> String? {
            guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        guard let id = value("-animGrid") else { return nil }
        return (id, Int(value("-animPage") ?? "0") ?? 0, Int(value("-animBeat") ?? "0") ?? 0)
    }()

    init() {
        // 截图用：`-openPassages` 直接显示原文页
        if ProcessInfo.processInfo.arguments.contains("-openPassages") {
            UserDefaults.standard.set(1, forKey: "chapterMode")
        } else if ProcessInfo.processInfo.arguments.contains("-startChapter") {
            UserDefaults.standard.set(0, forKey: "chapterMode")
        }
    }

    private var scheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "system": return nil
        default: return .dark
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if ProcessInfo.processInfo.arguments.contains("-formulaDemo") {
                    FormulaDemoView()
                } else if let p = lunyuImmersiveLaunch {
                    LunyuImmersiveLaunchView(p: p)
                } else if let p = kantImmersiveLaunch {
                    KantImmersiveLaunchView(id: p)
                } else if let t = translateLaunch {
                    TranslateLaunchView(textId: t.0, index: t.1)
                } else if let s = sceneLaunch {
                    SceneLaunchView(textId: s.0, index: s.1)
                } else if let g = animGrid {
                    AnimGridView(textId: g.0, page: g.1, beat: g.2)
                } else if ProcessInfo.processInfo.arguments.contains("-openTimeline") {
                    NavigationStack { HistoryTimelineView() }
                } else if let b = bookLaunch {
                    NavigationStack { BookView(book: b) }
                } else if let r = readerLaunch {
                    NavigationStack { BookReaderView(book: r.book, query: r.query) }
                } else if let l = launch {
                    NavigationStack { ChapterView(book: l.book, index: l.index) }
                } else {
                    HomeView()
                }
            }
            .tint(Color(red: 0.56, green: 0.64, blue: 0.80))
            .preferredColorScheme(scheme)
            .glassStyleRoot()
        }
    }
}
