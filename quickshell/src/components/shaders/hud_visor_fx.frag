#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    float shockwaveProgress; // 0..1 circular chromatic shockwave ring
    float scanProgress;      // 0..1 horizontal HUD scanline sweep
    float launchProgress;    // 0..1 payload trajectory beam + target lock
    vec2 originUv;           // focal point for shockwave & ignition ping
    vec2 launchFromUv;       // selected row focal point
    vec2 launchToUv;         // workspace blade / 090deg target point
    vec4 accentColor;
    vec4 secondaryColor;
};

float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(0.00001, dot(ba, ba)), 0.0, 1.0);
    return length(pa - ba * h);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = resolution.x / max(1.0, resolution.y);
    vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);
    vec2 o = vec2((originUv.x - 0.5) * aspect, originUv.y - 0.5);

    vec3 col = vec3(0.0);
    float alpha = 0.0;

    // 1. Vector Ignition & Circular Chromatic Shockwave Ring
    float sp = clamp(shockwaveProgress, 0.0, 1.0);
    if (sp > 0.001 && sp < 0.999) {
        float dist = length(p - o);
        float radius = mix(0.015, 0.85, pow(sp, 0.72));
        float env = sin(sp * 3.14159);
        float split = 0.010 * (1.0 - sp * 0.45);
        float width = 0.0085 + 0.007 * (1.0 - sp);

        float ringC = exp(-pow((dist - radius) / width, 2.0));
        float ringR = exp(-pow((dist - (radius + split)) / (width * 0.85), 2.0));
        float ringB = exp(-pow((dist - (radius - split)) / (width * 0.85), 2.0));

        vec3 ringCol = accentColor.rgb * ringC * 1.15
                     + vec3(1.0, 0.65, 0.25) * ringR * 0.55
                     + secondaryColor.rgb * ringB * 0.65
                     + vec3(1.0) * pow(ringC, 3.0) * 0.55;
        float ringAlpha = clamp(max(ringC, max(ringR, ringB)) * env * 0.92, 0.0, 1.0);
        col += ringCol * ringAlpha;
        alpha = max(alpha, ringAlpha);

        // Brief (+) reticle ping at center during first 38% of ignition
        if (sp < 0.38) {
            float pingEnv = 1.0 - sp / 0.38;
            vec2 d = abs(p - o);
            float crossX = step(d.x, 0.022) * smoothstep(0.003, 0.0006, d.y);
            float crossY = step(d.y, 0.022) * smoothstep(0.003, 0.0006, d.x);
            float pingDot = smoothstep(0.008, 0.002, dist);
            float pMask = clamp(max(max(crossX, crossY), pingDot) * pingEnv, 0.0, 1.0);
            col += mix(accentColor.rgb, vec3(1.0), 0.55) * pMask * 0.95;
            alpha = max(alpha, pMask * 0.95);
        }
    }

    // 2. Horizontal HUD Telemetry Scanline Sweep
    float sc = clamp(scanProgress, 0.0, 1.0);
    if (sc > 0.001 && sc < 0.999) {
        float scanY = mix(0.28, 0.86, sc);
        float scEnv = sin(sc * 3.14159);
        float xFade = smoothstep(0.95, 0.25, abs(uv.x - 0.5) * 2.0);
        float lineDist = abs(uv.y - scanY);
        float beam = exp(-pow(lineDist / 0.0035, 2.0)) * xFade * scEnv;
        float wake = smoothstep(0.045, 0.0, uv.y - scanY) * step(scanY - 0.045, uv.y) * step(uv.y, scanY) * 0.22 * xFade * scEnv;
        float scMask = clamp(beam + wake, 0.0, 1.0);
        col += mix(accentColor.rgb, vec3(1.0), beam * 0.6) * scMask;
        alpha = max(alpha, scMask * 0.82);
    }

    // 3. Afterburner Payload Trajectory Stream & Target Lock Ping
    float lp = clamp(launchProgress, 0.0, 1.0);
    if (lp > 0.001 && lp < 0.999) {
        vec2 a = vec2((launchFromUv.x - 0.5) * aspect, launchFromUv.y - 0.5);
        vec2 b = vec2((launchToUv.x - 0.5) * aspect, launchToUv.y - 0.5);
        float headT = clamp(lp * 1.35, 0.0, 1.0);
        float tailT = clamp((lp - 0.25) * 1.35, 0.0, 1.0);
        vec2 curHead = mix(a, b, headT);
        vec2 curTail = mix(a, b, tailT);

        float segD = sdSegment(p, curTail, curHead);
        float headD = length(p - curHead);
        float beam = exp(-pow(segD / 0.0045, 2.0)) * (1.0 - smoothstep(0.75, 1.0, lp));
        float tipGlow = exp(-pow(headD / 0.015, 2.0)) * (1.0 - smoothstep(0.80, 1.0, lp));

        // Destination lock-on ping ring when beam hits target (lp >= 0.48)
        float lockGlow = 0.0;
        if (lp >= 0.45) {
            float lt = (lp - 0.45) / 0.55;
            float tgtDist = length(p - b);
            float lr = mix(0.012, 0.075, lt);
            lockGlow = exp(-pow((tgtDist - lr) / 0.004, 2.0)) * sin(lt * 3.14159);
        }

        vec3 pCol = mix(accentColor.rgb, vec3(1.0), 0.45) * (beam * 0.95 + tipGlow * 1.2)
                  + mix(secondaryColor.rgb, accentColor.rgb, 0.5) * lockGlow;
        float pAlpha = clamp(max(beam, max(tipGlow, lockGlow)), 0.0, 1.0);
        col += pCol * pAlpha;
        alpha = max(alpha, pAlpha);
    }

    fragColor = vec4(clamp(col, 0.0, 1.0), clamp(alpha, 0.0, 1.0)) * qt_Opacity;
}
