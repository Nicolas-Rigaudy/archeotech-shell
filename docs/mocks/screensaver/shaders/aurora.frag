#version 440
// Theme-aware aurora: three slow curtains over a night (or morning) sky.
// Every colour is a uniform fed from the shell's Appearance tokens.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    float aspect;
    float light;
    vec4 skyTop;
    vec4 skyLow;
    vec4 ridge;
    vec4 c1;
    vec4 c2;
    vec4 c3;
};

// No sin(): its rounding differs between neighbouring cells and draws seams.
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
               mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + 17.0; a *= 0.5; }
    return v;
}
// Intensity of one curtain: sharp lower hem, long fade upward, fine vertical rays.
float curtain(vec2 p, float hem, float amp, float height, float seed) {
    float x = p.x * 1.1 + seed;
    float y0 = hem + amp * (fbm(vec2(x * 0.9 + t * 0.020, t * 0.015 + seed)) - 0.5) * 2.0;
    float d = y0 - p.y;                                  // up is positive
    float body = smoothstep(-0.018, 0.03, d) * exp(-max(d, 0.0) / height);
    float rays = 0.55 + 0.45 * fbm(vec2(x * 11.0 + t * 0.05, d * 1.2 + seed));
    float drift = smoothstep(0.18, 0.72, fbm(vec2(x * 0.8 - t * 0.03, seed * 3.0)));
    return body * rays * drift;
}
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 p = vec2(uv.x * aspect, uv.y);
    vec3 col = mix(skyTop.rgb, skyLow.rgb, smoothstep(0.0, 0.85, uv.y));

    float r1 = 0.83 + 0.10 * (fbm(vec2(p.x * 1.6 + 3.0, 2.0)) - 0.5);
    vec2 g = floor(p * 90.0), q = fract(p * 90.0) - 0.5;
    float h = hash(g);
    float tw = 0.65 + 0.35 * sin(t * 0.5 + h * 80.0);
    float star = step(0.982, h) * smoothstep(0.16, 0.02, length(q)) * tw * (1.0 - uv.y) * step(uv.y, r1);
    col = mix(col, c3.rgb, star * (light > 0.5 ? 0.0 : 0.75));

    float a = curtain(p, 0.66, 0.16, 0.30, 1.7);
    float b = curtain(p, 0.55, 0.20, 0.24, 6.3);
    float c = curtain(p, 0.44, 0.17, 0.20, 11.9);
    float k = light > 0.5 ? 0.85 : 0.95;
    col = mix(col, c3.rgb, clamp(c * k, 0.0, 1.0));
    col = mix(col, c2.rgb, clamp(b * k, 0.0, 1.0));
    col = mix(col, c1.rgb, clamp(a * k, 0.0, 1.0));

    float r2 = 0.90 + 0.10 * (fbm(vec2(p.x * 2.3 + 9.0, 5.0)) - 0.5);
    col = mix(col, mix(ridge.rgb, col, 0.45), smoothstep(-0.0015, 0.0015, uv.y - r1));
    col = mix(col, ridge.rgb, smoothstep(-0.0015, 0.0015, uv.y - r2));

    col += (hash(uv * 913.0 + fract(t)) - 0.5) / 255.0;  // dither: no banding
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
