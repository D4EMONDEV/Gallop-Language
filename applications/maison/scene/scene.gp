// De la 3D simple, dessinée par la carte graphique dans une fenêtre de Gallop.
//
//     let w = Window("Cube", 800, 600);
//     let s = Scene(w);
//     while (w.isOpen()) {
//         s.camera(3, 2, 5);
//         s.box(0, 0, 0, 1, Color.Orange).turn(clock() * 40);
//         s.draw();
//         w.show();
//     }
//
// x va vers la droite, y vers le haut et z vers nous. Les angles sont en degrés.
import painter;
import shapes;
import objects;
import gltf;
import prepare;
import card;

// La carte graphique ne répond pas, ou un fichier ne convient pas. « message » en donne la raison.
exception SceneError { message: string; }

// Ce que l'on voit d'un endroit. Tout se redessine à chaque image, comme dans une fenêtre : des formes, puis draw().
class Scene {
    var background: Color = rgb(30, 34, 46);    // derrière tout le reste
    var viewAngle: double = 50;                 // ce que la caméra voit de haut en bas, en degrés ; plus petit, elle rapproche
    var ambient: double = 0.35;                 // la part de lumière qui reste à l'ombre, de 0 à 1
    var hasShadows: bool = true;                // les formes se font de l'ombre
    var hasSky: bool = false;                   // un vrai ciel, dont la couleur suit la hauteur du soleil : light(1, 0.1, 0) le couche
    var fog: double = 0;                        // du brouillard : 0.02 en met un peu, 0.2 cache tout à vingt pas
    var halo: double = 0.5;                     // de combien déborde ce qui est plus clair que le blanc ; 0 ne laisse rien déborder
    var exposure: double = 1;                   // comme pour une photo : 5 éclaire ce qui est sombre, et le blanc reste blanc ; 0.5 assombrit tout
    var sunSize: double = 3;                    // pour trace() : la largeur du soleil, en degrés. Plus il est grand, plus les ombres sont douces ; 0 les rend nettes
    var lens: double = 0;                       // pour trace() : la largeur de l'objectif. À 0.1, ce qui est plus près ou plus loin que ce que l'on vise est flou
    private let canvas: Canvas;
    private let painter: Painter;
    private let start: double;
    private let cube: Model = cubeModel();
    private let ball: Model = ballModel();
    private let tube: Model = tubeModel();
    private let horn: Model = hornModel();
    private let sheet: Model = sheetModel(1);
    private var fine: Model? = null;            // le même, en petits carreaux : il se plie
    private var panorama: Image? = null;
    private var lamps: Lamp[] = [];
    private var solids: Solid[] = [];
    private var eye: Vector = at(3, 2, 5);
    private var target: Vector = at(0, 0, 0);
    private var sun: Vector = at(-0.6, 1, 0.5);

    // Une scène qui se dessine dans cette fenêtre, ou sur ce dessin.
    constructor(canvas: Canvas) {
        this.canvas = canvas;
        painter = Painter();
        start = clock();
    }

    // Place la caméra ici, tournée vers le milieu de la scène, (0, 0, 0).
    method camera(x: double, y: double, z: double) { camera(x, y, z, 0, 0, 0); }

    // Place la caméra ici, tournée vers cet autre endroit.
    method camera(x: double, y: double, z: double, toX: double, toY: double, toZ: double) {
        eye = at(x, y, z);
        target = at(toX, toY, toZ);
    }

    // La lumière vient de ce côté, de très loin, comme celle du soleil : light(0, 1, 0) l'envoie d'en haut.
    method light(x: double, y: double, z: double) { sun = at(x, y, z); }

    // Une lampe, à cet endroit, jusqu'au prochain draw(). `power` est sa force à un pas d'elle : deux fois plus loin, elle éclaire quatre fois moins.
    // Elle ne se voit pas elle-même, et ne fait pas d'ombre.
    method lamp(x: double, y: double, z: double, power: double, color: Color) { lamps.push(Lamp { x: x, y: y, z: z, power: power, color: color }); }

    // Entoure la scène de cette image, deux fois plus large que haute, qui fait le tour : une photo à 360 degrés. null l'enlève.
    method surround(image: Image?) { panorama = image; }

    // Un cube, dont (x, y, z) est le centre.
    method(Solid) box(x: double, y: double, z: double, size: double, color: Color) { return add(cube, x, y, z, size, size, size, color); }

