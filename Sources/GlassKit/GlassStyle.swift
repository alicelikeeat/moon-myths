import SwiftUI
import Observation

// MARK: - 玻璃模块：一个总开关 + 一种动态风格 + 几种增强效果
//
// 全 App 共用一个 `GlassStyle`，从根视图注入环境（`\.glassStyle`）。
// 各处的玻璃和动画读它来决定：用不用原生玻璃、怎么动、开哪些增强效果。
// 系统“减弱动态效果”、低电量模式会自动让动态退到“极简”；“降低透明度”时增强效果全部关闭。

/// 玻璃怎么动
enum GlassMotion: String, CaseIterable, Identifiable {
    /// 流体：换拍时流动、变形，靠近的融在一起（默认）
    case fluid
    /// 柔和：慢慢淡入淡出，不回弹，玻璃之间不融合
    case gentle
    /// 弹性：回弹更明显，像按下去的水滴
    case bouncy
    /// 极简：只淡入淡出，不变形，最省电
    case minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fluid: "流体"
        case .gentle: "柔和"
        case .bouncy: "弹性"
        case .minimal: "极简"
        }
    }

    var note: String {
        switch self {
        case .fluid: "换拍时流动、变形，靠近的融在一起"
        case .gentle: "慢慢淡入淡出，不回弹，不融合"
        case .bouncy: "回弹更明显，像按下去的水滴"
        case .minimal: "只淡入淡出，不变形，最省电"
        }
    }
}

/// 全 App 的玻璃设定
struct GlassStyle: Equatable {
    /// 总开关：关掉时段落动画改用仿玻璃，增强效果全部关闭
    var enabled = true
    /// 用户选的动态风格
    var chosen: GlassMotion = .fluid
    /// 系统“减弱动态效果”或低电量模式：动态退到极简，持续动画暂停
    var calm = false
    /// 系统“降低透明度”
    var solid = false

    // 增强效果（各自一个开关）
    // （每种效果随各自的版本接上设置；没接上之前保持关闭）
    var dialectic = false    // 正反合：靠近的玻璃融成一滴，分开时裂开
    var tilt = false         // 光随手动：高光随手机倾斜移动
    var lens = false         // 透镜：逐字翻译时可拖动的放大镜
    var flow = false         // 流动色调：玻璃下慢慢流动的颜色（持续动画）
    var ripple = false       // 涟漪：点按时泛起一圈水波
    var prism = false        // 棱镜边：至纯卡片边缘的淡彩

    /// 实际生效的动态风格
    var motion: GlassMotion { calm || !enabled ? .minimal : chosen }

    /// 增强效果是否可用：总开关打开、没有“降低透明度”
    var enhanced: Bool { enabled && !solid }

    var dialecticOn: Bool { enhanced && dialectic && motion != .minimal }
    var tiltOn: Bool { enhanced && tilt && !calm }
    var lensOn: Bool { enhanced && lens }
    var flowOn: Bool { enhanced && flow }
    /// 流动色调是否在动（减弱动态效果、低电量时静止）
    var flowMoving: Bool { flowOn && !calm }
    var rippleOn: Bool { enhanced && ripple && !calm }
    var prismOn: Bool { enhanced && prism }

    /// 一般的状态切换动画（选中、展开、出现）
    func animation(_ base: Double = 0.5) -> Animation {
        switch motion {
        case .fluid: .spring(duration: base, bounce: 0.2)
        case .gentle: .easeInOut(duration: base * 1.3)
        case .bouncy: .spring(duration: base * 1.1, bounce: 0.42)
        case .minimal: .easeInOut(duration: 0.22)
        }
    }

    /// 玻璃移动到新位置的动画（d：原本的移动时长）
    func moveAnimation(_ d: Double) -> Animation {
        switch motion {
        case .fluid: dialecticOn ? .spring(duration: d, bounce: 0.18) : .timingCurve(0.6, 0, 0.4, 1, duration: d)
        case .gentle: .easeInOut(duration: d * 1.15)
        case .bouncy: .spring(duration: d, bounce: 0.38)
        case .minimal: .easeInOut(duration: 0.25)
        }
    }

    /// 玻璃容器的融合距离：基础值按风格放大或取消
    func spacing(_ base: CGFloat) -> CGFloat {
        switch motion {
        case .fluid: dialecticOn ? base * 2.2 : base
        case .bouncy: (dialecticOn ? base * 2.4 : base * 1.3)
        case .gentle, .minimal: 0
        }
    }

    /// 玻璃出现、消失的过渡
    var transition: GlassEffectTransition {
        switch motion {
        case .fluid, .bouncy: .materialize
        case .gentle, .minimal: .identity
        }
    }
}

extension EnvironmentValues {
    @Entry var glassStyle = GlassStyle()
}

/// 低电量模式（系统切换时通知）
@Observable
final class PowerState {
    static let shared = PowerState()
    private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservationIgnored private var token: NSObjectProtocol?

    private init() {
        token = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

/// 根视图：把设置、系统辅助功能和电量合成一个 `GlassStyle` 往下传
struct GlassStyleRoot: ViewModifier {
    @AppStorage("glassAnim") private var enabled = true
    @AppStorage("glassMotion") private var motionRaw = GlassMotion.fluid.rawValue
    @AppStorage("glassFX.dialectic") private var dialectic = true
    @AppStorage("glassFX.tilt") private var tilt = true
    @AppStorage("glassFX.lens") private var lens = true
    @AppStorage("glassFX.flow") private var flow = true
    @AppStorage("glassFX.ripple") private var ripple = true
    @AppStorage("glassFX.prism") private var prism = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        var s = GlassStyle()
        s.enabled = enabled
        s.chosen = GlassMotion(rawValue: motionRaw) ?? .fluid
        s.calm = reduceMotion || PowerState.shared.lowPower
        s.solid = reduceTransparency
        s.dialectic = dialectic
        s.tilt = tilt
        s.lens = lens
        s.flow = flow
        s.ripple = ripple
        s.prism = prism
        return content.environment(\.glassStyle, s)
    }
}

extension View {
    /// 在根视图上调用一次
    func glassStyleRoot() -> some View { modifier(GlassStyleRoot()) }
}
