// La couleur du solide ou de son image, avec la lumière. D'autres images peuvent dire son relief, sa matière et ce qui y brille : extra.a le dit.
#version 450
#include "../scene.glsl"
layout(set = 1, binding = 1) uniform sampler2D relief;          // vers où se penche chaque pixel
layout(set = 1, binding = 2) uniform sampler2D matters;         // en vert s'il est rugueux, en bleu s'il est en métal
layout(set = 1, binding = 3) uniform sampler2D lights;

// La surface, penchée comme le dit son relief. On retrouve de quel côté va l'image en regardant les pixels voisins.
vec3 carved(vec3 n) {
    vec3 a = dFdx(place), b = dFdy(place);
    vec2 u = dFdx(spot), v = dFdy(spot);
    vec3 right = cross(b, n), down = cross(n, a);
    vec3 along = right * u.x + down * v.x, across = right * u.y + down * v.y;
    float size = max(dot(along, along), dot(across, across));
    if (size == 0) { return n; }
    float turn = (dot(n, cross(a, b)) < 0 ? -1 : 1) / sqrt(size);
    vec3 m = texture(relief, spot).xyz * 2 - 1;
    return normalize(along * m.x * turn - across * m.y * turn + n * m.z);
}

void main() {
    int says = int(extra.a);
    vec4 c = color * texture(picture, spot);
    if ((says & 8) != 0) {
        if (c.a < 0.5) { discard; }
        c.a = 1;
    } else if (c.a < 0.02) { discard; }
    vec3 n = facing();
    if ((says & 1) != 0) { n = carved(n); }
    if ((says & 2) != 0) { matterHere *= texture(matters, spot).bg; }
    if ((says & 4) != 0) { lightHere *= pow(texture(lights, spot).rgb, vec3(2.2)); }
    result = lit(c, n);
}
