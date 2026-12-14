import SwiftUI

/// 格物透镜（朱熹“格物致知”）：逐字翻译时，一块可拖动的玻璃放大镜贴在正文上；
/// 镜下的字被放大细看（格物），松手处的字给出字义（致知）
struct GlassLensEffect: ViewModifier {
    let center: CGPoint?
    var radius: CGFloat = GlassLens.radius
    var mag: CGFloat = 1.8

    func body(content: Content) -> some View {
        content.layerEffect(
            ShaderLibrary.glassLens(.float2(center ?? .zero), .float(radius), .float(mag)),
            maxSampleOffset: CGSize(width: radius, height: radius),
            isEnabled: center != nil)
    }
}

enum GlassLens {
    static let radius: CGFloat = 52
}

/// 镜框：亮边、一道弧形高光和投影，高光随手机倾斜移动
struct GlassLensRim: View {
    var radius: CGFloat = GlassLens.radius

    var body: some View {
        let d = radius * 2
        ZStack {
            Circle().fill(Color.white.opacity(0.001))
            Circle().strokeBorder(
                LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.2), Moon.gold.opacity(0.7)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 2.4)
            Circle().strokeBorder(Color.black.opacity(0.1), lineWidth: 0.6).padding(2.4)
            Circle().trim(from: 0.56, to: 0.72)
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .padding(7)
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
        .tiltSheen(Circle(), strength: 0.8)
        .contentShape(Circle())
        .accessibilityIdentifier("gloss.lensRim")
    }
}

/// 记下每个字的位置（引用类型，改了不触发重绘）
final class GlossFrames {
    var box: [Int: CGRect] = [:]
}