    // Une boîte de cette largeur, de cette hauteur et de cette profondeur.
    method(Solid) box(x: double, y: double, z: double, width: double, height: double, depth: double, color: Color) {
        return add(cube, x, y, z, width, height, depth, color);
    }

    // Une boule, dont (x, y, z) est le centre.
    method(Solid) sphere(x: double, y: double, z: double, radius: double, color: Color) {
        let s = add(ball, x, y, z, radius, radius, radius, color);
        s.isBall = true;
        return s;
    }

    // Un cylindre debout, dont (x, y, z) est le centre.
    method(Solid) cylinder(x: double, y: double, z: double, radius: double, height: double, color: Color) {
        return add(tube, x, y, z, radius, height, radius, color);
    }

    // Un cône, la pointe en haut. (x, y, z) est au milieu de sa hauteur.
    method(Solid) cone(x: double, y: double, z: double, radius: double, height: double, color: Color) {
        return add(horn, x, y, z, radius, height, radius, color);
    }

    // Un rectangle posé à plat, sans épaisseur : un sol, de l'eau.
    method(Solid) plane(x: double, y: double, z: double, width: double, depth: double, color: Color) {
        let s = add(sheet, x, y, z, width, 1, depth, color);
        s.fine = () => { let f = fine ?? sheetModel(200); fine = f; return f; };
        return s;
    }

    // Tous les points d'une liste de la carte : quatre nombres chacun, x, y, z, et de combien il est plus grand que les autres, 1 d'ordinaire. À 0, il ne
    // se voit pas. Ce sont de petites boules de ce rayon ; avec glow(), des lueurs qui s'ajoutent.
    method(Solid) points(places: CardList, radius: double, color: Color) { return cloud(places, null, 0, 0, radius, color); }

    // De même, chacun avec sa couleur : quatre nombres de 0 à 1, rouge, vert, bleu et opacité.
    method(Solid) points(places: CardList, radius: double, colors: CardList) { return cloud(places, colors, 0, 0, radius, Color.White); }

    // Les mêmes points, rangés en lignes de `columns`, et tendus comme une toile : un drapeau, la mer.
    method(Solid) surface(places: CardList, columns: int, color: Color) { return cloud(places, null, columns, places.length / 4 / max(columns, 1), 0, color); }
    method(Solid) surface(places: CardList, columns: int, colors: CardList) { return cloud(places, colors, columns, places.length / 4 / max(columns, 1), 0, Color.White); }

    private method(Solid) cloud(places: CardList, colors: CardList?, columns: int, rows: int, size: double, color: Color) {
        if (places.length < 4) { throw SceneError { message: "un point prend quatre nombres : x, y, z et sa taille" }; }
        if (colors != null && colors.length < places.length / 4 * 4) { throw SceneError { message: "il faut quatre nombres de couleur par point : ${places.length / 4 * 4}, et non ${colors.length}" }; }
        if (columns != 0 && (columns < 2 || rows < 2)) { throw SceneError { message: "une toile a au moins 2 colonnes et 2 lignes, et non ${columns} et ${rows}" }; }
        let s = add(sheet, 0, 0, 0, 1, 1, 1, color);
        s.cloud = Cloud { places: places, colors: colors, columns: columns, rows: rows, size: size };
        return s;
    }

    // Un modèle, à cet endroit et à sa taille.
    method(Solid) model(model: Model, x: double, y: double, z: double) { return add(model, x, y, z, 1, 1, 1, Color.White); }

    // Un modèle, agrandi `size` fois.
    method(Solid) model(model: Model, x: double, y: double, z: double, size: double) { return add(model, x, y, z, size, size, size, Color.White); }

    private method(Solid) add(model: Model, x: double, y: double, z: double, width: double, height: double, depth: double, color: Color) {
        let s = Solid { model: model, x: x, y: y, z: z, width: width, height: height, depth: depth, color: color };
        solids.push(s);
        return s;
    }

    // Dessine tout ce qui a été ajouté depuis la dernière fois. Le reste, comme un texte ou un bouton, se dessine ensuite, par-dessus.
    method draw() { finish((view, all, width, height) => painter.draw(view, all, width, height)); }

    // Dessine de même, mais en suivant la lumière rayon par rayon, avec ses rebonds : ombres douces, reflets et verre exacts, objets qui s'éclairent entre eux.
    // C'est bien plus long. Tant que rien ne bouge, chaque appel ajoute un rayon par pixel, et l'image se précise ; elle est belle vers 100, nette vers 1000.
    // Donne le nombre de rayons déjà suivis.
    method(int) trace() { return trace(1); }

