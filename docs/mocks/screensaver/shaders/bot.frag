#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec4 lo; vec4 hi; vec4 accent; };
layout(binding = 1) uniform sampler2D src;
void main() {
    vec4 s = texture(src, qt_TexCoord0);
    vec3 c = s.rgb / max(s.a, 0.001);
    float l = dot(c, vec3(0.299, 0.587, 0.114));
    float eye = smoothstep(0.03, 0.12, c.g - c.r) * smoothstep(0.35, 0.65, l);
    vec3 o = mix(mix(lo.rgb, hi.rgb, smoothstep(0.1, 0.95, l)), accent.rgb, eye);
    fragColor = vec4(o, 1.0) * s.a * qt_Opacity;
}
