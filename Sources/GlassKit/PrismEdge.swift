import SwiftUI

/// 一与多·棱镜边（普罗提诺“太一流溢”）：至纯卡片的边上，一道白光被玻璃分成淡淡的七彩；
/// 开着“光随手动”时，色带随手机倾斜转动
struct PrismEdge<S: InsettableShape>: View {
    let shape: S
    @Environment(\.glassStyle) private var style

    var body: some View {
        if style.prismOn {
            PrismEdgeLayer(shape: shape, follow: style.tiltOn)
        }
    }
}

private struct PrismEdgeLayer<S: InsettableShape>: View {
    let shape: S
    let follow: Bool
    @State private var light = TiltLight.shared
    @State private var held = false
    @Environment(\.colorScheme) private var scheme

    private static var spectrum: [Color] {
        [.white,
         Color(red: 1.0, green: 0.72, blue: 0.78),
         Color(red: 1.0, green: 0.86, blue: 0.55),
         Color(red: 0.70, green: 0.95, blue: 0.78),
         Color(red: 0.62, green: 0.86, blue: 1.0),
         Color(red: 0.80, green: 0.74, blue: 1.0),
         .white]
    }

    var body: some View {
        let turn = follow ? Angle.degrees(light.x * 80 + light.y * 45) : .degrees(-35)
        let g = AngularGradient(colors: Self.spectrum, center: .center, angle: turn)
        ZStack {
            shape.strokeBorder(g, lineWidth: 1.6)
            shape.strokeBorder(g, lineWidth: 5).blur(radius: 4).opacity(0.5)
        }
        .opacity(scheme == .dark ? 0.75 : 0.9)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if follow { light.retain(); held = true } }
        .onDisappear { if held { light.release(); held = false } }
    }
}
