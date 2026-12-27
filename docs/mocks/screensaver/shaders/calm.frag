#version 440
// Round 4 backgrounds. kind: 0 table, 1 watch, 2 name, 3 strata, 4 orbit, 5 eclipse, 6 dots.
// Units: px of a 1200 px high screen, origin at the centre, y down.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity; float t; float kind; float shift; vec2 res;
    vec4 sky; vec4 low; vec4 line; vec4 dim; vec4 soft; vec4 accent; vec4 ask; vec4 zero;
};
layout(binding = 1) uniform sampler2D word;
const float PI = 3.14159265;
float px;   // one screen pixel in these units

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float hair(float d, float w) { return 1.0 - smoothstep(w * 0.5 - px * 0.5, w * 0.5 + px * 0.5, abs(d)); }
float disc(float d) { return 1.0 - smoothstep(-px, px, d); }
float ellipse(vec2 p, vec2 r) { float k = length(p / r); return (k - 1.0) * k / length(p / (r * r)); }

// A small planet in dots, lit from the upper left.
void planet(inout vec3 c, vec2 p, float r, vec3 tint) {
    float d = length(p) - r;
    if (d > 2.0) return;
    c = mix(c, sky.rgb, disc(d));
    vec2 g = p / 7.0, q = fract(g) - 0.5, m = (floor(g) + 0.5) * 7.0 / r;
    float z = sqrt(max(0.0, 1.0 - dot(m, m)));
    float lit = clamp(dot(vec3(m, z), normalize(vec3(-0.55, -0.6, 0.58))), 0.0, 1.0);
    float rad = 3.1 * sqrt(0.10 + 0.75 * lit) * step(dot(m, m), 0.98);
    c = mix(c, tint, (1.0 - smoothstep(rad - 0.7, rad + 0.7, length(q) * 7.0)) * 0.85 * disc(d));
}
// The eclipse: a dark disc, a hairline ring, a soft uneven corona.
void eclipse(inout vec3 c, vec2 p, float r, float w, float gain) {
    float d = length(p) - r, a = atan(p.y, p.x);
    vec2 dir = vec2(cos(a), sin(a));
    float ray = 0.55 + 0.9 * noise(dir * 2.2 + t * 0.01) * noise(dir * 5.0 - t * 0.008 + 9.0);
    c = mix(c, accent.rgb, gain * ray * exp(-max(d, 0.0) / (r * 0.42)) * step(0.0, d));
    c = mix(c, sky.rgb * 0.8, disc(d));
    c = mix(c, accent.rgb, hair(d, w) * 0.75);
}

void main() {
    px = 1200.0 / res.y;
    vec2 p = (qt_TexCoord0 - 0.5) * res * px - vec2(shift, 0.0);
    vec3 c = mix(sky.rgb, low.rgb, smoothstep(0.0, 1.0, qt_TexCoord0.y));
    int k = int(kind + 0.5);
    if (k == 0) {
        vec2 q = p - vec2(0.0, 130.0), R = vec2(900.0, 190.0);
        float front = smoothstep(-60.0, 120.0, q.y);
        c = mix(c, line.rgb, hair(ellipse(q, R), 1.5) * mix(0.35 * smoothstep(270.0, 420.0, abs(q.x)), 1.0, front));   // the bot hides the far side
        for (int i = 0; i < 4; i++) {
            float x = (float(i) - 1.5) * 432.0;
            vec2 at = vec2(x, R.y * sqrt(1.0 - x * x / (R.x * R.x)));
            planet(c, q - at, 44.0, i == 3 ? ask.rgb * 0.85 : soft.rgb);
        }
    } else if (k == 1) {
        vec2 q = p - vec2(440.0, 108.0);
        float r = length(q), a = atan(q.y, q.x);
        float behind = mod(a - t * 2.0 * PI / 90.0, 2.0 * PI) / (2.0 * PI);   // one turn in 90 s
        float reach = 1.0 - smoothstep(430.0 - px, 430.0 + px, r);
        c = mix(c, accent.rgb, 0.10 * pow(behind, 7.0) * reach);
        c = mix(c, line.rgb, hair(r - 430.0, 1.5));
        c = mix(c, ask.rgb, disc(length(q - 430.0 * vec2(cos(-0.62), sin(-0.62))) - 7.0));
    } else if (k == 2) {
        eclipse(c, p - zero.xy, zero.z, 3.0, 0.30);
        vec2 g = p / 12.0, m = (floor(g) + 0.5) * 12.0;
        float on = texture(word, m / px / res + 0.5).a;
        c = mix(c, mix(dim.rgb, soft.rgb, 0.5), (1.0 - smoothstep(4.0, 5.2, length(p - m))) * smoothstep(0.48, 0.52, on));
    } else if (k == 3) {
        for (int i = 0; i < 9; i++) {
            float f = float(i), x = p.x * 0.0011;
            float y = 20.0 + f * 62.0 - (190.0 - f * 13.0) * (noise(vec2(x * 1.3 + f * 0.16 + t * 0.003, f * 0.22)) - 0.35) - 60.0 * noise(vec2(x * 3.1 - t * 0.002, f * 0.35 + 7.0));
            float d = p.y - y;
            c = mix(c, mix(sky.rgb, low.rgb, 0.15 + f * 0.06), smoothstep(-px, px, d) * 0.55);
            c = mix(c, i == 2 ? accent.rgb : line.rgb, hair(d, 1.5) * (i == 2 ? 0.55 : 0.75 - f * 0.05));
        }
    } else if (k == 4) {
        vec2 q = p - vec2(-430.0, 210.0);
        float r = length(q);
        for (int i = 0; i < 5; i++) c = mix(c, line.rgb, hair(r - 210.0 - float(i) * 165.0, 1.5) * (0.85 - float(i) * 0.13));
        planet(c, q, 98.0, soft.rgb);
        float a = 5.6 + t * 2.0 * PI / 900.0, b = 5.9 - t * 2.0 * PI / 1400.0;
        c = mix(c, accent.rgb, disc(length(q - 375.0 * vec2(cos(a), sin(a))) - 9.0) * 0.8);
        c = mix(c, soft.rgb, disc(length(q - 705.0 * vec2(cos(b), sin(b))) - 6.0));
    } else if (k == 5) {
        eclipse(c, p - vec2(0.0, 40.0), 250.0, 2.5, 0.22);
    } else {
        vec2 m = (floor(p / 24.0) + 0.5) * 24.0;
        float w = 0.5 + 0.5 * sin(m.x * 0.0032 + m.y * 0.0052 + 2.4 * noise(m * 0.0021 + t * 0.006) - t * 0.02);
        w *= w * w * smoothstep(260.0, 700.0, length(m - vec2(720.0, -430.0)));   // clear behind the clock
        c = mix(c, mix(line.rgb, accent.rgb, w * 0.35), (1.0 - smoothstep(-0.7, 0.7, length(p - m) - mix(1.3, 4.6, w))) * mix(0.45, 0.8, w));
    }
    c += (hash(gl_FragCoord.xy) - 0.5) / 255.0;   // no banding
    fragColor = vec4(c, 1.0) * qt_Opacity;
}
