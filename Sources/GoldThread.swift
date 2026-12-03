import SwiftUI

/// 至高段落的标记：右上角一枚静止的金色皇冠，放在 Liquid Glass 小圆片里
struct SupremeCrown: View {
    var body: some View {
        Image(systemName: "crown.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Moon.gold)
            .frame(width: 26, height: 26)
            .glassEffect(Glass.regular.tint(Moon.gold.opacity(0.3)), in: .circle)
            .accessibilityLabel("至高段落")
    }
}
