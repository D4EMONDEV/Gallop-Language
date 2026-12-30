// Un point : une petite boule éclairée, ou une lueur qui s'ajoute à ce qui est derrière.
#version 450
#include "../scene.glsl"
layout(location = 7) in vec3 right;
layout(location = 8) in vec3 up;

void main() {
    vec2 q = spot * 2 - 1;
    float far = dot(q, q);
    if (isLit == 0) {
        float light = max(1 - far, 0);
        result = lit(vec4(color.rgb * color.a * light * light, 0));
        return;
    }
    float edge = fwidth(far);
    float cover = clamp((1 - far) / max(edge, 0.0001) + 0.5, 0, 1);
    if (cover == 0) { discard; }
    float front = sqrt(max(1 - far, 0));
    vec3 n = normalize(right * q.x + up * q.y + normalize(normal) * length(right) * max(front, 0.05));
    vec4 c = lit(color, n);
    result = vec4(c.rgb, c.a * cover);
}
