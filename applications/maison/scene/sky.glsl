// Le ciel : ce que l'on voit dans cette direction quand la lumière du soleil traverse l'air. En lumière, et non en couleur d'écran : 1 est le blanc.
const vec3 AIR = vec3(5.8, 13.5, 33.1) * 0.001;         // ce que l'air dévie du rouge, du vert et du bleu, en un kilomètre
const vec3 OZONE = vec3(0.65, 1.88, 0.085) * 0.001;     // ce que l'ozone garde : sans lui, le ciel du soir serait vert
const float DUST = 0.004;                               // et ce que la poussière dévie de tout

// L'épaisseur d'air traversée en partant du sol vers cette hauteur dans le ciel, en kilomètres : mince en haut, énorme à l'horizon.
float airTo(float up, float height) {
    float degrees = 90 - degrees(asin(clamp(up, -1, 1)));
    return height / (max(up, 0) + 0.15 * pow(max(93.885 - degrees, 0.5), -1.253));
}

// Ce qu'il reste de la lumière du soleil quand elle arrive ici : rouge le soir, parce que l'air a gardé le bleu.
vec3 sunLeft(vec3 sun) { return exp(-AIR * airTo(sun.y, 8.4) * 0.6 - OZONE * airTo(sun.y, 16) - DUST * 1.1 * airTo(sun.y, 1.25)); }

// painter.gp calcule la même couleur, pour le brouillard.
vec3 skyColor(vec3 way, vec3 sun) {
    float up = max(way.y, 0);
    float high = airTo(up, 8.4), dusty = airTo(up, 1.25);
    vec3 left = pow(sunLeft(sun), vec3(1 - 0.75 * sqrt(up)));                         // plus haut, l'air est encore éclairé de face
    float toSun = dot(way, sun);
    float round = 0.0597 * (1 + toSun * toSun);
    float ahead = 0.0796 * (1 - 0.58) / pow(1.58 - 1.52 * toSun, 1.5) * 1.6;
    vec3 lost = AIR * high + DUST * dusty;
    vec3 sent = (AIR * high * round + DUST * dusty * ahead) / max(lost, vec3(0.00001));
    float day = smoothstep(-0.16, 0.12, sun.y);
    vec3 c = 26 * sent * (1 - exp(-lost)) * left * day;
    c = 1 - exp(-c * 0.9);                                                            // sans jamais dépasser le blanc
    c += vec3(0.004, 0.006, 0.014) * (1 - up * 0.5);                                  // la nuit n'est pas tout à fait noire
    if (way.y < 0) { c = mix(c, vec3(0.36, 0.34, 0.31) * (0.02 + day * (0.12 + 0.6 * max(sun.y, 0))), smoothstep(0, -0.015, way.y)); }
    return c;
}

// Le soleil lui-même, et sa lueur.
vec3 sunDisc(vec3 way, vec3 sun) {
    if (way.y < -0.02) { return vec3(0); }
    return sunLeft(sun) * 40 * smoothstep(0.99985, 0.99993, dot(way, sun)) * smoothstep(-0.05, 0.0, sun.y);
}

// La place d'une direction sur une image qui fait le tour, et le contraire.
vec2 aroundSpot(vec3 way) { return vec2(atan(way.x, -way.z) / 6.28318530718 + 0.5, acos(clamp(way.y, -1, 1)) / 3.14159265359); }
vec3 aroundWay(vec2 spot) {
    float a = (spot.x - 0.5) * 6.28318530718, b = spot.y * 3.14159265359;
    return vec3(sin(a) * sin(b), cos(b), -cos(a) * sin(b));
}
