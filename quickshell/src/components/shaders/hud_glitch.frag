#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float seed;
    vec2 resolution;
    vec4 accentColor;
};

layout(binding = 1) uniform sampler2D source;

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.001 || p >= 0.999) {
        fragColor = texture(source, uv) * qt_Opacity;
        return;
    }

    // Crisp burst envelope peaking cleanly mid-sync
    float env = sin(p * 3.14159);
    float stepTick = floor(p * 7.0);

    // Subtle horizontal slice bands (Kinetic Signal Sync)
    float sliceFreq = mix(11.0, 22.0, fract(seed * 1.37));
    float bandId = floor(uv.y * sliceFreq);
    float rBand = hash12(vec2(bandId + seed, stepTick));
    float isTorn = step(0.76, rBand);

    float dx = (hash12(vec2(bandId * 3.1, stepTick + seed)) - 0.5) * 0.042 * env * isTorn;

    // Fine scanline micro-jitter
    float fineLine = floor(uv.y * resolution.y * 0.35);
    float fineJit = (hash12(vec2(fineLine, stepTick)) - 0.5) * 0.004 * env * step(0.84, hash12(vec2(fineLine + seed, stepTick)));

    float splitAmp = (0.0045 + 0.011 * isTorn) * env;
    vec2 uvCenter = clamp(uv + vec2(dx + fineJit, 0.0), vec2(0.0), vec2(1.0));
    vec2 uvR = clamp(uvCenter + vec2(splitAmp, 0.0), vec2(0.0), vec2(1.0));
    vec2 uvB = clamp(uvCenter - vec2(splitAmp, 0.0), vec2(0.0), vec2(1.0));

    vec4 base = texture(source, uvCenter);
    vec4 sampR = texture(source, uvR);
    vec4 sampB = texture(source, uvB);

    // Recombine RGB chromatic tear cleanly in premultiplied space
    vec3 tornRgb = vec3(sampR.r, base.g, sampB.b);
    float outAlpha = clamp(max(base.a, max(sampR.a, sampB.a) * (0.45 * isTorn + 0.35)), 0.0, 1.0);

    // Sweeping horizontal CRT scanline shimmer restricted inside visible HUD alpha
    float scan = 0.5 + 0.5 * sin(uv.y * resolution.y * 0.78 + p * 26.0);
    float scanMask = step(0.72, scan) * env * 0.16 * outAlpha;
    vec3 finalRgb = clamp(tornRgb + accentColor.rgb * (scanMask + isTorn * 0.09 * env * outAlpha), vec3(0.0), vec3(1.0));

    fragColor = vec4(finalRgb, outAlpha) * qt_Opacity;
}
