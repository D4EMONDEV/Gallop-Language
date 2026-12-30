// De même pour un personnage : quatre os au plus tirent chaque coin.
#version 450
layout(location = 0) in vec3 corner;
layout(location = 1) in vec3 side;
layout(location = 2) in vec2 onPicture;
layout(location = 10) in vec4 which;
layout(location = 11) in vec4 pull;
#include "../corner.glsl"
layout(set = 0, binding = 5, std430) readonly buffer Lines { vec4 lines[]; };        // trois lignes par os

void main() {
    vec4 x = vec4(0), y = vec4(0), z = vec4(0);
    for (int i = 0; i < 4; i++) {
        int at = (int(more.w) + int(which[i])) * 3;
        x += lines[at] * pull[i];
        y += lines[at + 1] * pull[i];
        z += lines[at + 2] * pull[i];
    }
    vec4 p = vec4(corner, 1);
    vec3 n = vec3(dot(cross(y.xyz, z.xyz), side), dot(cross(z.xyz, x.xyz), side), dot(cross(x.xyz, y.xyz), side));
    show(inScene(vec3(dot(x, p), dot(y, p), dot(z, p))), turned(n), onPicture, tint);
}
