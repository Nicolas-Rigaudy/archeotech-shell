#version 440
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
    vec4 ink;
    vec4 c1;
    vec4 c2;
    vec4 c3;
    vec4 ask;
};
layout(binding = 1) uniform sampler2D word;
layout(binding = 2) uniform sampler2D soft;
// The name as a landmark: aurora behind it and in it, a lake in front.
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

const float H = 0.665;
vec3 above(vec2 uv) {
    vec2 p = vec2(uv.x * aspect, uv.y);
    vec3 col = mix(skyTop.rgb, skyLow.rgb, smoothstep(0.0, H, uv.y));
    vec2 g = floor(p * 90.0), q = fract(p * 90.0) - 0.5;
    float s = hash(g);
    col = mix(col, c3.rgb, step(0.984, s) * smoothstep(0.16, 0.02, length(q)) * (light > 0.5 ? 0.0 : 0.7) * smoothstep(0.5, 0.1, uv.y));
    float a = curtain(p, 0.60, 0.12, 0.26, 1.7);
    float b = curtain(p, 0.46, 0.14, 0.22, 6.3);
    float c = curtain(p, 0.33, 0.12, 0.18, 11.9);
    float dim = light > 0.5 ? 0.42 : 0.40;
    col = mix(col, c3.rgb, clamp(c * dim, 0.0, 1.0));
    col = mix(col, c2.rgb, clamp(b * dim, 0.0, 1.0));
    col = mix(col, c1.rgb, clamp(a * dim, 0.0, 1.0));

    // Letters: theme gradient, folded like the curtains, brighter toward the foot
    float glow = texture(soft, uv).a, m = texture(word, uv).a;
    float v = clamp((uv.y - 0.22) / (H - 0.22), 0.0, 1.0);
    float fold = fbm(vec2(p.x * 2.2 + t * 0.03, t * 0.02 + 4.0));
    vec3 hue = mix(c3.rgb, c2.rgb, smoothstep(0.05, 0.55, v + (fold - 0.5) * 0.7));
    hue = mix(hue, c1.rgb, smoothstep(0.55, 1.0, v + (fold - 0.5) * 0.7));
    float rays = 0.72 + 0.45 * fbm(vec2(p.x * 26.0 + t * 0.06, v * 1.3));
    col = mix(col, hue, glow * (light > 0.5 ? 0.30 : 0.38));
    vec3 fill = light > 0.5 ? mix(ink.rgb, hue, clamp(rays, 0.0, 1.0)) : mix(skyTop.rgb, hue, clamp(rays, 0.0, 1.0));
    col = mix(col, fill, m);

    // Far shore, in front of the letters' feet
    float ridge = H - 0.020 - 0.050 * (fbm(vec2(p.x * 2.6 + 3.0, 2.0)) - 0.35);
    float mist = smoothstep(ridge - 0.10, ridge, uv.y);
    col = mix(col, light > 0.5 ? skyTop.rgb : c1.rgb, mist * (light > 0.5 ? 0.35 : 0.10));
    col = mix(col, ink.rgb, smoothstep(-0.001, 0.001, uv.y - ridge));
    return col;
}
void main() {
    vec2 uv = qt_TexCoord0;
    vec3 col;
    if (uv.y < H) col = above(uv);
    else {
        float d = (uv.y - H) / (1.0 - H);
        float z = 1.0 / (d + 0.06);
        float rip = noise(vec2(uv.x * aspect * 5.0, z * 7.0 + t * 0.25)) - 0.5;
        float rip2 = noise(vec2(uv.x * aspect * 22.0, z * 14.0 - t * 0.35)) - 0.5;
        vec2 ruv = vec2(uv.x + (rip * 0.030 + rip2 * 0.010) * (0.15 + d), H - (uv.y - H) * 1.25 + (rip * 0.05 + rip2 * 0.02) * d);
        col = above(clamp(ruv, 0.0, 1.0));
        col = mix(col, light > 0.5 ? skyLow.rgb : ink.rgb, 0.22 + 0.62 * smoothstep(0.0, 0.75, d));
    }
    // One light on the shore per job, the last one is the question
    for (int i = 0; i < 4; i++) {
        float x = 0.14 + 0.24 * float(i);
        vec3 hc = i == 0 ? c3.rgb : i == 1 ? c2.rgb : i == 2 ? c1.rgb : ask.rgb;
        vec2 e = vec2((uv.x - x) * aspect, uv.y - H);
        float pulse = 0.85 + 0.15 * sin(t * 0.7 + float(i) * 1.9);
        float l = length(e);
        col = mix(col, hc, clamp(exp(-l * 38.0) * 0.8 * pulse, 0.0, 1.0));
        col = mix(col, light > 0.5 ? hc : mix(hc, vec3(1.0), 0.55), smoothstep(0.0085, 0.0060, l));
        if (e.y > 0.0) {
            float d = e.y;
            float wob = (noise(vec2(d * 90.0 - t * 0.8, float(i) * 7.0)) - 0.5) * 0.030 * smoothstep(0.0, 0.1, d);
            float w = 0.005 + d * 0.085;
            float br = 0.45 + 0.55 * smoothstep(0.35, 0.65, noise(vec2(e.x * 24.0, d * 170.0 - t * 1.0)));
            col = mix(col, hc, clamp(exp(-pow((e.x + wob) / w, 2.0)) * br * smoothstep(0.17, 0.02, d) * smoothstep(0.004, 0.012, d) * 0.95, 0.0, 1.0));
        }
    }
    col += (hash(uv * 913.0 + fract(t)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
