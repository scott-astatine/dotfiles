#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cornerRadius;
    float borderWidth;
    float dimAmount;
    float haloOpacity;
    float sweepProgress;
    float reflOpacity;
    float reflGap;
    float reflHeight;
    float hasTexture;
    float pad;
    vec2 quadSize;
    vec2 cardSize;
    vec2 texSize;
    vec4 borderColor;
    vec4 glowColorA;
    vec4 glowColorB;
    vec4 glowColorC;
    vec4 glintColor;
    vec4 fallbackBg;
};

layout(binding = 1) uniform sampler2D source;

// Signed distance to a rounded rectangle centered at origin
float sdRoundedBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Compute PreserveAspectCrop UV inside [0, 1]^2
vec2 coverUV(vec2 uv, vec2 dstSize, vec2 srcSize) {
    float dstAspect = dstSize.x / max(1.0, dstSize.y);
    float srcAspect = srcSize.x / max(1.0, srcSize.y);
    vec2 scale = vec2(1.0);
    if (srcAspect > dstAspect) {
        scale.x = dstAspect / srcAspect;
    } else {
        scale.y = srcAspect / dstAspect;
    }
    return (uv - 0.5) * scale + 0.5;
}

// Horizontal 3-stop dual-neon gradient matching the original halo
vec3 haloGradient(float t) {
    float u = clamp(t, 0.0, 1.0);
    if (u < 0.5) {
        return mix(glowColorA.rgb, glowColorB.rgb, u * 2.0);
    }
    return mix(glowColorB.rgb, glowColorC.rgb, (u - 0.5) * 2.0);
}

void main() {
    vec2 p = qt_TexCoord0 * quadSize;
    vec2 cMin = vec2(pad, pad);
    vec2 cMax = cMin + cardSize;
    vec2 cCenter = cMin + cardSize * 0.5;
    vec2 halfSize = cardSize * 0.5;
    float r = min(cornerRadius, min(halfSize.x, halfSize.y));

    float d = sdRoundedBox(p - cCenter, halfSize, r);

    vec3 outRgb = vec3(0.0);
    float outAlpha = 0.0;

    // 1. Analytical soft dual-neon halo behind & around the card (replaces MultiEffect blurMax: 48)
    if (haloOpacity > 0.002 && d > -1.0) {
        float distOut = max(0.0, d);
        float halo = exp(-distOut * 0.068) * 0.62 + exp(-distOut * 0.19) * 0.38;
        // Fade cleanly to 0 before reaching quad padding edge
        float edgeFade = smoothstep(pad, pad * 0.15, distOut);
        float ha = clamp(halo * edgeFade * haloOpacity * 0.72, 0.0, 1.0);
        vec3 hc = haloGradient((p.x - cMin.x) / max(1.0, cardSize.x));
        // Over-blend halo underneath
        outRgb = hc * ha;
        outAlpha = ha;
    }

    // 2. Glossy flipped floor reflection directly from the same texture (replaces ShaderEffectSource + OpacityMask)
    if (reflOpacity > 0.002 && hasTexture > 0.5 && reflHeight > 1.0) {
        vec2 rCenter = vec2(cCenter.x, cMax.y + reflGap + reflHeight * 0.5);
        vec2 rHalf = vec2(halfSize.x, reflHeight * 0.5);
        float rRad = min(14.0, rHalf.y);
        float dRefl = sdRoundedBox(p - rCenter, rHalf, rRad);
        if (dRefl < 1.0) {
            float ry = clamp((p.y - (cMax.y + reflGap)) / reflHeight, 0.0, 1.0);
            float rx = clamp((p.x - cMin.x) / max(1.0, cardSize.x), 0.0, 1.0);
            // Sample bottom 28% of the card flipped vertically
            vec2 cardUvRefl = vec2(rx, 1.0 - ry * 0.28);
            vec2 srcUvRefl = coverUV(cardUvRefl, cardSize, texSize);
            vec3 reflCol = texture(source, srcUvRefl).rgb;
            // Match depth dimming on side cards
            reflCol = mix(reflCol, vec3(0.0), clamp(dimAmount, 0.0, 1.0));
            // Vertical gradient fade mimicking original OpacityMask gradient
            float vFade = mix(0.66, 0.0, smoothstep(0.0, 1.0, ry));
            vFade *= (1.0 - ry * 0.35);
            float maskRefl = smoothstep(1.0, -0.5, dRefl);
            float ra = clamp(vFade * maskRefl * reflOpacity, 0.0, 1.0);
            // Premultiplied alpha compositing over halo
            outRgb = reflCol * ra + outRgb * (1.0 - ra);
            outAlpha = ra + outAlpha * (1.0 - ra);
        }
    }

    // 3. Main rounded card surface (PreserveAspectCrop + dim + diagonal glint + crisp SDF border)
    if (d < 1.0) {
        vec2 cardUv = clamp((p - cMin) / max(vec2(1.0), cardSize), 0.0, 1.0);
        vec3 rgb;
        if (hasTexture > 0.5) {
            vec2 srcUv = coverUV(cardUv, cardSize, texSize);
            rgb = texture(source, srcUv).rgb;
        } else {
            rgb = fallbackBg.rgb;
        }

        // Depth shading overlay on angled side/outer cards
        rgb = mix(rgb, vec3(0.0), clamp(dimAmount, 0.0, 1.0));

        // Diagonal cyber glint sweep across newly settled center card
        float sp = sweepProgress;
        if (sp > 0.001 && sp < 0.99) {
            float diagPos = (cardUv.x - 0.16) + (cardUv.y - 0.5) * 0.38;
            float bandCenter = mix(-0.32, 1.24, sp);
            float band = exp(-pow((diagPos - bandCenter) / 0.11, 2.0));
            float ga = band * (1.0 - sp) * 0.44 * glintColor.a;
            rgb = mix(rgb, glintColor.rgb, clamp(ga, 0.0, 0.85));
        }

        // Crisp anti-aliased SDF border stroke
        float innerMask = smoothstep(-borderWidth + 0.6, -borderWidth - 0.6, d);
        float borderMix = 1.0 - innerMask;
        rgb = mix(rgb, borderColor.rgb, borderMix * borderColor.a);

        float cardAlpha = smoothstep(1.0, -0.5, d);
        // Premultiplied composite over halo
        outRgb = rgb * cardAlpha + outRgb * (1.0 - cardAlpha);
        outAlpha = cardAlpha + outAlpha * (1.0 - cardAlpha);
    }

    fragColor = vec4(outRgb, outAlpha) * qt_Opacity;
}