    // De même, avec autant de rayons d'un coup : trace(500), puis save(), pour une belle image.
    method(int) trace(rays: int) {
        finish((view, all, width, height) => painter.trace(view, all, width, height, max(rays, 1), null));
        return painter.rays();
    }

    // De même, mais rend la main au bout de ce temps, en secondes, même au milieu d'un rayon : une fenêtre qui prépare une grande image répond toujours.
    // L'image change à chaque rayon entier.
    method(int) traceFor(seconds: double) {
        finish((view, all, width, height) => painter.trace(view, all, width, height, 1000000, max(seconds, 0)));
        return painter.rays();
    }

    private method finish(how: (View, Solid[], int, int) => int[]) {
        let all = solids;
        let lit = lamps;
        solids = [];
        lamps = [];
        let width = canvas.realWidth();
        let height = canvas.realHeight();
        let view = View { eye: eye, target: target, angle: viewAngle, sun: sun, ambient: max(0, min(ambient, 1)), hasShadows: hasShadows,
            background: background, time: clock() - start, hasSky: hasSky && panorama == null, panorama: panorama, fog: fog, halo: max(0, halo), exposure: max(0, exposure), lamps: lit,
            sunSize: max(0, min(sunSize, 90)), lens: max(0, lens) };
        canvas.setPixels(how(view, all, width, height), width, height);
    }

    // Une image collée sur une forme est donnée à la carte la première fois. Si elle a changé depuis, ceci la lui redonne.
    method refresh(image: Image) { painter.forget(image); }
}

// Une forme ajoutée à une scène. Ce que l'on change ici vaut jusqu'au prochain draw().
class Solid {
    let model: Model;
    var x: double;
    var y: double;
    var z: double;
    var width: double;
    var height: double;
    var depth: double;
    var color: Color;
    var turnX: double = 0;
    var turnY: double = 0;
    var turnZ: double = 0;
    var picture: Image? = null;
    var across: double = 1;
    var down: double = 1;
    var isLit: bool = true;
    var light: double = 1;              // sa force, s'il brille
    var metallic: double = 0;           // en métal : de 0 à 1
    var rough: double = -1;             // de 0, un miroir, à 1, tout mat ; -1 pour une matière ordinaire
    var glassy: double = -1;            // en verre : à quel point il est dépoli, ou -1
    var paint: Shader? = null;
    var mover: Shader? = null;
    var cloud: Cloud? = null;           // des points de la carte, au lieu d'un modèle
    var fine: (() => Model)? = null;
    var isBall: bool = false;           // une boule parfaite
    let plays: Play[] = [];             // ce que fait un personnage

    // La tourne sur elle-même, comme une toupie, dans le sens inverse d'une montre si on la voit d'en haut.
    method(Solid) turn(angle: double) { return turn(0, angle, 0); }

    // La tourne autour des trois axes : penchée vers nous, puis sur elle-même, puis sur le côté.
    method(Solid) turn(x: double, y: double, z: double) {
        turnX = x;
        turnY = y;
        turnZ = z;
        return this;
    }

    // Colle cette image dessus. Sa couleur s'y mélange : il faut Color.White pour garder celles de l'image.
    method(Solid) cover(image: Image) { return cover(image, 1, 1); }

    // Colle cette image, répétée autant de fois en largeur et en hauteur : un carrelage.
    method(Solid) cover(image: Image, across: double, down: double) {
        picture = image;
        this.across = across;
        this.down = down;
        return this;
    }

    // Elle garde sa couleur partout, sans lumière ni ombre : un soleil, un ciel.
    method(Solid) glow() { isLit = false; return this; }

    // De même, et bien plus clair que le blanc : cette lumière déborde autour d'elle. glow(1) est glow().
    method(Solid) glow(power: double) { light = max(0, power); return glow(); }

    // En métal : sa couleur teinte ce qui s'y reflète. `rough` va de 0, un miroir, à 1, tout mat.
    method(Solid) metal() { return metal(0.2); }
    method(Solid) metal(rough: double) { metallic = 1; this.rough = max(0, min(rough, 1)); return this; }

    // Polie ou vernie : elle garde sa couleur, et brille par-dessus.
    method(Solid) polish() { return polish(0.1); }
    method(Solid) polish(rough: double) { metallic = 0; this.rough = max(0, min(rough, 1)); return this; }

    // En verre : on voit au travers, un peu dévié, et teinté par sa couleur. `rough` le dépolit.
    method(Solid) glass() { return glass(0); }
    method(Solid) glass(rough: double) { glassy = max(0, min(rough, 1)); return this; }

