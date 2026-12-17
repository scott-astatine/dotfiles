#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    vec2 resolution;
    vec4 cardBounds; // left, top, right, bottom in 0..1 UV coords
    vec4 accentColor;
};

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

// Oriented glossy anime teardrop SDF (head at tip, tail trailing behind -forward)
float teardropSdf(vec2 delta, vec2 forward, float r) {
    vec2 ortho = vec2(-forward.y, forward.x);
    float along = dot(delta, forward);
    float perp = dot(delta, ortho);

    if (along >= 0.0) {
        return length(vec2(along, perp)) - r;
    }
    float tailLen = 2.85 * r;
    if (along < -tailLen) {
        return length(vec2(along + tailLen, perp));
    }
    float u = clamp(1.0 + along / tailLen, 0.0, 1.0); // 0 at tail tip, 1 at bulb equator
    float halfW = r * pow(u, 0.65);
    return abs(perp) - halfW;
}

vec4 shadeDroplet(vec2 d, vec2 fwd, float r, float alphaMul) {
    float sdf = teardropSdf(d, fwd, r);
    if (sdf > r * 0.45) return vec4(0.0);

    float fill = smoothstep(0.0025, -0.0015, sdf);
    if (fill <= 0.001) return vec4(0.0);

    vec2 ortho = vec2(-fwd.y, fwd.x);
    float along = dot(d, fwd) / max(0.0001, r);
    float perp = dot(d, ortho) / max(0.0001, r);

    // Glossy water refraction gradient + dark outline rim + bright specular highlight dot
    float edgeDark = smoothstep(-0.45, 0.0, sdf / max(0.0001, r));
    vec3 waterBase = vec3(0.42, 0.86, 1.00);
    vec3 waterDeep = vec3(0.14, 0.48, 0.72);
    vec3 col = mix(waterBase, waterDeep, clamp(edgeDark * 0.65 + (0.35 - along) * 0.25, 0.0, 1.0));

    // Specular highlight dot on upper-leading side of bulb
    float specDist = length(vec2(along - 0.25, perp + 0.30));
    float spec = smoothstep(0.42, 0.08, specDist);
    col = mix(col, vec3(0.96, 0.99, 1.0), spec * 0.92);

    // Crisp rim sheen
    float rim = smoothstep(-0.22, -0.04, sdf / max(0.0001, r)) * (1.0 - smoothstep(-0.04, 0.02, sdf / max(0.0001, r)));
    col += vec3(0.28, 0.52, 0.68) * rim;

    float a = fill * alphaMul;
    return vec4(col * a, a);
}

void main() {
    float t = clamp(progress, 0.0, 1.0);
    if (t <= 0.001 || t >= 0.999) {
        fragColor = vec4(0.0);
        return;
    }

    float aspect = max(0.5, resolution.x / max(1.0, resolution.y));
    vec2 uv = qt_TexCoord0;
    vec2 pAspect = uv * vec2(aspect, 1.0);

    vec4 accum = vec4(0.0);

    // 1. Fourteen ballistic sweat droplets spewing outward from top & upper corners
    const int COUNT = 14;
    for (int i = 0; i < COUNT; ++i) {
        float fi = float(i);
        float r1 = hash11(fi * 7.13 + 1.1);
        float r2 = hash11(fi * 13.37 + 3.7);
        float r3 = hash11(fi * 23.71 + 5.9);

        float t0 = r1 * 0.16;
        float lt = clamp((t - t0) / max(0.05, 1.0 - t0), 0.0, 1.0);
        if (lt <= 0.001 || lt >= 0.999) continue;

        // Concentrate spawns on left/right corners & top rail of cardBounds
        float sideMode = mod(fi, 3.0);
        vec2 originUv;
        vec2 velAspect;
        if (sideMode < 0.5) {
            // Left top corner burst (sprays up-left)
            originUv = vec2(cardBounds.x + 0.01 + r2 * 0.07, cardBounds.y + r3 * 0.06);
            velAspect = vec2(-0.18 - r1 * 0.18, -0.20 - r2 * 0.18);
        } else if (sideMode < 1.5) {
            // Right top corner burst (sprays up-right)
            originUv = vec2(cardBounds.z - 0.01 - r2 * 0.07, cardBounds.y + r3 * 0.06);
            velAspect = vec2(0.18 + r1 * 0.18, -0.20 - r2 * 0.18);
        } else {
            // Top rail upward pop burst
            originUv = vec2(mix(cardBounds.x + 0.10, cardBounds.z - 0.10, r2), cardBounds.y + 0.005);
            velAspect = vec2((r3 - 0.5) * 0.24, -0.24 - r1 * 0.14);
        }

        vec2 origA = originUv * vec2(aspect, 1.0);
        vec2 gravity = vec2(0.0, 0.44);
        vec2 posA = origA + velAspect * lt + 0.5 * gravity * lt * lt;
        vec2 instantVel = velAspect + gravity * lt;
        vec2 fwd = normalize(instantVel + vec2(0.0001));

        float size = mix(0.012, 0.022, r3);
        float alpha = smoothstep(0.0, 0.10, lt) * (1.0 - smoothstep(0.62, 1.0, lt)) * 0.94;

        vec4 drop = shadeDroplet(pAspect - posA, fwd, size, alpha);
        accum = drop + accum * (1.0 - drop.a);
    }

    // 2. Four nervous sweat beads sliding slowly down outer left & right card walls
    for (int j = 0; j < 4; ++j) {
        float fj = float(j);
        float side = (j < 2) ? cardBounds.x - 0.004 : cardBounds.z + 0.004;
        float startY = mix(cardBounds.y + 0.08, cardBounds.y + 0.28, hash11(fj * 5.2 + 2.0));
        float dripT = clamp((t - 0.08 * mod(fj, 2.0)) / 0.90, 0.0, 1.0);
        if (dripT <= 0.001 || dripT >= 0.999) continue;

        vec2 beadPos = vec2(side, startY + dripT * dripT * 0.26) * vec2(aspect, 1.0);
        float bAlpha = smoothstep(0.0, 0.15, dripT) * (1.0 - smoothstep(0.70, 1.0, dripT)) * 0.88;
        vec4 bead = shadeDroplet(pAspect - beadPos, vec2(0.0, 1.0), 0.011, bAlpha);
        accum = bead + accum * (1.0 - bead.a);
    }

    fragColor = clamp(accum, vec4(0.0), vec4(1.0)) * qt_Opacity;
}
