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
// A heraldic crow. p is centred, y up, one unit is the screen height.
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

const float PI = 3.14159265;
vec3 span(float k) { return k < 0.5 ? mix(c3.rgb, c2.rgb, k * 2.0) : mix(c2.rgb, c1.rgb, k * 2.0 - 1.0); }

// Paint one feather over col: shadow on what lies under it, then vane, barbs, shaft, lit edge.
void feather(inout vec3 col, vec2 p, vec2 root, float ang, float len, float wid, float bend, float k, float lit) {
    vec2 dir = vec2(cos(ang), sin(ang));
    vec2 d = p - root;
    float a = dot(d, dir), u = a / len;
    if (u < -0.1 || u > 1.15) return;
    float b = dot(d, vec2(-dir.y, dir.x)) + bend * u * u * len;
    float w = wid * sqrt(clamp(u * 5.0, 0.0, 1.0)) * sqrt(max(0.0, 1.0 - pow(clamp(u, 0.0, 1.0), 4.0)));
    float e = abs(b) - w;
    float inside = smoothstep(0.0009, -0.0009, e) * step(0.0, u) * step(u, 1.0);
    float shade = smoothstep(0.016, 0.0, e) * smoothstep(-0.02, 0.1, u) * smoothstep(1.08, 0.95, u);
    col = mix(col, ink.rgb, shade * (light > 0.5 ? 0.16 : 0.55));
    vec3 hue = span(k);
    float body = light > 0.5 ? mix(0.55, 0.95, u) : mix(0.10, 0.62, u * u) + lit * 0.30 * smoothstep(0.1, 1.0, u);
    vec3 f = mix(light > 0.5 ? mix(ink.rgb, hue, 0.35) : ink.rgb, hue, clamp(body, 0.0, 1.0));
    float barb = 0.5 + 0.5 * sin((a - abs(b) * 1.5) * 620.0);
    f = mix(f, ink.rgb, barb * (light > 0.5 ? 0.10 : 0.16));
    f *= b > 0.0 ? 1.0 : 0.84;
    float rim = smoothstep(-0.0035, -0.0008, e) * smoothstep(0.05, 0.35, u);
    f = mix(f, light > 0.5 ? skyTop.rgb : hue, rim * (light > 0.5 ? 0.55 : 0.85));
    f = mix(f, light > 0.5 ? skyTop.rgb : hue, smoothstep(0.0016, 0.0004, abs(b)) * 0.55 * (1.0 - u));
    col = mix(col, f, inside);
}
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
float ell(vec2 p, vec2 r) { float k = length(p / r); return (k - 1.0) * min(r.x, r.y); }

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 p = vec2((uv.x - 0.5) * aspect, 0.5 - uv.y) * 1.13 - vec2(0.0, 0.055);
    vec3 col = mix(skyTop.rgb, skyLow.rgb, smoothstep(0.0, 1.0, uv.y));

    // Light behind the bird: soft rays from the breast, theme-coloured.
    vec2 o = p - vec2(0.0, 0.12);
    float r = length(o); vec2 n = o / max(r, 0.001);
    float rays = fbm(n * 5.0 + vec2(t * 0.02, 3.0)) * 0.7 + fbm(n * 16.0 - t * 0.015) * 0.3;
    float halo = exp(-r * 1.9) * (0.45 + 0.9 * rays);
    col = mix(col, span(clamp(r * 1.25, 0.0, 1.0)), clamp(halo * (light > 0.5 ? 0.55 : 0.60), 0.0, 1.0));

    float beat = sin(t * 0.35) * 0.035;
    vec2 q = vec2(abs(p.x), p.y);
    float side = p.x < 0.0 ? 0.0 : 1.0;

    // Tail
    for (int i = 0; i < 5; i++) {
        float k = max(1e-4, 1.0 - float(i) / 4.0);
        feather(col, q, vec2(0.012, -0.045), -PI * 0.5 + k * 0.46, 0.235 - k * 0.03, 0.021, 0.0, 0.25 + 0.3 * k, 0.4);
    }
    // Primaries, tip feather first so the inner ones lie on top
    vec2 sh = vec2(0.045, 0.13), wr = vec2(0.335, 0.262 + beat);
    for (int i = 0; i < 10; i++) {
        float k = max(1e-4, 1.0 - float(i) / 9.0);
        float wave = 0.5 + 0.5 * sin(t * 0.6 - k * 3.0 + side * 1.7);
        feather(col, q, wr + vec2(0.055 * k, 0.012 * k), mix(-1.42, 0.40, pow(k, 0.9)) + beat * (1.0 + k),
                mix(0.33, 0.455, sin(k * 2.2)), 0.0235, mix(0.05, 0.14, k), 0.55 + 0.45 * k, wave);
    }
    // Secondaries along the arm
    for (int i = 0; i < 10; i++) {
        float k = max(1e-4, 1.0 - float(i) / 9.0);
        float wave = 0.5 + 0.5 * sin(t * 0.6 + 1.0 - k * 2.0 + side * 1.7);
        feather(col, q, mix(sh, wr, k) - vec2(0.0, 0.01), mix(-1.62, -1.40, k), mix(0.20, 0.32, k), 0.0225, 0.05, 0.12 + 0.43 * k, wave * 0.8);
    }
    // Breast: broad at the shoulders, narrow at the tail; the coverts overlap its sides
    vec3 edge = light > 0.5 ? skyTop.rgb : c3.rgb;
    float ty = clamp((0.20 - p.y) / 0.32, 0.0, 1.0);
    float bd = ell(p - vec2(0.0, 0.055), vec2(mix(0.098, 0.046, ty * ty), 0.165)) * 0.8;
    col = mix(col, ink.rgb, smoothstep(0.022, 0.0, bd) * (light > 0.5 ? 0.2 : 0.6));
    vec2 g = p * vec2(46.0, 40.0); float row = floor(g.y); g.x += 0.5 * mod(row, 2.0);
    vec2 gf = fract(g) - vec2(0.5, 1.0);
    float sl = length(gf * vec2(1.0, 0.92));
    float scal = smoothstep(0.09, 0.0, abs(sl - 0.70)) * step(sl, 0.74);
    float bodyLit = smoothstep(0.22, -0.10, p.y);
    vec3 bc = mix(ink.rgb, c3.rgb, light > 0.5 ? 0.30 + 0.35 * bodyLit : 0.06 + 0.26 * bodyLit);
    bc = mix(bc, edge, scal * 0.45 * smoothstep(0.23, 0.10, p.y));
    bc = mix(bc, edge, smoothstep(-0.0045, -0.0008, bd) * 0.7);
    col = mix(col, bc, smoothstep(0.0009, -0.0009, bd));

    // Two rows of coverts
    for (int i = 0; i < 13; i++) {
        float k = max(1e-4, 1.0 - float(i) / 12.0);
        vec2 rt = k > 0.72 ? mix(wr, wr + vec2(0.07, 0.02), (k - 0.72) / 0.28) : mix(sh, wr, k / 0.72);
        feather(col, q, rt, mix(-1.66, -0.35, pow(k, 2.2)), mix(0.115, 0.19, k), 0.0185, 0.06, 0.08 + 0.55 * k, 0.45);
    }
    for (int i = 0; i < 15; i++) {
        float k = max(1e-4, 1.0 - float(i) / 14.0);
        vec2 rt = k > 0.75 ? mix(wr, wr + vec2(0.06, 0.022), (k - 0.75) / 0.25) : mix(sh, wr, k / 0.75);
        feather(col, q, rt + vec2(0.0, 0.012), mix(-1.7, -0.15, pow(k, 2.4)), mix(0.06, 0.10, k), 0.0145, 0.05, 0.02 + 0.45 * k, 0.15);
    }

    // Head: flat crown, heavy bill, turned to the right; throat hackles over its base
    vec2 hc = vec2(0.004, 0.268);
    float hd = smin(ell(p - hc, vec2(0.056, 0.042)), ell(p - vec2(-0.004, 0.222), vec2(0.050, 0.050)), 0.05);
    vec2 bk = p - (hc + vec2(0.036, -0.002));
    float bu = clamp(bk.x / 0.108, 0.0, 1.0);
    float mid = -0.030 * bu * bu * bu;
    float bw = 0.030 * sqrt(max(0.0, 1.0 - bu * bu)) * mix(1.0, 0.72, bu);
    float beak = max(abs(bk.y - mid) - bw, max(-bk.x, bk.x - 0.108)) * 0.8;
    float all = smin(hd, beak, 0.016);
    col = mix(col, ink.rgb, smoothstep(0.020, 0.0, all) * (light > 0.5 ? 0.2 : 0.6));
    vec3 hcol = mix(ink.rgb, c3.rgb, light > 0.5 ? 0.22 : 0.10);
    hcol = mix(hcol, edge, smoothstep(-0.0045, -0.0008, all) * 0.85);
    hcol = mix(hcol, edge, smoothstep(0.0013, 0.0003, abs(bk.y - mid + 0.004)) * step(-0.004, bk.x) * 0.8);
    float eye = length(p - (hc + vec2(0.020, 0.012)));
    hcol = mix(hcol, ask.rgb, smoothstep(0.0098, 0.0084, eye));
    hcol = mix(hcol, ink.rgb, smoothstep(0.0050, 0.0040, eye));
    col = mix(col, hcol, smoothstep(0.0009, -0.0009, all));
    for (int i = 0; i < 6; i++) {
        float k = max(1e-4, 1.0 - float(i) / 5.0);
        feather(col, q, vec2(0.040 * k, 0.225), -PI * 0.5 + 0.50 * k, 0.105 - 0.022 * k, 0.0125, 0.0, 0.05, 0.1);
    }

    col += (hash(uv * 913.0 + fract(t)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
