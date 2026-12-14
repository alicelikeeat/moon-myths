import RealityKit
import UIKit
import Metal
import Foundation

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

    /// 着色器只编译一次：之后每个物体都从这块材质复制，改颜色和透明度（复制很便宜）
    nonisolated(unsafe) private static var base: CustomMaterial?? = nil
    /// 同样参数的物体共用同一块材质，RealityKit 可以合批绘制
    nonisolated(unsafe) private static var cache: [String: CustomMaterial] = [:]
    private static let lock = NSLock()

    private static func baseMaterial() -> CustomMaterial? {
        if let b = base { return b }
        var made: CustomMaterial?
        if let library {
            made = try? CustomMaterial(surfaceShader: .init(named: "pureGlassSurface", in: library), lightingModel: .lit)
            // 只画正面：透明物体背面也画一遍，像素开销翻倍
            made?.faceCulling = .back
        }
        base = .some(made)
        return made
    }

    /// 玻璃材质；不可用时用 fallback
    static func material(_ c: UIColor, opacity: Float, glow: Float = 0,
                         fallback: () -> any RealityKit.Material) -> any RealityKit.Material {
        guard enabled else { return fallback() }
        lock.lock(); defer { lock.unlock() }
        guard let b = baseMaterial() else { return fallback() }
        var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &bl, alpha: &a)
        let key = String(format: "%.3f %.3f %.3f %.3f %.3f", r, g, bl, opacity, glow)
        if let m = cache[key] { return m }
        var m = b
        m.baseColor = .init(tint: c)
        if glow > 0 {
            // 自定义材质没有发光强度，强度放在 custom 参数里交给着色器
            m.emissiveColor = .init(color: c)
            m.custom.value = SIMD4<Float>(min(glow, 8) * 0.25, 0, 0, 0)
        }
        m.blending = .transparent(opacity: .init(floatLiteral: opacity))
        cache[key] = m
        return m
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
