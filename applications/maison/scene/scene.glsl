// Ce que la scène donne à un shader, et comment il rend sa couleur. Votre fichier commence par ces deux lignes :
//
//     #version 450
//     #include "scene.glsl"
//
//     void main() { result = lit(vec4(spot, values[0], 1)); }
//
// Une couleur va de 0 à 1 : rouge, vert, bleu, opacité.

layout(location = 0) in vec3 place;             // l'endroit à colorier, dans la scène
layout(location = 1) in vec3 normal;            // vers où regarde la surface, à cet endroit ; facing() la donne prête à servir
layout(location = 2) in vec2 spot;              // le même endroit sur l'image collée, de 0 à 1
layout(location = 3) in vec4 color;             // la couleur donnée au solide
layout(location = 4) flat in float isLit;       // 0 s'il brille par lui-même
layout(location = 5) flat in vec4 material;     // à quel point il est en métal, rugueux (-1 : ordinaire), l'épaisseur de son verre ; la force de sa lumière
layout(location = 6) flat in vec4 extra;        // la lumière qu'il ajoute, et ce que disent ses images : voir solid.frag
layout(location = 0) out vec4 result;           // la couleur trouvée ; au-delà de 1, elle éblouit

#include "frame.glsl"                           // eye, time, sun, ambient...
layout(set = 0, binding = 1) uniform sampler2DShadow shadows;
layout(set = 0, binding = 2) uniform sampler2D around;      // ce qui entoure la scène, en lumière
layout(set = 0, binding = 3) uniform sampler2D behind;      // ce qui est derrière un verre
struct Lamp { vec3 place; float power; vec3 color; float unused; };
layout(set = 0, binding = 4, std430) readonly buffer Lamps { Lamp lamps[]; };
layout(set = 1, binding = 0) uniform sampler2D picture;     // l'image collée : texture(picture, spot)
layout(push_constant) uniform Values { float values[16]; };     // vos nombres : waves.values = [2, 0.5];

vec2 matterHere = material.xy;                  // à quel point c'est du métal, et rugueux, à cet endroit
vec3 lightHere = extra.rgb;                     // la lumière que cet endroit ajoute

// Vers où regarde la surface, du côté que l'on voit.
vec3 facing() {
    vec3 n = normalize(normal);
    vec3 plane = cross(dFdx(place), dFdy(place));
    if (dot(plane, eye - place) < 0) { plane = -plane; }
    return dot(n, plane) < 0 ? -n : n;
}

// 1 si la lumière arrive jusqu'ici, 0 si quelque chose la cache.
float reached(vec3 n) {
    if (shadowStep == 0) { return 1; }
    float slope = 1 - max(dot(n, sun), 0);
    vec3 s = (toShadows * vec4(place + n * shadowStep * (1 + 2 * slope), 1)).xyz;
    if (abs(s.x) >= 1 || abs(s.y) >= 1) { return 1; }
    vec2 at = s.xy * 0.5 + 0.5;
    float depth = s.z - shadowStep / shadowDepth;
    float sum = 0;
    vec2 pixel = 1.0 / vec2(textureSize(shadows, 0));
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) { sum += textureLod(shadows, vec3(at + vec2(x, y) * pixel, depth), 0); }
    }
    return sum / 9;
}

// Ce que le brouillard laisse voir d'ici.
vec4 fogged(vec4 c) {
    if (fog == 0) { return c; }
    float left = exp(-fog * length(eye - place));
    return vec4(c.a == 0 ? c.rgb * left : mix(fogColor, c.rgb, left), c.a);     // une lueur, qui s'ajoute, ne fait que pâlir
}

// Ce qui entoure la scène dans cette direction, plus ou moins flou.
vec3 aroundIn(vec3 way, float rough) {
    vec2 at = vec2(atan(way.x, -way.z) / (2 * PI) + 0.5, acos(clamp(way.y, -1, 1)) / PI);
    float level = log2(max(length(fwidth(way)) * textureSize(around, 0).y / PI, 1));       // sur un bord, un pixel en reflète un grand morceau
    return textureLod(around, at, max(sqrt(rough) * (skyLevels - 2), min(level, skyLevels - 2))).rgb;
}

// La lumière qu'une surface polie renvoie vers nous, venant de `from` : le modèle de Cook et Torrance.
vec3 shineOf(vec3 n, vec3 toEye, vec3 from, float rough, vec3 mirror) {
    vec3 h = normalize(toEye + from);
    float nv = max(dot(n, toEye), 0.001), nl = max(dot(n, from), 0.0), nh = max(dot(n, h), 0.0);
    float a = max(rough * rough, 0.002);
    float d = nh * nh * (a * a - 1) + 1;
    float k = a / 2;
    float seen = 1 / ((nv * (1 - k) + k) * (nl * (1 - k) + k) * 4);
    vec3 f = mirror + (1 - mirror) * pow(1 - max(dot(h, toEye), 0), 5);
    return f * (a * a / (d * d) * seen * nl);
}

