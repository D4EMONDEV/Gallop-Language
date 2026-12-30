// Le ciel, ou l'image qui entoure la scène.
#version 450
#include "../frame.glsl"
#include "../sky.glsl"
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 result;
layout(set = 1, binding = 0) uniform sampler2D panorama;
layout(push_constant) uniform Values { float values[16]; };

void main() {
    mat4 m = transpose(toScreen);
    vec3 way = normalize(m[3].xyz + m[0].xyz * at.x / dot(m[0].xyz, m[0].xyz) + m[1].xyz * at.y / dot(m[1].xyz, m[1].xyz));
    if (values[0] == 2) {
        // Sans cette taille donnée à la main, l'image aurait une couture derrière nous.
        vec2 spot = aroundSpot(way);
        result = vec4(textureLod(panorama, spot, 0).rgb, 1);
    } else { result = vec4(pow(skyColor(way, sun) + sunDisc(way, sun), vec3(1 / 2.2)), 1); }
    if (fog > 0) { result.rgb = mix(result.rgb, fogColor, exp(-max(way.y, 0) * 12)); }
}
