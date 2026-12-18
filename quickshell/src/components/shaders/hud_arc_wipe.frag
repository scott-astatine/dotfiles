#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float unfurlProgress; // 0..1 sweeps outward from center 090 deg
    vec4 accentColor;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 uv = qt_TexCoord0;
    vec4 tex = texture(source, uv);
    float u = clamp(unfurlProgress, 0.0, 1.0);

    if (u >= 0.999) {
        fragColor = tex * qt_Opacity;
        return;
    }
    if (u <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    // Symmetrical sweep outward from center (uv.x = 0.5)
    float dist = abs(uv.x - 0.5) * 2.0;
    float edge = u * 1.08;
    float mask = smoothstep(edge, edge - 0.09, dist);
    float leadGlow = exp(-pow((dist - (edge - 0.02)) / 0.028, 2.0)) * sin(u * 3.14159);

    vec3 outRgb = tex.rgb * mask + accentColor.rgb * tex.a * leadGlow * 0.75;
    float outAlpha = clamp(tex.a * mask, 0.0, 1.0);

    fragColor = vec4(outRgb, outAlpha) * qt_Opacity;
}
