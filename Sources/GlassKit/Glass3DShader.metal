#include <metal_stdlib>
#include <RealityKit/RealityKit.h>
using namespace metal;

// 3D 玻璃材质：正对着看几乎透明，越到边缘越亮（菲涅尔），表面一道随角度移动的高光带
[[visible]]
void pureGlassSurface(realitykit::surface_parameters params)
{
    auto surface = params.surface();
    auto geo = params.geometry();
    auto mc = params.material_constants();

    half3 base = half3(mc.base_color_tint());
    float3 n = normalize(geo.normal());
    float3 v = normalize(geo.view_direction());
    float facing = saturate(abs(dot(n, v)));
    float fresnel = pow(1.0 - facing, 3.0);

    float t = params.uniforms().time();
    float band = smoothstep(0.9, 1.0, sin(dot(n, float3(0.6, 0.8, 0.0)) * 5.0 + t * 0.5) * 0.5 + 0.5);

    half3 rim = mix(half3(1.0), half3(1.0, 0.86, 0.55), half(0.3));
    half3 glow = half3(mc.emissive_color()) * half(params.uniforms().custom_parameter().x);

    surface.set_base_color(base);
    surface.set_emissive_color(rim * half(fresnel * 0.8 + band * 0.22) + glow);
    surface.set_roughness(half(0.03));
    surface.set_metallic(half(0.0));
    surface.set_specular(half(1.0));
    surface.set_clearcoat(half(1.0));
    surface.set_clearcoat_roughness(half(0.02));
    surface.set_opacity(half(saturate(mc.opacity_scale() * (0.3 + 0.7 * fresnel) + band * 0.15)));
}
