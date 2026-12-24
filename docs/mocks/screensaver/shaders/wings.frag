// The crow, wings across the screen: armour blades, neon wire, or dot matrix.
vec3 span(float k) { return k < 0.5 ? mix(c3.rgb, c2.rgb, k * 2.0) : mix(c2.rgb, c1.rgb, k * 2.0 - 1.0); }

vec3 accent() { return c3.rgb; }
// Paint one feather over col: shadow on what lies under it, then vane, barbs, shaft, lit edge.
void feather(inout vec3 col, vec2 p, vec2 root, float ang, float len, float wid, float bend, float k, float lit) {
    vec2 dir = vec2(cos(ang), sin(ang));
    vec2 d = p - root;
    float a = dot(d, dir), u = a / len;
    if (u < -0.1 || u > 1.15) return;
    float b = dot(d, vec2(-dir.y, dir.x)) + bend * u * u * len;
    float w = wid * sqrt(clamp(u * 5.0, 0.0, 1.0)) * sqrt(max(0.0, 1.0 - pow(clamp(u, 0.0, 1.0), 4.0)));
    float e = abs(b) - w;
    if (GUNDAM) { b = dot(d, vec2(-dir.y, dir.x)); w = wid * 1.08 * min(u * 7.0, 1.0); e = max(abs(b) - w, (a + b * 1.1 - len * 0.965) * 0.67); }
    if (CYBER) { b = dot(d, vec2(-dir.y, dir.x)) + bend * 0.6 * u * u * len; w = wid * 0.98 * min(min(u * 7.0, 1.0), (1.0 - u) * 4.0); e = (abs(b) - w) * 0.97; }
    float inside = smoothstep(0.0009, -0.0009, e) * step(0.0, u) * step(u, 1.0);
    float shade = smoothstep(0.016, 0.0, e) * smoothstep(-0.02, 0.1, u) * smoothstep(1.08, 0.95, u);
    col = mix(col, ink.rgb, shade * (false ? 0.16 : 0.55));
    vec3 hue = span(k);
    float body = false ? mix(0.55, 0.95, u) : mix(0.10, 0.62, u * u) + lit * 0.30 * smoothstep(0.1, 1.0, u);
    vec3 f = mix(false ? mix(ink.rgb, hue, 0.35) : ink.rgb, hue, clamp(body, 0.0, 1.0));
    float barb = 0.5 + 0.5 * sin((a - abs(b) * 1.5) * 620.0);
    f = mix(f, ink.rgb, barb * (false ? 0.10 : 0.16));
    f *= b > 0.0 ? 1.0 : 0.84;
    float rim = smoothstep(-0.0035, -0.0008, e) * smoothstep(0.05, 0.35, u);
    f = mix(f, false ? skyTop.rgb : hue, rim * (false ? 0.55 : 0.85));
    f = mix(f, false ? skyTop.rgb : hue, smoothstep(0.0016, 0.0004, abs(b)) * 0.55 * (1.0 - u));
    if (GUNDAM) {
        // Armour blade: flat plate, panel lines, a mauve tip on the long ones
        float tone = mix(0.16, 0.88, k * k) * mix(0.72, 1.0, u);
        f = mix(ink.rgb, fg.rgb, tone); f *= b > 0.0 ? 1.0 : 0.78;
        float tip = step(0.80, u + b * 1.1 / len) * step(0.215, len);
        f = mix(f, accent() * (b > 0.0 ? 1.0 : 0.82), tip);
        float cut = max(max(ln(a + b * 1.1 - len * 0.80, 1.3 * PX), ln(a - len * 0.44, 1.0 * PX) * step(0.215, len)), ln(b, 0.9 * PX) * step(u, 0.80));
        float vent = step(0.215, len) * step(0.50, u) * step(u, 0.62) * step(abs(b), w * 0.55) * step(fract(a / 0.011), 0.45);
        f = mix(f, ink.rgb, max(cut * 0.85, vent * 0.8));
        f = mix(f, ink.rgb, smoothstep(-2.6 * PX, -1.4 * PX, e) * 0.9);
    } else if (CYBER) {
        // Wire blade: lit edge, scanline fill, a node on the shaft
        f = mix(ink.rgb, hue, (0.05 + 0.32 * u + 0.22 * lit * u) * (0.45 + 0.55 * step(fract(p.y / (5.0 * PX)), 0.5)));
        f = mix(f, mix(hue, vec3(1.0), 0.18), smoothstep(-3.0 * PX, -1.4 * PX, e));
        f = mix(f, hue, 0.8 * ln(b, 0.8 * PX) * step(0.1, u) * step(u, 0.72));
        f = mix(f, mix(hue, vec3(1.0), 0.4), smoothstep(4.4 * PX, 3.2 * PX, length(vec2(a - len * 0.74, b))) * step(0.215, len));
    }
    col = mix(col, f, inside);
}
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
float cham(vec2 p, vec2 b, float c) { vec2 a = abs(p); return max(max(a.x - b.x, a.y - b.y), (a.x + a.y - b.x - b.y + c) * 0.707); }
float ell(vec2 p, vec2 r) { float k = length(p / r); return (k - 1.0) * min(r.x, r.y); }

