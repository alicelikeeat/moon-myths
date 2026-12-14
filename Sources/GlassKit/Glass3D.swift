import RealityKit
import UIKit
import Metal

/// 3D 玻璃（柏拉图的洞喻）：3D 场景里的半透明物体换成真正的玻璃材质——正对着看通透，
/// 边缘透亮，高光随视角移动。设备不支持自定义材质（如模拟器）时退回原来的材质。
enum Glass3D {
    private static let library: MTLLibrary? = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary()

    /// 设置里开着“3D 玻璃”、总开关开着、没开“降低透明度”
    static var enabled: Bool {
        let d = UserDefaults.standard
        let on = d.object(forKey: "glassFX.glass3D") as? Bool ?? true
        let master = d.object(forKey: "glassAnim") as? Bool ?? true
        return on && master && !UIAccessibility.isReduceTransparencyEnabled
    }

    /// 玻璃材质；不可用时用 fallback
    static func material(_ c: UIColor, opacity: Float, glow: Float = 0,
                         fallback: () -> any RealityKit.Material) -> any RealityKit.Material {
        guard enabled, let library else { return fallback() }
        do {
            var m = try CustomMaterial(surfaceShader: .init(named: "pureGlassSurface", in: library), lightingModel: .lit)
            m.baseColor = .init(tint: c)
            if glow > 0 {
                // 自定义材质没有发光强度，强度放在 custom 参数里交给着色器
                m.emissiveColor = .init(color: c)
                m.custom.value = SIMD4<Float>(min(glow, 8) * 0.25, 0, 0, 0)
            }
            m.blending = .transparent(opacity: .init(floatLiteral: opacity))
            m.faceCulling = .none
            return m
        } catch {
            return fallback()
        }
    }
}

/// Stage3D/Scenes3D 用：半透明的 PBR 物体换成 3D 玻璃
func glassMat(_ c: UIColor, opacity: Float, rough: Float = 0.05, glow: Float = 0) -> any RealityKit.Material {
    Glass3D.material(c, opacity: opacity, glow: glow) { mat(c, opacity: opacity, rough: rough, glow: glow) }
}

/// Supreme3D 用：带清漆的 PBR 退路
func glassPBR(_ c: UIColor, opacity: Float, rough: Float = 0.03, glow: Float = 0) -> any RealityKit.Material {
    Glass3D.material(c, opacity: opacity, glow: glow) { pbr(c, opacity: opacity, rough: rough, glow: glow) }
}
