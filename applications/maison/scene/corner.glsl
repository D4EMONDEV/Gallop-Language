// Pour un shader qui place les coins d'un solide : ce qu'il reçoit, et comment il rend sa réponse. move.glsl s'en sert.
#include "frame.glsl"
layout(constant_id = 0) const bool isShadow = false;        // on dessine ce que voit la lumière, et non la caméra

// Pour chaque solide : trois lignes qui le tournent, l'agrandissent et le déplacent, sa couleur, puis le reste.
layout(location = 3) in vec4 toX;
layout(location = 4) in vec4 toY;
layout(location = 5) in vec4 toZ;
layout(location = 6) in vec4 tint;
layout(location = 7) in vec4 more;              // combien de fois l'image se répète, en travers et de haut en bas ; 1 s'il est éclairé ; son premier os
layout(location = 8) in vec4 matter;            // à quel point il est en métal, rugueux (-1 : ordinaire), l'épaisseur de son verre ; la force de sa lumière
layout(location = 9) in vec4 shine;             // la lumière qu'il ajoute, et ce que disent ses images

layout(push_constant) uniform Values { layout(offset = 64) float values[16]; };     // vos nombres : waves.values = [2, 0.5];

layout(location = 0) out vec3 place;
layout(location = 1) out vec3 normal;
layout(location = 2) out vec2 spot;
layout(location = 3) out vec4 color;
layout(location = 4) flat out float isLit;
layout(location = 5) flat out vec4 material;
layout(location = 6) flat out vec4 extra;

// Un endroit du modèle, tel qu'il est dans la scène ; puis une direction.
vec3 inScene(vec3 p) { return vec3(dot(toX, vec4(p, 1)), dot(toY, vec4(p, 1)), dot(toZ, vec4(p, 1))); }
vec3 turned(vec3 n) { return vec3(dot(cross(toY.xyz, toZ.xyz), n), dot(cross(toZ.xyz, toX.xyz), n), dot(cross(toX.xyz, toY.xyz), n)); }

// Ce coin est là, dans la scène, sur une surface qui regarde vers `n`.
void show(vec3 p, vec3 n, vec2 at, vec4 c) {
    place = p;
    normal = n;
    spot = at * more.xy;
    color = c;
    isLit = more.z;
    material = matter;
    extra = shine;
    gl_Position = (isShadow ? toShadows : toScreen) * vec4(p, 1);
}
