// Place chaque coin d'un solide dans la scène, puis sur l'écran.
#version 450
layout(location = 0) in vec3 corner;
layout(location = 1) in vec3 side;
layout(location = 2) in vec2 onPicture;
#include "../corner.glsl"

void main() { show(inScene(corner), turned(side), onPicture, tint); }
