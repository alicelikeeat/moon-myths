#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// 格物透镜：圆内放大（中心最大、向边缘平滑回到 1 倍），镜缘带一点色散，像真玻璃
[[ stitchable ]] half4 glassLens(float2 pos, SwiftUI::Layer layer, float2 c, float r, float mag) {
    float2 d = pos - c;
    float dist = length(d);
    if (dist >= r) { return layer.sample(pos); }
    float t = dist / r;
    float k = mix(1.0 / mag, 1.0, smoothstep(0.0, 1.0, t * t * t));
    half4 col = layer.sample(c + d * k);
    float edge = smoothstep(0.7, 1.0, t);
    if (edge > 0.0) {
        half4 cr = layer.sample(c + d * (k * 1.015));
        half4 cb = layer.sample(c + d * (k * 0.985));
        col.r = mix(col.r, cr.r, half(edge));
        col.b = mix(col.b, cb.b, half(edge));
    }
    return col;
}
