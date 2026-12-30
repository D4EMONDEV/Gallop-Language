// L'ombre d'une image trouée : un feuillage, une grille.
#version 450
layout(location = 2) in vec2 spot;
layout(set = 1, binding = 0) uniform sampler2D picture;

void main() { if (texture(picture, spot).a < 0.5) { discard; } }
