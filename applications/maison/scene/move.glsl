// Pour bouger les coins d'une forme : votre fichier .vert commence par ces deux lignes, et dit où va chaque endroit.
//
//     #version 450
//     #include "move.glsl"
//
//     vec3 moved(vec3 p) { return p + vec3(0, 0.2 * sin(p.x * values[0] + time), 0); }
//
// La lumière et les ombres suivent toutes seules.
layout(location = 0) in vec3 corner;
layout(location = 1) in vec3 side;
layout(location = 2) in vec2 onPicture;
#include "corner.glsl"

vec3 moved(vec3 p);

void main() {
    vec3 p = inScene(corner);
    vec3 n = normalize(turned(side));
    vec3 a = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0, 1, 0) : vec3(1, 0, 0)));
    vec3 b = cross(n, a);
    vec3 m = moved(p);
    show(m, cross(moved(p + a * 0.01) - m, moved(p + b * 0.01) - m), onPicture, tint);
}