vec3 crow(vec3 col, vec2 p) {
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
        feather(col, q, wr + vec2(0.055 * k, 0.012 * k), mix(-1.42, 0.13, pow(k, 0.9)) + beat * (1.0 + k),
                mix(0.33, 0.455, sin(k * 2.2)), 0.0235, mix(0.05, 0.14, k), 0.55 + 0.45 * k, wave);
    }
    // Secondaries along the arm
    for (int i = 0; i < 10; i++) {
        float k = max(1e-4, 1.0 - float(i) / 9.0);
        float wave = 0.5 + 0.5 * sin(t * 0.6 + 1.0 - k * 2.0 + side * 1.7);
        feather(col, q, mix(sh, wr, k) - vec2(0.0, 0.01), mix(-1.62, -1.40, k), mix(0.20, 0.32, k), 0.0225, 0.05, 0.12 + 0.43 * k, wave * 0.8);
    }
    // Breast: broad at the shoulders, narrow at the tail; the coverts overlap its sides
    vec3 edge = GUNDAM ? fg.rgb : c3.rgb;
    float ty = clamp((0.20 - p.y) / 0.32, 0.0, 1.0);
    float bd = ell(p - vec2(0.0, 0.020), vec2(mix(0.098, 0.046, ty * ty), 0.165)) * 0.8;
    if (!MODERN) bd = max(cham(p - vec2(0.0, 0.020), vec2(0.092, 0.165), 0.05), (abs(p.x) - mix(0.115, 0.022, ty)) * 0.95);
    col = mix(col, ink.rgb, smoothstep(0.022, 0.0, bd) * (false ? 0.2 : 0.6));
    vec2 g = p * vec2(46.0, 40.0); float row = floor(g.y); g.x += 0.5 * mod(row, 2.0);
    vec2 gf = fract(g) - vec2(0.5, 1.0);
    float sl = length(gf * vec2(1.0, 0.92));
    float scal = smoothstep(0.09, 0.0, abs(sl - 0.70)) * step(sl, 0.74);
    float bodyLit = smoothstep(0.22, -0.10, p.y);
    vec3 bc = mix(ink.rgb, c3.rgb, false ? 0.30 + 0.35 * bodyLit : 0.06 + 0.26 * bodyLit);
    if (!MODERN) { float cv = fract((p.y - abs(p.x) * 0.55) / 0.034); scal = smoothstep(0.10, 0.04, abs(cv - 0.5)) * 1.6; }
    if (GUNDAM) { bc = mix(ink.rgb, fg.rgb, 0.16 + 0.22 * bodyLit); scal = 0.0; bc = mix(bc, ink.rgb, smoothstep(0.09, 0.05, abs(fract((p.y - abs(p.x) * 0.55) / 0.034) - 0.5))); }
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
    if (!MODERN) hd = min(cham(p - hc, vec2(0.058, 0.041), 0.030), cham(p - vec2(-0.004, 0.222), vec2(0.046, 0.045), 0.02));
    vec2 bk = p - (hc + vec2(0.036, -0.002));
    float bu = clamp(bk.x / 0.108, 0.0, 1.0);
    float mid = -0.030 * bu * bu * bu;
    float bw = 0.030 * sqrt(max(0.0, 1.0 - bu * bu)) * mix(1.0, 0.72, bu);
    if (!MODERN) { mid = -0.034 * bu * bu; bw = 0.031 * min((1.0 - bu) * 1.5, 1.0); }
    float beak = max(abs(bk.y - mid) - bw, max(-bk.x, bk.x - 0.108)) * 0.8;
    float all = smin(hd, beak, 0.016);
    col = mix(col, ink.rgb, smoothstep(0.020, 0.0, all) * (false ? 0.2 : 0.6));
    vec3 hcol = mix(ink.rgb, c3.rgb, false ? 0.22 : 0.10);
    hcol = mix(hcol, edge, smoothstep(-0.0045, -0.0008, all) * 0.85);
    hcol = mix(hcol, edge, smoothstep(0.0013, 0.0003, abs(bk.y - mid + 0.004)) * step(-0.004, bk.x) * 0.8);
    if (GUNDAM) { hcol = mix(ink.rgb, fg.rgb, bk.x > 0.0 ? 0.90 : 0.34); hcol = mix(hcol, ink.rgb, ln(bk.y - mid + 0.004, 1.2 * PX) * step(0.0, bk.x)); hcol = mix(hcol, ink.rgb, ln(bk.x, 1.6 * PX)); hcol = mix(hcol, ink.rgb, 0.8 * ln(p.y - hc.y - 0.026, 1.0 * PX)); }
    float eye = length(p - (hc + vec2(0.020, 0.012)));
    hcol = mix(hcol, ask.rgb, smoothstep(0.0098, 0.0084, eye));
    hcol = mix(hcol, ink.rgb, smoothstep(0.0050, 0.0040, eye));
    col = mix(col, hcol, smoothstep(0.0009, -0.0009, all));
    for (int i = 0; i < 6; i++) {
        float k = max(1e-4, 1.0 - float(i) / 5.0);
        feather(col, q, vec2(0.040 * k, 0.225), -PI * 0.5 + 0.50 * k, 0.105 - 0.022 * k, 0.0125, 0.0, 0.05, 0.1);
    }

    return col;
}
void main() {
    vec2 s = vec2((qt_TexCoord0.x - 0.5) * aspect, 0.5 - qt_TexCoord0.y);
    vec3 bg = ground(s), plain = bg;
    vec2 off = vec2(0.0, 0.020), o = s * 1.24 - off - vec2(0.0, 0.12);
    float r = length(o);
    if (GUNDAM) {
        // Targeting rings behind the bird, drawn as line art
        float ang = atan(o.y, o.x), tk = abs(fract(ang / (2.0 * PI) * 180.0) - 0.5) / 180.0 * 2.0 * PI * r;
        for (int i = 0; i < 3; i++) bg = mix(bg, fg.rgb, 0.17 * ln(r - 0.30 - 0.17 * float(i), 0.7 * PX));
        bg = mix(bg, fg.rgb, 0.40 * smoothstep(1.4 * PX, 0.4 * PX, tk) * step(0.475, r) * step(r, 0.487));
        bg = mix(bg, fg.rgb, 0.12 * max(ln(o.x, 0.6 * PX), ln(o.y, 0.6 * PX)));
        bg = mix(plain, bg, smoothstep(-0.26, -0.20, s.y));
    } else {
        vec2 n = o / max(r, 0.001);
        float rays = fbm(n * 5.0 + vec2(t * 0.02, 3.0)) * 0.7 + fbm(n * 16.0 - t * 0.015) * 0.3;
        float halo = exp(-r * (CYBER ? 3.4 : 2.1)) * (0.45 + 0.9 * rays);
        bg = mix(bg, span(clamp(r * 1.25, 0.0, 1.0)), clamp(halo * (CYBER ? 0.42 : 0.38), 0.0, 1.0) * (CYBER ? 0.5 + 0.5 * step(fract(s.y / (5.0 * PX)), 0.5) : 1.0));
    }
    vec3 col;
    if (MODERN) {
        // The same bird on a dot matrix: solid but dim, with a bright dot per cell
        float c = 7.0 * PX; vec2 q = (floor(s / c) + 0.5) * c, f = s / c - floor(s / c) - 0.5;
        vec3 at = crow(bg, q * 1.24 - off), full = crow(bg, s * 1.24 - off);
        float hit = clamp(length(at - bg) * 6.0, 0.0, 1.0), l = clamp(dot(at, vec3(0.4)) * 1.35, 0.0, 1.0);
        col = mix(bg, mix(bg * 0.62, full, 0.30), clamp(length(full - bg) * 8.0, 0.0, 1.0));
        col = mix(col, clamp(at * 1.22, 0.0, 1.0), cell(f, clamp(l, 0.10, 0.95)) * hit);
    } else col = crow(bg, s * 1.24 - off);
    col += (hash(qt_TexCoord0 * 913.0 + fract(t)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
