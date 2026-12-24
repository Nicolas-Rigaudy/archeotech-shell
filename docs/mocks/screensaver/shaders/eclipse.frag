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
// An eclipse: the disc holds the count, each job is a flare off the rim.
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

const float R = 0.272;
float flare(float ang, float at, float r, float reach, float wide) {
    float da = abs(mod(ang - at + 3.14159265, 6.2831853) - 3.14159265);
    float h = max(r - R, 0.0);
    float w = wide * mix(1.0, 0.45, smoothstep(0.0, reach, h));
    return exp(-pow(da * r / w, 2.0)) * smoothstep(reach, 0.0, h);
}
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 p = vec2((uv.x - 0.5) * aspect, 0.5 - uv.y);
    float r = length(p), ang = atan(p.y, p.x);
    vec2 n = p / max(r, 0.001);
    float h = max(r - R, 0.0);
    vec3 col = mix(skyTop.rgb, skyLow.rgb, smoothstep(1.0, 0.2, r));

    vec2 g = floor((p + 2.0) * 90.0), q = fract((p + 2.0) * 90.0) - 0.5;
    float s = hash(g);
    col = mix(col, c3.rgb, step(0.985, s) * smoothstep(0.15, 0.02, length(q)) * smoothstep(0.35, 0.75, r) * (light > 0.5 ? 0.0 : 0.8));

    // Corona: broad petals, streamers, then hair-thin field lines that bend with height
    float tw = h * 0.9;
    vec2 m = vec2(n.x * cos(tw) - n.y * sin(tw), n.x * sin(tw) + n.y * cos(tw));
    float petals = fbm(m * 1.7 + vec2(4.0, t * 0.012));
    float stream = fbm(m * 7.0 + vec2(h * 1.2 - t * 0.03, 9.0));
    float hair = pow(noise(m * 46.0 + vec2(0.0, h * 2.0 - t * 0.05)), 2.0);
    float fall = exp(-h * mix(11.0, 2.6, smoothstep(0.32, 0.66, petals)));
    float corona = fall * (0.30 + 0.75 * stream + 0.50 * hair * smoothstep(0.0, 0.05, h));
    float hueK = smoothstep(0.30, 0.70, fbm(m * 1.3 + vec2(11.0, -t * 0.01)));
    vec3 hue = mix(c3.rgb, c2.rgb, smoothstep(0.0, 0.55, hueK));
    hue = mix(hue, c1.rgb, smoothstep(0.55, 1.0, hueK));
    float k = clamp(corona, 0.0, 1.0);
    col = mix(col, hue, k * (light > 0.5 ? 0.85 : 0.80));

    // A job is a bundle of the same field lines, lit from the rim to its name
    float ma = ang + tw;
    float strand = noise(m * 34.0 + vec2(5.0, h * 1.5 - t * 0.05)), fine = noise(m * 95.0 + vec2(h * 3.0 - t * 0.08, 2.0));
    float tex = 0.22 + 0.95 * smoothstep(0.25, 0.80, strand) + 0.45 * fine;
    float j1 = flare(ma,  2.93, r, 0.30, 0.075) * tex;
    float j2 = flare(ma,  0.63, r, 0.30, 0.075) * tex;
    float j3 = flare(ma, -2.51, r, 0.30, 0.075) * tex;
    float qa = flare(ma, -0.21, r, 0.30, 0.075) * tex;
    col = mix(col, c3.rgb, clamp(j1 * 1.1, 0.0, 1.0));
    col = mix(col, c1.rgb, clamp(j2 * 1.1, 0.0, 1.0));
    col = mix(col, c2.rgb, clamp(j3 * 1.1, 0.0, 1.0));
    col = mix(col, ask.rgb, clamp(qa * 1.2, 0.0, 1.0));

    // Hot rim, the disc, and the bead where a question waits
    vec3 hot = light > 0.5 ? hue : mix(hue, vec3(1.0), 0.55);
    col = mix(col, hot, exp(-h * 130.0) * 0.95);
    float disc = smoothstep(R + 0.0008, R - 0.0008, r);
    vec3 face = mix(ink.rgb, hue, (light > 0.5 ? 0.10 : 0.07) * smoothstep(R * 0.55, R, r));
    col = mix(col, face, disc);
    vec2 bp = p - R * vec2(cos(-0.21), sin(-0.21));
    float bl = length(bp);
    vec3 beadc = light > 0.5 ? ask.rgb : mix(ask.rgb, vec3(1.0), 0.5);
    col = mix(col, ask.rgb, clamp(exp(-bl * 34.0) * 0.9, 0.0, 1.0));
    col = mix(col, beadc, smoothstep(0.013, 0.010, bl));

    col += (hash(uv * 913.0 + fract(t)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
