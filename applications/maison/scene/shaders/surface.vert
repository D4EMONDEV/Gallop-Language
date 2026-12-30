// Une liste de points rangés en lignes et en colonnes, tendue comme une toile.
#version 450
#include "../corner.glsl"
layout(set = 2, binding = 0, std430) readonly buffer Places { vec4 places[]; };
layout(set = 2, binding = 1, std430) readonly buffer Colors { vec4 colors[]; };
const ivec2 CORNERS[6] = ivec2[](ivec2(0, 0), ivec2(0, 1), ivec2(1, 1), ivec2(0, 0), ivec2(1, 1), ivec2(1, 0));

vec3 at(ivec2 p, ivec2 size) {
    p = clamp(p, ivec2(0), size - 1);
    return inScene(places[p.y * size.x + p.x].xyz);
}

void main() {
    ivec2 size = ivec2(values[0], values[1]);
    int cell = gl_VertexIndex / 6;
    ivec2 p = ivec2(cell % (size.x - 1), cell / (size.x - 1)) + CORNERS[gl_VertexIndex % 6];
    vec3 along = at(p + ivec2(1, 0), size) - at(p - ivec2(1, 0), size);
    vec3 down = at(p + ivec2(0, 1), size) - at(p - ivec2(0, 1), size);
    show(at(p, size), cross(down, along), vec2(p) / vec2(size - 1), values[2] == 0 ? tint : tint * colors[p.y * size.x + p.x]);
}
