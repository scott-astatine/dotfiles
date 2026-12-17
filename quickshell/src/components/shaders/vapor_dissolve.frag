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

vec2 hash22(vec2 p) {
    vec3 a = fract(p.xyx * vec3(123.34, 234.34, 345.65));
    a += dot(a, a + 34.45);
    return fract(vec2(a.x * a.y, a.y * a.z));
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

// Crisp burning ember flecks with visible tangential streak tails (Doctor Strange spark vibe)
vec2 sparkLayer(vec2 coord, float scale, vec2 velocityFlow, float phase, float densityCut) {
    vec2 gv = coord * scale;
    vec2 id = floor(gv);
    vec2 f = fract(gv) - 0.5;

    float bestGlow = 0.0;
    float bestCore = 0.0;
    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            vec2 off = vec2(float(x), float(y));
            vec2 cellId = id + off;
            vec2 rnd = hash22(cellId);
            if (rnd.x < densityCut) continue;

            float life = fract(rnd.y + phase * (0.85 + rnd.x * 0.75));
            vec2 jitter = (rnd - 0.5) * 0.62;
            vec2 pos = off + jitter + velocityFlow * (life - 0.45) * 0.34;
            vec2 d = f - pos;

            // Tangential spin trajectory around center + subtle downward ember scatter
            float ang = atan(coord.y, coord.x) + 1.5708 + (rnd.y - 0.5) * 0.65;
            vec2 dir = vec2(cos(ang), sin(ang));
            float len = 0.14 + 0.22 * rnd.y;
            float proj = clamp(dot(d, dir), -len, len);
            float distLine = length(d - dir * proj);

            // Tapered needle-like spark: wider/hotter bright head tapering sharply along trailing tail
            float along = clamp((proj + len) / max(0.001, 2.0 * len), 0.0, 1.0);
            float halfWidth = mix(0.014, 0.055, pow(along, 0.75));
            float flicker = 0.45 + 0.55 * sin(life * 3.14159);
            float outer = smoothstep(halfWidth, halfWidth * 0.16, distLine) * (0.25 + 0.75 * along) * flicker;
            float hot = smoothstep(0.026, 0.004, length(d - dir * len * 0.55)) * flicker;

            bestGlow = max(bestGlow, outer);
            bestCore = max(bestCore, hot);
        }
    }
    return vec2(bestGlow, bestCore);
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

    // Gentle spawn envelope on opening avoids abrupt frame-1 pop
    float spawnFade = closing > 0.5 ? 1.0 : smoothstep(0.0, 0.16, p);

    // Fade softly before hitting the outer layer rectangle so smoke never clips sharply
    float edgeDist = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
    float rectFade = smoothstep(0.0, 0.10, edgeDist);

    // Direction-aware smoke drift
    float phase = closing > 0.5 ? (1.0 - p) : p;
    vec2 drift = vec2(sin(phase * 3.14159) * 0.24, -phase * 1.15);
    float n1 = fbm(centered * 4.2 + drift);
    float n2 = fbm(centered * 8.4 - drift * 1.5 + vec2(n1 * 1.8));
    float n3 = fbm(centered * 14.0 + drift * 0.8);

    float radialWeight = 1.0 - radial;
    float field = clamp(radialWeight * 0.44 + n1 * 0.36 + n2 * 0.20, 0.0, 1.0);

    float threshold = mix(0.76, -0.02, p);
    float dist = field - threshold;

    // Soft-edged dissolve frontier + lacy curled smoke band
    float solidMask = smoothstep(-0.025, 0.045, dist);
    float emberRim = smoothstep(-0.065, 0.015, dist) * (1.0 - smoothstep(0.015, 0.095, dist));

    vec2 swirl = vec2((n2 - 0.5) * 2.4, -(n1 * 1.15 + 0.35));
    vec2 uvDisplaced = clamp(uv + swirl * (1.0 - solidMask) * 0.09, vec2(0.0), vec2(1.0));
    vec4 tex = texture(source, uvDisplaced);

    // Airy lacy FBM smoke wisps + restrained warm frontier illumination
    float wispBand = smoothstep(-0.48, 0.03, dist) * (1.0 - solidMask * 0.88);
    float lacyCurl = smoothstep(0.30, 0.82, n2 * 0.65 + n3 * 0.35);
    float smokeAlpha = wispBand * lacyCurl * rectFade * spawnFade * 0.48;

    vec3 accentTint = clamp(mix(glowEdge.rgb, glowCore.rgb, clamp(n1 * 1.2, 0.0, 1.0)) * 0.78, vec3(0.0), vec3(0.82));
    vec3 darkSmoke = vec3(0.06, 0.05, 0.06);
    vec3 smokeColor = mix(darkSmoke, accentTint, clamp(emberRim * 1.65 + n2 * 0.36, 0.0, 0.72));

    float rimBoost = closing < 0.5 ? (0.34 + 0.36 * n2) : (0.24 + 0.28 * n2);
    float rimAlpha = emberRim * rectFade * spawnFade * rimBoost * max(tex.a, 0.36);
    float veilAlpha = clamp(smokeAlpha + rimAlpha, 0.0, 0.68);
    vec3 veilRgb = mix(smokeColor, accentTint * 1.25, clamp(emberRim * 1.85, 0.0, 0.82)) * veilAlpha;

    // Burning tangential ember sparks strictly during OPENING (closing < 0.5)
    vec2 sparkData = vec2(0.0);
    if (closing < 0.5) {
        float openSparkEnv = smoothstep(0.03, 0.18, p) * (1.0 - smoothstep(0.60, 0.96, p));
        float frontierZone = smoothstep(-0.26, 0.020, dist) * (1.0 - smoothstep(0.04, 0.22, dist));
        vec2 tangentFlow = vec2(-centered.y, centered.x) * 1.45 + normalize(centered + vec2(0.0001)) * 0.45;

        vec2 s1 = sparkLayer(centered + drift * 0.30, 18.0, tangentFlow, p * 2.3, 0.78);
        vec2 s2 = sparkLayer(centered - drift * 0.22 + vec2(2.7, 1.3), 29.0, tangentFlow * 1.28, p * 3.1, 0.82);
        sparkData = max(s1, s2 * 0.92) * frontierZone * openSparkEnv * rectFade;
    }

    vec3 sparkAmber = mix(glowCore.rgb * 1.20, vec3(1.0, 0.66, 0.18), 0.72);
    vec3 sparkHot = vec3(1.0, 0.92, 0.72);
    float sparkAlpha = clamp(sparkData.x * 1.05 + sparkData.y * 0.85, 0.0, 1.0);
    vec3 sparkRgb = sparkAmber * (sparkData.x * 1.05) + sparkHot * (sparkData.y * 0.85);

    // Strict Porter-Duff compositing: UI -> smoky veil -> fiery sparks on top
    vec4 base = tex * solidMask;
    vec3 midRgb = veilRgb + base.rgb * (1.0 - veilAlpha);
    float midAlpha = clamp(veilAlpha + base.a * (1.0 - veilAlpha), 0.0, 1.0);

    vec3 outRgb = clamp(sparkRgb + midRgb * (1.0 - sparkAlpha * 0.25), vec3(0.0), vec3(1.0));
    float outAlpha = clamp(sparkAlpha + midAlpha * (1.0 - sparkAlpha), 0.0, 1.0);

    fragColor = vec4(outRgb, outAlpha) * qt_Opacity;
}