    // Un personnage fait ce mouvement : `time` dit où il en est, en secondes, et le mouvement recommence quand il est fini. play("Walk", clock())
    method(Solid) play(name: string, time: double) { return add(name, time, 1, false); }

    // De même, une seule fois : à la fin, il garde la dernière pose. Un saut, une chute.
    method(Solid) playOnce(name: string, time: double) { return add(name, time, 1, true); }

    // Mêle ce mouvement au précédent, de cette part : de 0, il ne se voit pas, à 1, il n'y a que lui. De la marche à la course, sans à-coup.
    method(Solid) mix(name: string, time: double, share: double) { return add(name, time, max(0, min(share, 1)), false); }

    private method(Solid) add(name: string, time: double, share: double, isOnce: bool) {
        let k = model.skeleton ?? throw SceneError { message: "ce modèle n'a aucun mouvement" };
        plays.push(Play { what: k.named(name), time: time, share: share, isOnce: isOnce });
        return this;
    }

    // Ce shader calcule sa couleur ; ou, si c'est un shader de coins (« .vert »), la déforme. L'un n'empêche pas l'autre.
    method(Solid) shader(shader: Shader) {
        if (!shader.moves) { paint = shader; return this; }
        if (cloud != null) { throw SceneError { message: "les points d'une liste se déplacent par un calcul, et non par un shader" }; }
        if (model.skeleton != null) { throw SceneError { message: "un modèle animé suit ses os : un shader de coins ne peut pas le déformer aussi" }; }
        mover = shader;
        return this;
    }
}

// Ce que dessinent points(...) et surface(...).
class Cloud {
    let places: CardList;
    let colors: CardList?;
    let columns: int;                   // 0 pour des points
    let rows: int;
    let size: double;
}

// Une partie d'un modèle, avec sa couleur et son image.
class Part {
    let first: int;                     // ses coins, dans `faces`
    let count: int;
    let color: Color;
    let picture: Image?;
    let metallic: double = 0;           // voir Solid
    let rough: double = -1;
    let glassy: double = -1;
    let isLit: bool = true;
    let shine: Vector = Vector { x: 0, y: 0, z: 0 };        // la lumière qu'elle ajoute
    let relief: Image? = null;          // d'autres images : vers où se penche chaque pixel,
    let matter: Image? = null;          // s'il est rugueux ou en métal,
    let lights: Image? = null;          // et ce qui y brille
}

// Un objet fait de triangles. loadModel en lit un dans un fichier, makeModel en fait un.
class Model {
    let corners: float[];               // 8 nombres par coin : sa place, vers où il regarde, et sa place sur l'image
    let faces: int[];                   // trois numéros de coins par triangle
    let parts: Part[];
    let width: double;                  // la place qu'il prend, à sa taille
    let height: double;
    let depth: double;
    let reach: double;                  // de (0, 0, 0) au plus loin de ses coins
    let isRich: bool;                   // une de ses parties est en métal, polie ou brillante
    let bones: float[];                 // pour un modèle animé, 8 nombres par coin : quatre os, et la force de chacun
    let skeleton: Skeleton?;

    constructor(corners: float[], faces: int[], parts: Part[], bones: float[], skeleton: Skeleton?) {
        this.corners = corners;
        this.faces = faces;
        this.parts = parts;
        this.bones = bones;
        this.skeleton = skeleton;
        let pose: float[] = [];
        skeleton?.pose([], pose);
        var low = at(0, 0, 0);
        var high = low;
        var far = 0.0;
        for (let i in 0..<corners.length by 8) {
            let p = posed(at(double(corners[i]), double(corners[i + 1]), double(corners[i + 2])), i, bones, pose);
            let x = p.x; let y = p.y; let z = p.z;
            if (i == 0) { low = at(x, y, z); high = low; }
            low = at(min(low.x, x), min(low.y, y), min(low.z, z));
            high = at(max(high.x, x), max(high.y, y), max(high.z, z));
            far = max(far, x * x + y * y + z * z);
        }
        width = high.x - low.x;
        height = high.y - low.y;
        depth = high.z - low.z;
        reach = sqrt(far) * (if (skeleton == null) 1 else 1.5);         // un bras levé dépasse la pose de départ
        isRich = parts.any(p => p.rough >= 0 || p.shine.size() > 0);
    }

