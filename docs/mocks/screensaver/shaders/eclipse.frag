// The disc holds the count. The corona stops short of the four names.
void main() {
    vec2 p = vec2((qt_TexCoord0.x - 0.5) * aspect, 0.5 - qt_TexCoord0.y);
    vec3 col = ground(p); float r = length(p);
    float mask = smoothstep(0.012, 0.075, box(abs(p) - vec2(0.585, 0.262), vec2(0.215, 0.062)));
    if (GUNDAM) {
        for (int i = 0; i < 3; i++) col = mix(col, fg.rgb, 0.20 * ln(r - 0.40 - 0.13 * float(i), 0.6 * PX) * mask);
        col = mix(col, fg.rgb, 0.16 * max(ln(p.x, 0.6 * PX), ln(p.y, 0.6 * PX)) * mask);
    }
    col = eclipse(col, p, 0.272, 1.0, mask);
    col += (hash(qt_TexCoord0 * 913.0 + fract(t)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0) * qt_Opacity;
}
