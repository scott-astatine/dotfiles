#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float closing;
    vec2 resolution;
    vec4 glowCore;
    vec4 glowEdge;
};

layout(binding = 1) uniform sampler2D source;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float amp = 0.5;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 4; ++i) {
        v += amp * valueNoise(p);
        p = rot * p * 2.07 + vec2(1.7, 9.2);
        amp *= 0.5;
    }
    return v;
}

void main() {
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }
    if (p >= 0.999) {
        fragColor = texture(source, qt_TexCoord0) * qt_Opacity;
        return;
    }

    vec2 uv = qt_TexCoord0;
    float aspect = max(0.5, resolution.x / max(1.0, resolution.y));
    vec2 centered = (uv - 0.5) * vec2(aspect, 1.0);
    float radial = length(centered) / length(vec2(0.5 * aspect, 0.5));

    // Direction-aware smoke drift (rises & swirls outward on close, coalesces inward on open)
    float phase = closing > 0.5 ? (1.0 - p) : p;
    vec2 drift = vec2(sin(phase * 3.14159) * 0.28, -phase * 0.95);
    float n1 = fbm(centered * 4.4 + drift);
    float n2 = fbm(centered * 8.6 - drift * 1.4 + vec2(n1 * 1.6));

    // Center-outward emergence on open, edges-inward collapse on close paired with FBM vapor turbulence
    float radialWeight = 1.0 - radial;
    float field = clamp(radialWeight * 0.44 + n1 * 0.36 + n2 * 0.20, 0.0, 1.0);

    // Tightly calibrated threshold window (~0.26..0.74 active field) so every millisecond visibly animates
    float threshold = mix(0.76, -0.02, p);
    float dist = field - threshold;

    // Crisp solid cutoff + rich glowing plasma frontier & curling smoke wisps
    float solidMask = smoothstep(-0.015, 0.038, dist);
    float emberRim = smoothstep(-0.055, 0.020, dist) * (1.0 - smoothstep(0.020, 0.095, dist));

    vec2 swirl = vec2((n2 - 0.5) * 1.85, -(n1 * 0.95 + 0.30));
    vec2 uvDisplaced = clamp(uv + swirl * (1.0 - solidMask) * 0.080, vec2(0.0), vec2(1.0));
    vec4 tex = texture(source, uvDisplaced);

    // Swirling smoky wisps trailing off the frontier (boosted visibility on both bright cards & dark scrim)
    float wispMask = smoothstep(-0.34, 0.035, dist) * (1.0 - solidMask) * (0.62 + 1.05 * n2);
    vec3 plasmaColor = mix(glowEdge.rgb, glowCore.rgb, clamp(n1 * 1.40, 0.0, 1.0));
    vec3 frontierGlow = mix(plasmaColor, vec3(1.0), emberRim * 0.30);

    // Premultiplied alpha compositing matching Qt 6 FBO textures
    vec3 baseRgb = tex.rgb * solidMask;
    float baseAlpha = tex.a * solidMask;

    float rimStrength = emberRim * (0.85 + 0.95 * max(tex.a, n2 * 0.88));
    vec3 smokeRgb = frontierGlow * (wispMask * 1.05 + rimStrength * 1.95);
    float outAlpha = clamp(baseAlpha + wispMask * 0.72 + rimStrength * 0.98, 0.0, 1.0);

    vec3 finalRgb = clamp(baseRgb + smokeRgb, vec3(0.0), vec3(1.0));
    fragColor = vec4(finalRgb, outAlpha) * qt_Opacity;
}
