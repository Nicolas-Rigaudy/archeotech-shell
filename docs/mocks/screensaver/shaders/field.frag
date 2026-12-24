// Backdrops of the bot scenes and the name: orbit, radar, name, link.
layout(binding = 1) uniform sampler2D word;
// 1 outside a text box, 0 inside, with a soft edge: no line runs behind a label
float off(vec2 p, vec2 at, vec2 half_) { vec2 d = abs(p - at) - half_; return smoothstep(0.0, 0.03, max(d.x, d.y)); }
vec3 planet(vec3 col, vec2 p, vec2 at, float R, vec3 hue, float ring) {
    float c = 8.0 * PX; vec2 d = p - at;
    float near = step(length(d), R * 2.2);
    if (length(d) > R * 2.4) return col;
    vec2 q = (floor(d / c) + 0.5) * c, f = d / c - floor(d / c) - 0.5;
    float r = length(q) / R;
    col = mix(col, ink.rgb, smoothstep(PX, -PX, length(d) - R) * 0.92);
    if (r < 1.0) {
        vec3 n = vec3(q / R, sqrt(1.0 - r * r));
        float l = max(0.0, dot(n, normalize(vec3(-0.5, 0.6, 0.62))));
        l *= 0.72 + 0.5 * fbm(vec2(n.x * 2.0 + t * 0.05, n.y * 5.0) + at * 9.0);
        col = mix(col, mix(hue, vec3(1.0), 0.35 * l * l), cell(f, clamp(0.10 + l, 0.0, 1.0)) * (0.35 + 0.65 * l));
    }
    if (ring > 0.5) {
        vec2 e = rot(d, 0.32) / vec2(1.0, 0.26); float er = length(e), w = fwidth(er);
        float front = step(rot(d, 0.32).y, 0.0), show = near * max(front, step(R, length(d)));
        col = mix(col, hue, show * smoothstep(2.6, 1.4, abs(er - R * 1.75) / w));
        col = mix(col, hue, 0.5 * show * smoothstep(1.6, 0.6, abs(er - R * 1.98) / w));
    }
    return col;
}
void main() {
    vec2 p = vec2((qt_TexCoord0.x - 0.5) * aspect, 0.5 - qt_TexCoord0.y);
    vec3 col = ground(p);
    if (kind < 0.5) {
        // Orbits around the hero bot, one planet per job
        vec2 e = vec2(p.x, (p.y + 0.10) / 0.34); float er = length(e), w = fwidth(er), a = atan(e.y, e.x);
        float clear = smoothstep(0.80, 1.05, length((p - vec2(0.0, 0.04)) / vec2(0.33, 0.44)));
        clear *= off(p, vec2(-0.545, -0.068), vec2(0.165, 0.050)) * off(p, vec2(0.560, -0.085), vec2(0.150, 0.050))
               * off(p, vec2(-0.430, -0.391), vec2(0.165, 0.050)) * off(p, vec2(0.400, -0.426), vec2(0.130, 0.050));
        for (int i = 0; i < 4; i++) {
            float R = 0.36 + 0.155 * float(i), d = abs(er - R) / w;
            float dash = (i == 1 || i == 3) ? step(fract(a * 24.0 / PI + t * 0.05), 0.55) : 1.0;
            vec3 h = GUNDAM ? fg.rgb : mix(c3.rgb, c1.rgb, 0.5 + 0.5 * sin(a + float(i)));
            col = mix(col, h, clear * dash * (GUNDAM ? 0.42 : 0.62) * smoothstep(1.9, 0.9, d));
            if (CYBER || MODERN) col = mix(col, h, clear * 0.14 * exp(-d * 0.09));
        }
        float tk = abs(fract(a / (2.0 * PI) * 144.0) - 0.5) / 144.0 * 2.0 * PI * er;
        col = mix(col, fg.rgb, clear * 0.5 * smoothstep(2.0 * PX, 0.8 * PX, tk) * step(0.835, er) * step(er, 0.86));
        col = planet(col, p, vec2(-0.545, 0.085), 0.088, GUNDAM ? fg.rgb : c3.rgb, 0.0);
        col = planet(col, p, vec2(0.560, 0.105), 0.104, GUNDAM ? c3.rgb : c1.rgb, 1.0);
        col = planet(col, p, vec2(-0.430, -0.255), 0.072, c2.rgb, 0.0);
        col = planet(col, p, vec2(0.400, -0.270), 0.080, ask.rgb, 0.0);
        float rr = length(p - vec2(0.400, -0.270)); float qa = atan(p.y + 0.270, p.x - 0.400);
        col = mix(col, ask.rgb, ln(rr - 0.103, 1.6 * PX) * step(0.5, fract(qa * 2.0 / PI + 0.25)));
    } else if (kind < 1.5) {
        // Radar behind R4-VN, centred on its eye
        vec3 base = col; vec2 o = p - vec2(0.18, 0.096); float r = length(o), a = atan(o.y, o.x);
        vec3 h = GUNDAM ? fg.rgb : c1.rgb;
        float sw = mod(a - 2.45 + 2.0 * PI, 2.0 * PI);
        float wedge = sw < 1.25 ? pow(1.0 - sw / 1.25, 1.6) : 0.0;
        float line = GUNDAM ? step(fract((p.x + p.y) / (12.0 * PX)), 0.22) : CYBER ? step(fract(p.y / (5.0 * PX)), 0.5) : 1.0;
        col = mix(col, GUNDAM ? c3.rgb : c1.rgb, wedge * line * (GUNDAM ? 0.42 : 0.30) * step(r, 0.90));
        col = mix(col, GUNDAM ? c3.rgb : c1.rgb, step(r, 0.90) * smoothstep(1.8 * PX, 0.6 * PX, abs(rot(o, -2.45).y)) * step(0.0, rot(o, -2.45).x));
        for (int i = 0; i < 5; i++) {
            float R = 0.20 + 0.175 * float(i);
            col = mix(col, h, (GUNDAM ? 0.26 : 0.34) * ln(r - R, 0.8 * PX));
        }
        float tk = abs(fract(a / (2.0 * PI) * 180.0) - 0.5) / 180.0 * 2.0 * PI * r;
        col = mix(col, h, 0.55 * smoothstep(1.5 * PX, 0.5 * PX, tk) * (step(0.55, r) * step(r, 0.565) + step(0.90, r) * step(r, 0.918)));
        col = mix(col, h, 0.16 * max(ln(o.x, 0.6 * PX), ln(o.y, 0.6 * PX)));
        col = mix(base, col, smoothstep(-0.385, -0.30, p.y) * off(p, vec2(-0.50, -0.180), vec2(0.27, 0.120))
                  * off(p, vec2(-0.65, 0.42), vec2(0.13, 0.03)) * off(p, vec2(0.68, 0.40), vec2(0.07, 0.045)));
        vec2 b[4] = vec2[4](vec2(-0.52, 0.31), vec2(-0.20, 0.36), vec2(-0.60, 0.08), vec2(0.66, 0.22));
        for (int i = 0; i < 4; i++) {
            vec2 d = p - b[i]; bool q = i == 3; vec3 k = q ? ask.rgb : c2.rgb;
            float s = q ? (abs(d.x) + abs(d.y)) - 0.017 : max(abs(d.x), abs(d.y)) - 0.0085;
            col = mix(col, k, smoothstep(PX, -PX, s));
            float bx = max(abs(d.x), abs(d.y)), mn = min(abs(d.x), abs(d.y));
            if (q) col = mix(col, fg.rgb, ln(bx - 0.036, 1.4 * PX) * step(0.021, mn));
            else col = mix(col, k, 0.6 * ln(length(d) - 0.024 - 0.006 * sin(t + float(i)), 1.0 * PX));
        }
    } else if (kind < 2.5) {
        // CR-0W on a dot matrix; its zero is the eclipse
        float c = 12.0 * PX; vec2 s = p;
        if (CYBER) { float bn = floor(p.y * 22.0); if (hash(vec2(bn, floor(t * 0.4))) > 0.84) s.x += (hash(vec2(bn, 3.0)) - 0.5) * 0.05; }
        vec2 q = (floor(s / c) + 0.5) * c, f = s / c - floor(s / c) - 0.5;
        float on = smoothstep(0.35, 0.65, texture(word, vec2(q.x / aspect + 0.5, 0.5 - q.y)).a);
        float wave = 0.5 + 0.5 * sin(q.x * 5.0 + q.y * 2.4 - t * 0.7); wave = wave * wave;
        float l = clamp(0.50 + 0.42 * wave + 0.25 * (fbm(q * 7.0 + t * 0.05) - 0.5), 0.0, 1.0);
        vec3 h = GUNDAM ? mix(fg.rgb * 0.72, fg.rgb, wave) : mix(mix(c3.rgb, c2.rgb, smoothstep(-0.7, 0.1, q.x)), c1.rgb, smoothstep(0.1, 0.75, q.x));
        float m = MODERN ? cell(f, l) : CYBER ? step(abs(f.y), 0.30) * step(abs(f.x), 0.5 * l + 0.08)
                 : step(max(abs(f.x), abs(f.y)), 0.40) * step(f.x + f.y, 0.52) ;
        vec2 z = p - zero.xy; float zr = length(z);
        col = mix(col, h, 0.09 * cell(f, 0.16) * step(zero.z * 1.05, zr) * (1.0 - on));
        if (GUNDAM) { float sweep = smoothstep(0.93, 1.0, wave); h = mix(h, c3.rgb, sweep); }
        col = eclipse(col, z, zero.z * 0.86, 0.62, 1.0 - on);
        col = mix(col, h, on * m * (0.40 + 0.60 * l) * step(zero.z, zr));
    } else {
        // The link between the two bots, through a small eclipse
        vec2 z = p - vec2(0.0, 0.10); float r = length(z), R = 0.170;
        float x = abs(z.x), span = step(R + 0.050, x) * step(x, 0.268);
        vec3 h = GUNDAM ? fg.rgb : mix(c3.rgb, c1.rgb, 0.5 + z.x);
        col = eclipse(col, z, R, 0.55, 1.0);
        for (int i = -1; i < 2; i++) col = mix(col, h, span * (i == 0 ? 0.9 : 0.35) * ln(z.y - 0.016 * float(i), (i == 0 ? 1.2 : 0.7) * PX));
        float u = mod(z.x - t * 0.01, 0.045) - 0.0225;
        float arrow = max(abs(z.y) * 1.2 + u - 0.010, -u - 0.010);
        col = mix(col, z.x < 0.0 ? c2.rgb : ask.rgb, span * smoothstep(PX, -PX, z.x < 0.0 ? arrow : abs(u) + abs(z.y) - 0.012));
    }
    col += (hash(qt_TexCoord0 * 913.0 + fract(t)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