    // Ses coins, là où les os de cette pose les tirent.
    method(float[]) posedCorners(pose: float[]) {
        let all = corners.copy();
        for (let i in 0..<corners.length by 8) {
            let p = at(double(corners[i]), double(corners[i + 1]), double(corners[i + 2]));
            let side = at(double(corners[i + 3]), double(corners[i + 4]), double(corners[i + 5]));
            let q = posed(p, i, bones, pose);
            let n = posed(p.plus(side), i, bones, pose).minus(q).unit(side);
            for (let k, x in [q.x, q.y, q.z, n.x, n.y, n.z]) { all[i + k] = float(x); }
        }
        return all;
    }

    // Les mouvements d'un modèle animé, dans l'ordre du fichier : ["Idle", "Walk", "Run"]. Aucun pour les autres.
    method(string[]) animations() { return skeleton?.names() ?? []; }

    // La durée de ce mouvement, en secondes.
    method(double) duration(name: string) { return (skeleton ?? throw SceneError { message: "ce modèle n'a aucun mouvement" }).named(name).length; }

    // La moitié de son côté le plus mince, agrandi ainsi : ce qu'un rayon traverse, s'il est en verre.
    method(double) thickness(x: double, y: double, z: double) { return min(abs(x) * width, min(abs(y) * height, abs(z) * depth)) / 2; }
}

// Où les os de cette pose tirent ce coin.
private method(Vector) posed(p: Vector, corner: int, bones: float[], pose: float[]) {
    if (bones.length == 0) { return p; }
    var sum = at(0, 0, 0);
    for (let k in corner..<corner + 4) {
        let pull = double(bones[k + 4]);
        if (pull == 0) { continue; }
        let m = int(double(bones[k])) * 12;
        let line = (i: int) => double(pose[m + i]) * p.x + double(pose[m + i + 1]) * p.y + double(pose[m + i + 2]) * p.z + double(pose[m + i + 3]);
        sum = sum.plus(at(line(0), line(4), line(8)).times(pull));
    }
    return sum;
}

// L'objet de ce fichier, fait avec Blender ou un autre logiciel de 3D : .glb ou .gltf, avec ses matières, ses os et ses mouvements ; ou .obj, avec les
// couleurs et les images de son fichier .mtl.
method(Model) loadModel(path: string) { return if (path.toLower().endsWith(".glb") || path.toLower().endsWith(".gltf")) readScene(path) else readObject(path); }

// Un objet fait par le programme : trois nombres par coin, x, y et z, et trois coins par triangle.
method(Model) makeModel(points: double[]) { return makeModel(points, [0.0; points.length / 9 * 6]); }

// De même, avec la place de chaque coin sur l'image que l'on collera dessus : deux nombres, 0 et 0 pour son coin en haut à gauche, 1 et 1 pour celui
// en bas à droite. Au-delà, l'image recommence : un carrelage.
method(Model) makeModel(points: double[], spots: double[]) {
    if (points.length % 9 != 0) { throw SceneError { message: "makeModel veut 9 nombres par triangle, et en reçoit ${points.length} en tout" }; }
    if (spots.length != points.length / 9 * 6) {
        throw SceneError { message: "makeModel veut deux nombres par coin pour l'image, ${points.length / 9 * 6} en tout, et non ${spots.length}" };
    }
    let b = Builder { };
    for (let i in 0..<points.length by 9) {
        let p = (k: int) => at(points[i + k], points[i + k + 1], points[i + k + 2]);
        let side = p(3).minus(p(0)).cross(p(6).minus(p(0))).unit(at(0, 1, 0));
        for (let k in 0..6 by 3) { b.faces.push(b.corner(p(k), side, spots[(i + k) / 3 * 2], spots[(i + k) / 3 * 2 + 1])); }
    }
    return b.finish();
}

// Un petit programme de la carte graphique, qui calcule la couleur de chaque point d'une forme, ou la place de ses coins. Il s'écrit en GLSL : voir le README.
class Shader {
    let code: int[];
    let moves: bool = false;            // il place des coins
    var values: double[] = [];          // jusqu'à 16 nombres, qu'il lit dans « values »
}

// Le shader de ce fichier. Un fichier .spv est prêt ; un autre est d'abord préparé par la commande « glslc », qu'il faut avoir installée.
method(Shader) loadShader(path: string) {
    let code = prepared(path, if (path.endsWith(".vert")) "vertex" else "fragment");
    let stage = stageOf(code);
    if (stage != 0 && stage != 4) { throw SceneError { message: "« ${path} » n'est ni un shader de couleur, ni un shader de coins" }; }
    return Shader { code: code, moves: stage == 0 };
}
