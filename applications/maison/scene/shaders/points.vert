// Une liste de points : chacun devient un petit carré tourné vers nous, dont points.frag fait une boule ou une lueur.
#version 450
#include "../corner.glsl"
layout(set = 2, binding = 0, std430) readonly buffer Places { vec4 places[]; };       // x, y, z, et de combien il est plus grand
layout(set = 2, binding = 1, std430) readonly buffer Colors { vec4 colors[]; };
layout(location = 7) out vec3 right;
layout(location = 8) out vec3 up;
const vec2 CORNERS[6] = vec2[](vec2(-1, -1), vec2(1, -1), vec2(1, 1), vec2(-1, -1), vec2(1, 1), vec2(-1, 1));

void main() {
    // Son ombre a huit côtés, puisque personne n'y découpera un rond ; ou quatre quand il y en a trop pour les voir.
    bool isRound = isShadow && values[2] == 1;
    int count = isRound ? 18 : 6;
    int i = gl_VertexIndex / count, k = gl_VertexIndex % count;
    float angle = (k % 3 == 0 ? 0 : k / 3 + k % 3) * PI / 4;
    vec2 q = isRound ? vec2(cos(angle), sin(angle)) * 1.04 : isShadow ? CORNERS[k] * 0.88 : CORNERS[k];
    vec3 p = inScene(places[i].xyz);
    float radius = values[0] * places[i].w;
    vec4 c = values[1] == 0 ? tint : tint * colors[i];
    vec3 front = normalize(isShadow ? sun : eye - p);
    right = normalize(cross(abs(front.y) < 0.99 ? vec3(0, 1, 0) : vec3(1, 0, 0), front));
    up = cross(front, right);
    if (isShadow) { p -= sun * radius; }                          // derrière lui : sa propre ombre ne le couvre pas
    else if (radius > 0) {
        // Plus petit qu'un pixel, il clignoterait : il garde cette taille, et pâlit d'autant.
        float away = max((toScreen * vec4(p, 1)).w, 0.0001);
        float zoom = length(vec3(toScreen[0].y, toScreen[1].y, toScreen[2].y));
        float pixels = radius * zoom / away * screen.y / 2;
        if (pixels < 0.8) {
            radius *= 0.8 / pixels;
            c.a *= pixels * pixels / 0.64;
        }
    }
    show(p + (right * q.x + up * q.y) * radius, front, q * 0.5 + 0.5, c);
    spot = q * 0.5 + 0.5;
    right *= radius;
    up *= radius;
    if (radius <= 0) { gl_Position = vec4(0, 0, -1, 1); }       // sans taille, il ne se voit pas
}