// Une lampe éclaire de moins en moins en s'éloignant : quatre fois moins deux fois plus loin.
float reachOf(Lamp l, vec3 to) { return l.power / (dot(to, to) + 0.01); }

// Une surface polie, en métal ou non, en verre ou non.
vec4 polished(vec3 base, vec3 n, float opacity) {
    vec3 toEye = normalize(eye - place);
    float metal = matterHere.x, rough = matterHere.y;
    vec3 mirror = mix(vec3(0.04), base, metal);
    vec3 matte = material.z > 0 ? vec3(0) : base * (1 - metal);
    float direct = max(dot(n, sun), 0) > 0 ? reached(n) * (1 - ambient) : 0;
    vec3 seen = (matte * max(dot(n, sun), 0) + shineOf(n, toEye, sun, max(rough, 0.05), mirror)) * direct * sunColor;
    for (int i = 0; i < int(lampCount); i++) {
        vec3 to = lamps[i].place - place;
        seen += (matte * max(dot(n, normalize(to)), 0) + shineOf(n, toEye, normalize(to), max(rough, 0.05), mirror)) * lamps[i].color * reachOf(lamps[i], to);
    }
    // Ce qui l'entoure, reflété. Une surface vue de biais reflète davantage : c'est ce que donnent ces nombres, dus à Karis.
    float nv = max(dot(n, toEye), 0);
    vec4 r = rough * vec4(-1, -0.0275, -0.572, 0.022) + vec4(1, 0.0425, 1.04, -0.04);
    float bias = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
    vec2 share = vec2(-1.04, 1.04) * bias + r.zw;
    vec3 back = reflect(-toEye, n);
    seen += aroundIn(back, rough) * backLight * (mirror * share.x + share.y);
    seen += matte * (hasSky == 1 ? aroundIn(n, 1) * backLight : vec3(ambient * (0.85 + 0.15 * n.y)));
    if (material.z > 0) {
        // À travers le verre, on voit ce qui est derrière là où sort le rayon, dévié en entrant.
        vec3 way = refract(-toEye, n, 1 / 1.45);
        vec4 at = toScreen * vec4(place + way * material.z * 2 * max(dot(-n, way), 0.1), 1);
        vec2 there = at.xy / max(at.w, 0.001) * 0.5 + 0.5;
        vec3 through = pow(textureLod(behind, clamp(there, 0.001, 0.999), rough * 6).rgb, vec3(2.2));
        vec2 edge = smoothstep(vec2(0), vec2(0.06), there) * smoothstep(vec2(0), vec2(0.06), 1 - there);
        if (hasSky == 1) { through = mix(aroundIn(way, rough) * backLight, through, edge.x * edge.y); }
        seen += through * base * (1 - (mirror.x + (1 - mirror.x) * pow(1 - nv, 5)));
        opacity = 1;
    }
    return vec4(pow(seen + lightHere, vec3(1 / 2.2)), opacity);
}

// Cette couleur, telle que la lumière et les ombres la montrent sur une surface qui regarde vers `n`.
vec4 lit(vec4 plain, vec3 n) {
    if (isLit == 0) { return fogged(vec4(material.w == 1 ? plain.rgb : pow(pow(plain.rgb, vec3(2.2)) * material.w, vec3(1 / 2.2)), plain.a)); }
    vec3 base = pow(plain.rgb, vec3(2.2));
    if (material.y >= 0) { return fogged(polished(base, n, plain.a)); }
    float direct = max(dot(n, sun), 0);
    if (direct > 0) { direct *= reached(n); }
    vec3 light = hasSky == 1 ? aroundIn(n, 1) * backLight : vec3(ambient * (0.85 + 0.15 * n.y));
    light += (1 - ambient) * direct * sunColor;
    for (int i = 0; i < int(lampCount); i++) {
        vec3 to = lamps[i].place - place;
        light += max(dot(n, normalize(to)), 0) * lamps[i].color * reachOf(lamps[i], to);
    }
    vec3 between = normalize(sun + normalize(eye - place));
    float gleam = direct * pow(max(dot(n, between), 0), 48) * 0.2;
    vec3 seen = pow(base * light + lightHere, vec3(1 / 2.2)) + gleam;
    return fogged(vec4(lampCount == 0 && hasSky == 0 ? min(seen, vec3(1)) : seen, plain.a));
}

// De même, sur la surface telle qu'elle est.
vec4 lit(vec4 plain) { return lit(plain, facing()); }
