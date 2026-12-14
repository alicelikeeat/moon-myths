import SwiftUI
import CoreMotion
import Observation

// MARK: - 光随手动：玻璃的高光随手机倾斜移动
//
// 康德说，我们看到的是“现象”：事物怎样显现，取决于观看者的立足点。
// 这里玻璃上的光也一样：同一块玻璃，换个角度拿手机，亮处就挪到另一边。
// 陀螺仪每秒最多 20 次，只在有玻璃在屏幕上时才开；减弱动态效果、低电量模式时不开。

@Observable
final class TiltLight {
    static let shared = TiltLight()

    /// 相对拿手机的平常姿势的倾斜，-1…1（x 向右为正，y 向下为正）
    private(set) var x: Double = 0
    private(set) var y: Double = 0

    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var base: (x: Double, y: Double)?
    @ObservationIgnored private var demo: Timer?

    private init() {}

    func retain() {
        users += 1
        if users == 1 { start() }
    }

    func release() {
        users = max(0, users - 1)
        if users == 0 { stop() }
    }

    private func start() {
        #if DEBUG
        // 截图用：模拟器没有陀螺仪，`-tiltDemo` 让光自己慢慢绕圈
        if ProcessInfo.processInfo.arguments.contains("-tiltDemo") {
            let t0 = Date().timeIntervalSinceReferenceDate
            demo = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
                let t = Date().timeIntervalSinceReferenceDate - t0
                self?.set(0.8 * sin(t * 0.9), 0.6 * cos(t * 0.9))
            }
            return
        }
        #endif
        guard motion.isDeviceMotionAvailable else { return }
        base = nil
        motion.deviceMotionUpdateInterval = 1.0 / 20
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            // 以刚拿起时的姿势为“正”，之后慢慢跟上新的姿势，所以只有倾斜的变化才让光移动
            var b = self.base ?? (g.x, g.y)
            b.x += (g.x - b.x) * 0.004
            b.y += (g.y - b.y) * 0.004
            self.base = b
            let nx = max(-1, min(1, (g.x - b.x) * 3))
            let ny = max(-1, min(1, (g.y - b.y) * 3))
            self.set(self.x + (nx - self.x) * 0.3, self.y + (ny - self.y) * 0.3)
        }
    }

    private func stop() {
        motion.stopDeviceMotionUpdates()
        demo?.invalidate()
        demo = nil
        set(0, 0)
    }

    /// 变化太小时不更新，省得界面白白重画
    private func set(_ nx: Double, _ ny: Double) {
        // 手拿着不动时陀螺仪的细微抖动不算：变化不到 1.5% 就不重画
        if abs(nx - x) > 0.015 || nx == 0 && x != 0 { x = nx }
        if abs(ny - y) > 0.015 || ny == 0 && y != 0 { y = ny }
    }
}

/// 叠在玻璃上的一层会随倾斜移动的光：一团柔光 + 一道边缘反光
struct TiltSheenLayer<S: Shape>: View {
    let shape: S
    var strength: Double = 1
    private let light = TiltLight.shared

    var body: some View {
        // 光团和边缘反光都只画一次；手机倾斜时只是把光团平移（不重新画渐变），所以很省
        GeometryReader { g in
            ZStack {
                TiltGlow(light: light, size: g.size, strength: strength)
                    .clipShape(shape)
                shape.stroke(LinearGradient(colors: [Color.white.opacity(0.75 * strength), Color.white.opacity(0.05), Color.white.opacity(0.3 * strength)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing),
                             lineWidth: 1)
            }
            .frame(width: g.size.width, height: g.size.height)
            .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { light.retain() }
        .onDisappear { light.release() }
    }
}

/// 光团：只有它读倾斜值，所以手机一动只有这一小块跟着更新，而且只是平移
private struct TiltGlow: View {
    let light: TiltLight
    let size: CGSize
    let strength: Double

    var body: some View {
        let r = max(size.width, size.height)
        // 光从左上照来；手机向右倾，亮处往左移，像真的光源固定在空中
        RadialGradient(colors: [Color.white.opacity(0.26 * strength), Color.white.opacity(0)],
                       center: .center, startRadius: 0, endRadius: r * 0.7)
            .frame(width: r * 1.4, height: r * 1.4)
            .offset(x: size.width * (0.3 - light.x * 0.45) - r * 0.7,
                    y: size.height * (0.12 - light.y * 0.4) - r * 0.7)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

private struct TiltSheen<S: Shape>: ViewModifier {
    let shape: S
    let strength: Double
    let enabled: Bool
    @Environment(\.glassStyle) private var style

    func body(content: Content) -> some View {
        content.overlay {
            if enabled && style.tiltOn { TiltSheenLayer(shape: shape, strength: strength) }
        }
    }
}

extension View {
    /// 光随手动：在玻璃上加一层随手机倾斜移动的高光（效果关闭时什么也不加）
    func tiltSheen<S: Shape>(_ shape: S, strength: Double = 1, enabled: Bool = true) -> some View {
        modifier(TiltSheen(shape: shape, strength: strength, enabled: enabled))
    }
}
