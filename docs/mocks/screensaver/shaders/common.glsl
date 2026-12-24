#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;
    float aspect;
    float style;     // 0 gundam, 1 cyberpunk, 2 modern
    float kind;      // field.frag: 0 orbit, 1 radar, 2 name, 3 link
    vec4 skyTop;
    vec4 skyLow;
    vec4 ink;
    vec4 c1;
    vec4 c2;
    vec4 c3;
    vec4 ask;
    vec4 fg;
    vec4 zero;       // centre x, y and radius of the eclipse in the name
};
// Shared by every scene; build.sh puts it in front of each .frag.
// p is centred, y up, one unit is the screen height.
#define GUNDAM (style < 0.5)
#define CYBER (style > 0.5 && style < 1.5)
#define MODERN (style > 1.5)
const float PI = 3.14159265;
const float PX = 1.0 / 1200.0;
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


float box(vec2 p, vec2 b) { vec2 d = abs(p) - b; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
float ln(float d, float w) { return smoothstep(w + 0.6 * PX, w - 0.6 * PX, abs(d)); }
vec2 rot(vec2 v, float a) { return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)); }
float adiff(float a, float b) { return abs(mod(a - b + PI, 2.0 * PI) - PI); }

// Canvas: blueprint grid, scanlines, or dot grid.
vec3 ground(vec2 p) {
    vec3 col = mix(skyTop.rgb, skyLow.rgb, smoothstep(0.95, 0.1, length(p * vec2(0.8, 1.0))));
    if (GUNDAM) {
        vec2 g = abs(fract(p / (40.0 * PX) + 0.5) - 0.5) * 40.0 * PX, G = abs(fract(p / (200.0 * PX) + 0.5) - 0.5) * 200.0 * PX;
        col = mix(col, fg.rgb, 0.030 * max(ln(g.x, 0.5 * PX), ln(g.y, 0.5 * PX)) + 0.045 * max(ln(G.x, 0.5 * PX), ln(G.y, 0.5 * PX)));
    } else if (CYBER) {
        vec2 g = abs(fract(p / (60.0 * PX) + 0.5) - 0.5) * 60.0 * PX;
        col = mix(col, c1.rgb, 0.05 * max(ln(g.x, 0.5 * PX), ln(g.y, 0.5 * PX)));
        col = mix(col, c1.rgb, 0.05 * step(fract(p.y / (4.0 * PX)), 0.34));
    } else {
        vec2 g = (fract(p / (24.0 * PX)) - 0.5) * 24.0 * PX;
        col = mix(col, c2.rgb, 0.22 * smoothstep(1.9 * PX, 1.0 * PX, length(g)));
    }
    return col;
}
// One cell of a bot or planet: a dash (mecha, cyber) or a round dot (modern) as large as its light.
float cell(vec2 f, float l) {
    if (MODERN) return smoothstep(0.52 * sqrt(l) + 0.07, 0.52 * sqrt(l) - 0.07, length(f)) * step(0.01, l);
    return step(abs(f.y), 0.27) * step(abs(f.x), 0.12 + 0.38 * l) * step(0.03, l);
}
// Corona of an eclipse of radius R at p. Four bundles leave the rim towards the four names.
float bundle(float a, float at, float h) { return exp(-pow(adiff(a, at) / 0.19, 2.0)) * smoothstep(0.24, 0.0, h); }
void coronaAt(vec2 p, float R, float reach, out float k, out vec3 hue) {
    float r = length(p); vec2 n = p / max(r, 1e-3);
    float h = max(r - R, 0.0) / reach, tw = GUNDAM ? 0.0 : h * 0.9;
    vec2 m = rot(n, tw); float ma = atan(m.y, m.x);
    float petals = fbm(m * 1.7 + vec2(4.0, t * 0.012));
    float stream = fbm(m * 7.0 + vec2(h * 1.2 - t * 0.03, 9.0));
    float hair = pow(noise(m * 46.0 + vec2(0.0, h * 2.0 - t * 0.05)), 2.0);
    float fall = exp(-h * mix(9.0, 2.2, smoothstep(0.32, 0.66, petals)));
    k = clamp(fall * (0.30 + 0.75 * stream + 0.50 * hair * smoothstep(0.0, 0.05, h)), 0.0, 1.0);
    float hk = smoothstep(0.30, 0.70, fbm(m * 1.3 + vec2(11.0, -t * 0.01)));
    hue = mix(mix(c3.rgb, c2.rgb, smoothstep(0.0, 0.55, hk)), c1.rgb, smoothstep(0.55, 1.0, hk));
    float tex = 0.35 + 0.9 * smoothstep(0.25, 0.8, noise(m * 34.0 + vec2(5.0, h * 1.5 - t * 0.05)));
    float j = (bundle(ma, 2.58, h) + bundle(ma, 0.56, h) + bundle(ma, -2.58, h)) * tex, q = bundle(ma, -0.56, h) * tex;
    hue = mix(hue, GUNDAM ? c3.rgb : c1.rgb, clamp(j, 0.0, 1.0)); hue = mix(hue, ask.rgb, clamp(q * 1.6, 0.0, 1.0));
    k = clamp(k + 0.7 * j + 1.0 * q, 0.0, 1.0);
}
vec3 eclipse(vec3 col, vec2 p, float R, float reach, float mask) {
    float r = length(p), ang = atan(p.y, p.x), k; vec3 hue;
    if (GUNDAM) {
        // Radar line art: short radial strokes, no glow.
        float N = 288.0, id = floor((ang + PI) / (2.0 * PI) * N), ac = (id + 0.5) / N * 2.0 * PI - PI;
        float seg = 0.021, s = floor((r - R - 0.030) / seg), sf = fract((r - R - 0.030) / seg);
        float rc = R + 0.030 + (s + 0.5) * seg;
        coronaAt(vec2(cos(ac), sin(ac)) * rc, R, reach, k, hue);
        float off = abs(adiff(ang, ac)) * r, on = step(0.0, s) * smoothstep(0.10, 0.34, k) * mask;
        col = mix(col, hue, on * smoothstep(1.0 * PX + 1.1 * PX * k + 0.6 * PX, 1.0 * PX + 1.1 * PX * k - 0.6 * PX, off) * step(sf, 0.42 + 0.5 * k) * (0.35 + 0.65 * k));
        // Rim plates and tick ring
        float plate = step(0.035, abs(fract((ang + PI) / (2.0 * PI) * 24.0) - 0.5)) ;
        col = mix(col, fg.rgb, plate * smoothstep(0.6 * PX, -0.6 * PX, abs(r - R - 0.010) - 0.0065) * (adiff(ang, -0.56) < 0.26 ? 0.0 : 0.92));
        col = mix(col, ask.rgb, plate * smoothstep(0.6 * PX, -0.6 * PX, abs(r - R - 0.010) - 0.0065) * (adiff(ang, -0.56) < 0.26 ? 1.0 : 0.0));
        float tk = abs(fract((ang + PI) / (2.0 * PI) * 120.0) - 0.5) / 120.0 * 2.0 * PI * r;
        col = mix(col, fg.rgb, 0.55 * smoothstep(1.4 * PX, 0.4 * PX, tk) * step(R - 0.022, r) * step(r, R - 0.010));
    } else {
        vec2 q = p, f = vec2(0.0); float c = 9.0 * PX;
        if (MODERN) { q = (floor(p / c) + 0.5) * c; f = p / c - floor(p / c) - 0.5; }
        else { float b = floor(p.y * 26.0); if (hash(vec2(b, floor(t * 0.5))) > 0.80) q.x += (hash(vec2(b, 7.0)) - 0.5) * 0.07; }
        coronaAt(q, R, reach, k, hue); k *= mask;
        if (MODERN) col = mix(col, hue, cell(f, clamp(k * 1.15, 0.0, 1.0)) * (0.45 + 0.55 * k) * step(R + 0.006, r));
        else col = mix(col, mix(hue, vec3(1.0), 0.25 * k), k * (0.35 + 0.65 * step(fract(p.y / (5.0 * PX)), 0.6)));
        float h = max(r - R, 0.0);
        vec3 rim = mix(c1.rgb, c3.rgb, 0.5 - 0.5 * p.x / max(r, 1e-3)); rim = mix(rim, ask.rgb, smoothstep(0.34, 0.12, adiff(ang, -0.56)));
        if (CYBER) { col = mix(col, rim, exp(-h * 60.0) * 0.8 * mask); col = mix(col, mix(rim, vec3(1.0), 0.4), ln(r - R, 2.5 * PX));
                     col = mix(col, rim, 0.8 * ln(r - R + 0.018, 1.0 * PX) * step(0.12, abs(fract(ang * 6.0 / PI) - 0.5))); }
        else col = mix(col, rim, ln(r - R, 4.0 * PX));
    }
    float ir = GUNDAM ? R - 0.0 : CYBER ? R - 0.020 : R - 0.004;
    if (GUNDAM) return r < R - 0.024 ? mix(ink.rgb, col, 0.0) : col;
    return mix(col, ink.rgb, smoothstep(PX, -PX, r - ir));
}
