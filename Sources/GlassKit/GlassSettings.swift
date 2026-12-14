import SwiftUI

/// 设置里的“玻璃效果”：总开关、动态风格（带预览）、增强效果
struct GlassSettingsSection: View {
    @AppStorage("glassAnim") private var enabled = true
    @AppStorage("glassMotion") private var motionRaw = GlassMotion.fluid.rawValue
    @AppStorage("glassFX.dialectic") private var dialectic = true
    @AppStorage("glassFX.tilt") private var tilt = true
    @AppStorage("glassFX.lens") private var lens = true
    @AppStorage("glassFX.flow") private var flow = true
    @AppStorage("glassFX.ripple") private var ripple = true
    @AppStorage("glassFX.prism") private var prism = true
    @AppStorage("glassFX.glass3D") private var glass3D = true
    @AppStorage("glassFX.label3D") private var label3D = true
    @Environment(\.glassStyle) private var style

    var body: some View {
        Section {
            Toggle(isOn: $enabled) { Label("Liquid Glass 动画", systemImage: "drop.fill") }
                .accessibilityIdentifier("settings.glassAnim")
            if enabled {
                Picker("动态风格", selection: $motionRaw) {
                    ForEach(GlassMotion.allCases) { m in Text(m.title).tag(m.rawValue) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.glassMotion")
                GlassMotionPreview()
                    .frame(height: 92)
                    .listRowInsets(EdgeInsets())
            }
        } header: { Text("玻璃效果") } footer: {
            if enabled {
                Text(footer)
            } else {
                Text("已关闭：段落动画改用仿玻璃，玻璃不再流动、变形，增强效果也一并关闭。")
            }
        }
        if enabled && !fxRows.isEmpty {
            Section {
                ForEach(fxRows, id: \.id) { r in fx(r.on, r.title, r.icon, r.note, id: r.id) }
            } header: { Text("增强效果") } footer: {
                Text("每种效果对应书里的一个思想。系统打开“降低透明度”时全部关闭；“减弱动态效果”或低电量模式时，会动的效果停下。")
            }
        }
    }

    private struct FXRow { let id: String; let on: Binding<Bool>; let title: String; let icon: String; let note: String }

    /// 已经做好的增强效果（每种效果随各自的版本加入）
    private var fxRows: [FXRow] {
        [
            FXRow(id: "dialectic", on: $dialectic, title: "正反合", icon: "circle.circle",
                  note: "黑格尔的辩证法：贴在一起的两滴玻璃融成一滴金色的合题，分开时被拉断、裂回两滴"),
            FXRow(id: "tilt", on: $tilt, title: "光随手动", icon: "light.max",
                  note: "康德的“现象”：事物怎样显现取决于观看者，玻璃的高光随手机倾斜移动"),
            FXRow(id: "lens", on: $lens, title: "格物透镜", icon: "magnifyingglass",
                  note: "朱熹的“格物致知”：逐字翻译时开一块玻璃放大镜，镜下的字放大细看，松手处的字给出字义"),
            FXRow(id: "flow", on: $flow, title: "流动色调", icon: "water.waves",
                  note: "赫拉克利特的“万物流变”与“上善若水”：书库卡片的玻璃下，颜色像水一样缓缓流动"),
            FXRow(id: "ripple", on: $ripple, title: "感通涟漪", icon: "dot.radiowaves.left.and.right",
                  note: "《易传》的“感而遂通”：点一下段落动画，水波从指尖泛开，经过的概念随之亮起"),
            FXRow(id: "prism", on: $prism, title: "一与多", icon: "rainbow",
                  note: "普罗提诺的“太一流溢”：至纯卡片的玻璃边上，一道白光分成淡淡的七彩，随手机倾斜转动"),
            FXRow(id: "glass3D", on: $glass3D, title: "3D 玻璃", icon: "cube.transparent",
                  note: "柏拉图的洞喻：3D 场景里的透明物体换成真玻璃，正面通透、边缘透亮，转动视角时光在表面移动；下次打开场景时生效"),
            FXRow(id: "label3D", on: $label3D, title: "3D 玻璃名牌", icon: "tag",
                  note: "康德的“直观无概念则盲”：3D 首页选中一个人，头上浮起一块玻璃名牌跟着人物转，点它看详情"),
        ]
    }

    private var footer: String {
        var s = (GlassMotion(rawValue: motionRaw) ?? .fluid).note + "。"
        if style.calm { s += "现在系统开着“减弱动态效果”或低电量模式，暂时按“极简”显示。" }
        return s
    }

    private func fx(_ on: Binding<Bool>, _ title: String, _ icon: String, _ note: String, id: String) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 2) {
                Label(title, systemImage: icon)
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("settings.glassFX.\(id)")
    }
}

/// 风格预览：两滴玻璃一会儿分开、一会儿靠拢，用当前风格的动画
struct GlassMotionPreview: View {
    @Environment(\.glassStyle) private var style
    @State private var together = false
    @Namespace private var ns

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let gap: CGFloat = together ? 18 : 92
            GlassEffectContainer(spacing: style.spacing(16)) {
                ZStack {
                    Color.clear
                    drop("a", Moon.gold, 44)
                        .position(x: w / 2 - gap / 2, y: h / 2)
                    drop("b", Moon.silver, 38)
                        .position(x: w / 2 + gap / 2, y: h / 2 + (together ? 0 : 8))
                    if together {
                        drop("c", Moon.violet, 22)
                            .position(x: w / 2, y: h / 2 - 30)
                    }
                }
            }
            .animation(style.animation(0.8), value: together)
        }
        .task(id: style.motion) {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.8))
                together.toggle()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drop(_ id: String, _ color: Color, _ d: CGFloat) -> some View {
        Circle()
            .fill(color.opacity(0.18))
            .frame(width: d, height: d)
            .glassEffect(Glass.regular.tint(color.opacity(0.35)), in: .circle)
            .glassEffectID(id, in: ns)
            .glassEffectTransition(style.transition)
    }
}
