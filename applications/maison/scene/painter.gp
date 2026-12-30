// Dessiner les solides d'une scène avec la carte graphique. Ce fichier sert à scene.gp : un programme n'en a pas besoin.
import scene;
import card;
import vulkan;
import rays;

struct Vector {
    x: double; y: double; z: double;

    method(Vector) plus(v: Vector) { return Vector { x: x + v.x, y: y + v.y, z: z + v.z }; }
    method(Vector) minus(v: Vector) { return Vector { x: x - v.x, y: y - v.y, z: z - v.z }; }
    method(Vector) times(k: double) { return Vector { x: x * k, y: y * k, z: z * k }; }
    method(double) dot(v: Vector) { return x * v.x + y * v.y + z * v.z; }
    method(Vector) cross(v: Vector) { return Vector { x: y * v.z - z * v.y, y: z * v.x - x * v.z, z: x * v.y - y * v.x }; }
    method(double) size() { return sqrt(dot(this)); }
    // De longueur 1. Un vecteur nul devient `other`.
    method(Vector) unit(other: Vector) { let s = size(); return if (s > 1e-12) times(1 / s) else other; }
}

method(Vector) at(x: double, y: double, z: double) { return Vector { x: x, y: y, z: z }; }

private let NEAREST = 0.02;                 // rien n'est dessiné plus près de la caméra
private let SHADOW_SIDE = 2048;             // la taille de l'image des ombres
private let AROUND_SIDE = 512;              // celle de ce qui entoure la scène, deux fois moins haute
private let MOST_ROUND = 20000;             // au-delà, l'ombre de chaque point est un carré
private let IDLE = 600;                     // un modèle ou une image qui ne sert plus quitte la carte après autant de dessins

// Ce qu'il faut savoir pour dessiner une scène.
struct View {
    eye: Vector; target: Vector; angle: double;
    sun: Vector; ambient: double; hasShadows: bool;
    background: Color; time: double;
    hasSky: bool; panorama: Image?;
    fog: double; halo: double; exposure: double;
    lamps: Lamp[];
    sunSize: double; lens: double;          // pour trace() seulement
}

struct Lamp { x: double; y: double; z: double; power: double; color: Color; }

// Un modèle dans la mémoire de la carte.
private class Mesh {
    let corners: Store;
    let faces: Store;
    let bones: Store?;
    let id: int;
    var last: int = 0;

    constructor(card: Card, corners: float[], faces: int[], bones: float[], id: int) {
        this.corners = Store(card, max(corners.length, 1) * 4, FOR_CORNERS, Home.Written);
        this.corners.put(corners, 0);
        this.faces = Store(card, max(faces.length, 1) * 4, FOR_FACES, Home.Written);
        this.faces.putInts(faces, 0);
        this.bones = if (bones.length == 0) null else Store(card, bones.length * 4, FOR_CORNERS, Home.Written);
        this.bones?.put(bones, 0);
        this.id = id;
    }
}

// Une image dans la mémoire de la carte.
private class Skin {
    let sheet: Sheet;
    let sampler: Kept;
    let id: int;
    let isClear: bool;                      // on voit à travers par endroits
    let isCut: bool;                        // elle a des trous bien nets : chaque pixel y est, ou n'y est pas
    var last: int = 0;

    constructor(card: Card, sampler: Kept, width: int, height: int, pixels: int[], id: int) {
        var levels = 1;
        while (max(width, height) >> levels > 0) { levels++; }
        let s = Sheet(card, width, height, COLORS, TO_LOOK | TO_COPY, 1, levels);
        sheet = s;
        let store = Store(card, pixels.length * 4, FOR_COPY, Home.Written);
        store.putInts(pixels, 0);
        card.run(o => o.fill(s, store));
        this.sampler = sampler;
        let hasHoles = pixels.any(p => p >>> 24 < 255);
        let isNet = hasHoles && pixels.all(p => p >>> 24 is 0 or 255);
        isCut = isNet;
        isClear = hasHoles && !isNet;
        this.id = id;
    }
}

// Ce qui habille une partie : son image, son relief, sa matière et ce qui y brille.
private class Dress {
    let table: Table;
    let skins: Skin[];
    let isClear: bool;
    let isCut: bool;
    let id: int;
}

// Une partie d'un solide, à dessiner.
private class Piece {
    let solid: Solid;
    let model: Model;
    let part: int;
    let dress: Dress;
    let bone: int;                          // le premier de ses os dans cette image, ou -1
    let isClear: bool;
}

// Une façon de dessiner : le shader qui place les coins, et celui qui les colorie.
private class Paint {
    let pipeline: Kept;
    let shadow: Kept;
    let place: Kept;
    let from: From;
    var holes: Kept? = null;                // l'ombre d'une image trouée
    let id: int;
}

// Un shader, celui du paquet ou un autre.
private class Tool {
    let shader: Kept;
    let id: int;
}

// La table des listes d'un nuage de points ou d'une toile.
private class Listing {
    let table: Table;
    let colors: CardList?;
    var last: int = 0;
}

// Des solides pareils, dessinés d'un seul ordre.
private class Batch {
    let mesh: Mesh?;
    let lists: Table?;                      // des points n'ont pas de modèle, mais une liste
    let isRound: bool = false;              // leur ombre aussi : voir points.vert
    let dress: Dress;
    let paint: Paint;
    let first: int = 0;                     // ses coins
    let corners: int;
    let values: float[];                    // les nombres du shader qui colorie, puis de celui qui place
    let moves: float[];
    let hides: bool;                        // sinon, on voit à travers
    let shades: bool;                       // il fait de l'ombre
    let data: float[] = [];
    var count: int = 0;
    var firstSolid: int = 0;
}

// Là où la carte dessine. Il en faut une autre quand la fenêtre change de taille.
private class Easel {
    let width: int;
    let height: int;
    let colors: Sheet;
    let depths: Sheet;
    let drawn: Sheet;                       // l'image finie
    let halo: Sheet;                        // ce qui y éblouit
    let result: Store;                      // la même, rangée comme Canvas la veut
    let table: Table;
    let haloTable: Table;
    var behind: Sheet? = null;              // ce que l'on voit à travers un verre
    let pixels: int[] = [];

    constructor(card: Card, form: Kept, haloForm: Kept, sampler: Kept, width: int, height: int) {
        this.width = width;
        this.height = height;
        colors = Sheet(card, width, height, LIGHTS, TO_DRAW, SAMPLES, 1);
        depths = Sheet(card, width, height, DEPTHS, TO_MEASURE, SAMPLES, 1);
        let d = Sheet(card, width, height, LIGHTS, TO_DRAW | TO_LOOK | TO_COPY | TO_WRITE, 1, 1);
        drawn = d;
        var levels = 1;
        while (min(width, height) >> (levels + 4) > 0 && levels < 7) { levels++; }
        let h = Sheet(card, (width + 3) / 4, (height + 3) / 4, LIGHTS, TO_WRITE | TO_LOOK | TO_COPY, 1, levels);
        halo = h;
        let r = Store(card, width * height * 8, FOR_NUMBERS, Home.Read);
        result = r;
        table = Table(card, form, [Given.Picture(d, sampler), Given.Bytes(NUMBERS, r), Given.Picture(h, sampler)]);
        haloTable = Table(card, haloForm, [Given.Picture(d, sampler), Given.Blank(h)]);
        for (let i in 0..<width * height) { pixels.push(0); }
    }
}

class Painter {
    private let card: Card;
    private var easel: Easel? = null;
    private let shadows: Sheet;
    private let around: Sheet;              // ce qui entoure la scène
    private var aroundNow: string = "";
    private let frame: Store;
    private var solids: Store;
    private var lamps: Store;
    private var bones: Store;

    private let frameForm: Kept;
    private let skinForm: Kept;
    private let listForm: Kept;
    private let paintForms: Kept;
    private let packForm: Kept;
    private let packForms: Kept;
    private let haloForm: Kept;
    private let haloForms: Kept;
    private let aroundForms: Kept;
    private let pack: Kept;
    private let halo: Kept;
    private let surroundings: Kept;
    private let aroundForm: Kept;
    private var tracer: Tracer? = null;
    private var traced: Easel? = null;      // là où est sa dernière image
    private let back: Kept;
    private var frameTable: Table? = null;
    private let smooth: Kept;
    private let rough: Kept;
    private let edge: Kept;
    private let circle: Kept;
    private let compare: Kept;

    private let blank: Skin;
    private var dresses: Dress[string] = [];
    private var meshes: Mesh[Model] = [];
    private var skins: Skin[Image] = [];
    private var tools: Tool[string] = [];
    private var own: Tool[Shader] = [];
    private var paints: Paint[string] = [];
    private var listings: Listing[CardList] = [];
    private var ids: int = 0;
    private var frames: int = 0;
    private var poses: float[] = [];

    constructor() {
        let c = Card.get();
        card = c;
        shadows = Sheet(c, SHADOW_SIDE, SHADOW_SIDE, DEPTHS, TO_MEASURE | TO_LOOK, 1, 1);
        around = Sheet(c, AROUND_SIDE, AROUND_SIDE / 2, LIGHTS, TO_WRITE | TO_LOOK | TO_COPY, 1, 9);
        frame = Store(c, 56 * 4, FOR_FRAME, Home.Written);
        solids = Store(c, 100 * SOLID_SIZE, FOR_CORNERS, Home.Written);
        lamps = Store(c, 16 * 32, FOR_NUMBERS, Home.Written);
        bones = Store(c, 64 * 48, FOR_NUMBERS, Home.Written);

        let bothSides = 0x31;               // les coins et les couleurs s'en servent, et le lancer de rayons
        let ff = c.form([FRAME, LOOK, LOOK, LOOK, NUMBERS, NUMBERS], bothSides);
        frameForm = ff;
        let k = c.form([LOOK, LOOK, LOOK, LOOK], 0x30);
        skinForm = k;
        let lf = c.form([NUMBERS, NUMBERS], 1);
        listForm = lf;
        let forms = c.forms([ff, k, lf], [0x10, 0, 64, 1, 64, 64]);
        paintForms = forms;
        let pf = c.form([LOOK, NUMBERS, LOOK], 0x20);
        packForm = pf;
        let p = c.forms([pf], [0x20, 0, 8]);
        packForms = p;
        pack = c.computing(c.shader(readBytes(inside("shaders/pack.comp.spv"))!), p);
        let hf = c.form([LOOK, WRITE], 0x20);
        haloForm = hf;
        let h = c.forms([hf], []);
        haloForms = h;
        halo = c.computing(c.shader(readBytes(inside("shaders/halo.comp.spv"))!), h);
        let ar = c.form([WRITE, LOOK], 0x20);
        aroundForm = ar;
        let af = c.forms([ar], [0x20, 0, 32]);
        aroundForms = af;
        surroundings = c.computing(c.shader(readBytes(inside("shaders/around.comp.spv"))!), af);
        back = c.drawing(c.shader(readBytes(inside("shaders/back.vert.spv"))!), c.shader(readBytes(inside("shaders/back.frag.spv"))!), forms, From.Points, false, false);

        let sm = c.sampler(true);
        smooth = sm;
        rough = c.sampler(false);
        edge = c.edgeSampler(false);
        circle = c.edgeSampler(true);
        compare = c.shadowSampler();
        blank = Skin(c, sm, 1, 1, [0xFFFFFFFF], 0);
    }

    private method(int) nextId() { ids += 1; return ids; }

    // --- Les façons de dessiner ---

    private method(Tool) toolNamed(name: string) {
        if (let t = tools[name]) { return t; }
        let code = readBytes(match (name) {
            "solid.vert" => inside("shaders/solid.vert.spv");
            "solid.frag" => inside("shaders/solid.frag.spv");
            "bones.vert" => inside("shaders/bones.vert.spv");
            "points.vert" => inside("shaders/points.vert.spv");
            "points.frag" => inside("shaders/points.frag.spv");
            "holes.frag" => inside("shaders/holes.frag.spv");
            else => inside("shaders/surface.vert.spv");
        })!;
        let t = Tool { shader: card.shader(code), id: nextId() };
        tools[name] = t;
        return t;
    }

    // Un shader de l'utilisateur, prêt à servir.
    private method(Tool) toolOf(s: Shader) {
        if (let t = own[s]) { return t; }
        let t = Tool { shader: card.shader(s.code), id: nextId() };
        own[s] = t;
        return t;
    }

    private method(Paint) paintOf(s: Solid, isPosed: bool) {
        let cloud = s.cloud;
        let isPoints = cloud != null && cloud.columns == 0;
        let isAdded = isPoints && !s.isLit;
        let place = if (cloud != null) toolNamed(if (isPoints) "points.vert" else "surface.vert") else if (isPosed) toolNamed("bones.vert") else if (let m = s.mover) toolOf(m) else toolNamed("solid.vert");
        let color = if (let p = s.paint) toolOf(p) else toolNamed(if (isPoints) "points.frag" else "solid.frag");
        let key = "${place.id} ${color.id} ${isAdded}";
        if (let p = paints[key]) { return p; }
        let from = if (cloud != null) From.Points else if (isPosed) From.Bones else From.Model;
        let p = Paint { pipeline: card.drawing(place.shader, color.shader, paintForms, from, isAdded, false),
            shadow: card.drawing(place.shader, null, paintForms, from, false, true),
            place: place.shader, from: from, id: nextId() };
        paints[key] = p;
        return p;
    }

    private method(Skin) skinOf(i: Image?) {
        if (i == null) { return blank; }
        if (let s = skins[i]) { s.last = frames; return s; }
        if (max(i.width, i.height) > card.largest) {
            throw SceneError { message: "une image de ${i.width} x ${i.height} est trop grande pour la carte graphique : ${card.largest} au plus" };
        }
        let s = Skin(card, if (i.isSmooth) smooth else rough, i.width, i.height, i.pixels(), nextId());
        s.last = frames;
        skins[i] = s;
        return s;
    }

    private method(Dress) dressOf(s: Solid, part: Part) { return dressOf([s.picture ?? part.picture, part.relief, part.matter, part.lights]); }

    private method(Dress) dressOf(images: Image?[]) {
        let all = images.map(i => skinOf(i));
        let key = all.map(x => string(x.id)).join(" ");
        if (let d = dresses[key]) { return d; }
        let d = Dress { table: Table(card, skinForm, all.map(x => Given.Picture(x.sheet, x.sampler))), skins: all, isClear: all[0].isClear, isCut: all[0].isCut, id: nextId() };
        dresses[key] = d;
        return d;
    }

    private method(Mesh) meshOf(m: Model) {
        if (let x = meshes[m]) { x.last = frames; return x; }
        let x = Mesh(card, m.corners, m.faces, m.bones, nextId());
        x.last = frames;
        meshes[m] = x;
        return x;
    }

    private method(Table) listingOf(c: Cloud) {
        if (let l = listings[c.places] && l.colors == c.colors) { l.last = frames; return l.table; }
        let l = Listing { table: Table(card, listForm, [Given.Bytes(NUMBERS, c.places.store), Given.Bytes(NUMBERS, (c.colors ?? c.places).store)]), colors: c.colors };
        l.last = frames;
        listings[c.places] = l;
        return l.table;
    }

    // Oublie ce que la carte sait de cette image, qui a changé.
    method forget(i: Image) {
        if (let s = skins[i]) { dropDresses(s); }
        skins.remove(i);
        tracer?.forget(i);
        aroundNow = "";
    }
    private method dropDresses(s: Skin) { for (let key, d in dresses.copy()) { if (d.skins.any(x => x == s)) { dresses.remove(key); } } }

    // --- Dessiner ---

    private method(Easel) easelOf(width: int, height: int) {
        frames++;
        if (let e = easel) { if (e.width == width && e.height == height) { return e; } }
        easel = null;                       // sa mémoire est rendue avant d'en prendre une autre
        frameTable = null;
        if (max(width, height) > card.largest) { throw SceneError { message: "la carte graphique ne dessine pas une image de ${width} x ${height}" }; }
        let e = Easel(card, packForm, haloForm, edge, width, height);
        easel = e;
        return e;
    }

    private method(Table) tableFor(to: Easel) {
        let t = frameTable ?? Table(card, frameForm, [Given.Bytes(FRAME, frame), Given.Picture(shadows, compare), Given.Picture(around, circle),
            Given.Picture(to.behind ?? blank.sheet, edge), Given.Bytes(NUMBERS, lamps), Given.Bytes(NUMBERS, bones)]);
        frameTable = t;
        return t;
    }

    // Prépare ce qui entoure la scène, si ce n'est pas déjà fait.
    private method surround(o: Orders, view: View, paper: Dress) {
        let c = view.background;
        let hasBack = view.hasSky || view.panorama != null;
        let looks = view.sun.unit(at(0, 1, 0));
        let now = "${hasBack} ${view.hasSky} ${paper.id} ${looks} ${if (hasBack) "" else string(c)}";
        if (now == aroundNow) { return; }
        aroundNow = now;
        let kind = if (view.panorama != null) 2 else if (view.hasSky) 1 else 0;
        o.move(around, WRITTEN);
        o.use(COUNT, surroundings);
        o.give(COUNT, aroundForms, 0, Table(card, aroundForm, [Given.Blank(around), Given.Picture(paper.skins[0].sheet, circle)]));
        o.tell(aroundForms, 0x20, 0, [looks.x, looks.y, looks.z, kind, c.red() / 255.0, c.green() / 255.0, c.blue() / 255.0, 0].map(x => float(x)));
        o.compute(AROUND_SIDE / 8, AROUND_SIDE / 16);
        o.reduce(around);
    }

    // Ajoute le halo à l'image finie, et la range comme Canvas la veut.
    private method deliver(o: Orders, to: Easel, strength: double, exposure: double) {
        o.move(to.drawn, READY);
        if (strength > 0) {
            o.move(to.halo, WRITTEN);
            o.use(COUNT, halo);
            o.give(COUNT, haloForms, 0, to.haloTable);
            o.compute((to.halo.width + 7) / 8, (to.halo.height + 7) / 8);
            o.reduce(to.halo);
        } else { o.move(to.halo, READY); }
        o.use(COUNT, pack);
        o.give(COUNT, packForms, 0, to.table);
        o.tell(packForms, 0x20, 0, [float(strength), float(exposure)]);
        o.compute((to.width + 7) / 8, (to.height + 7) / 8);
        o.settle();
    }

    // Dessine ces solides dans une image de cette taille, et donne ses pixels.
    method(int[]) draw(view: View, all: Solid[], width: int, height: int) {
        let to = easelOf(width, height);
        if (traced == to) { traced = null; }
        poses = [];
        let glass = all.any(s => s.glassy >= 0 || s.model.parts.any(p => p.glassy >= 0));
        if (glass && to.behind == null) {
            var levels = 1;
            while (max(width, height) >> levels > 0 && levels < 8) { levels++; }
            to.behind = Sheet(card, width, height, LIGHTS, TO_LOOK | TO_COPY, 1, levels);
            frameTable = null;
        }

        let solid: Batch[] = [];
        let clear: Batch[] = [];
        sort(view, all, solid, clear);
        var count = 0;
        for (let b in solid + clear) { b.firstSolid = count; count += b.count; }
        if (count * SOLID_SIZE > solids.size) { solids = Store(card, count * 2 * SOLID_SIZE, FOR_CORNERS, Home.Written); }
        for (let b in solid + clear) { solids.put(b.data, b.firstSolid * SOLID_SIZE); }
        fill(view);

        let hasShadows = view.hasShadows && solid.any(b => b.shades);
        let hasBack = view.hasSky || view.panorama != null;
        frame.put(settings(view, all, hasShadows, width, height), 0);
        let table = tableFor(to);
        let c = view.background;
        let share = c.alpha() / 255.0;
        let color = [c.red() / 255.0 * share, c.green() / 255.0 * share, c.blue() / 255.0 * share, share];
        // Rien ne dépasse le blanc dans une scène toute simple : le halo n'a alors rien à faire.
        let hasHalo = hasBack || view.lamps.length > 0 || all.any(s => s.light > 1 || s.rough >= 0 || s.paint != null || s.model.isRich);
        let paper = dressOf([view.panorama, null, null, null]);
        card.run(o => {
            surround(o, view, paper);
            o.move(shadows, MEASURED);
            if (hasShadows) {
                o.begin(null, null, shadows, [], false, false);
                o.give(PAINT, paintForms, 0, table);
                for (let b in solid) { if (b.shades) { shade(o, b); } }
                o.end();
            }
            o.move(shadows, READY);
            o.move(to.colors, DRAWN);
            o.move(to.drawn, DRAWN);
            o.move(to.depths, MEASURED);
            if (let b = to.behind) { if (b.layout == 0) { o.fill(b, to.drawn); o.move(to.drawn, DRAWN); } }
            o.begin(to.colors, to.drawn, to.depths, color, false, !glass);
            o.give(PAINT, paintForms, 0, table);
            if (hasBack) {
                o.use(PAINT, back);
                o.hides(false);
                o.give(PAINT, paintForms, 1, paper.table);
                o.solids(solids);
                o.tell(paintForms, 0x10, 0, sixteen([if (view.panorama != null) 2 else 1]));
                o.scatter(3, 1, 0);
            }
            for (let b in solid) { color(o, b); }
            if (glass) {
                // Le verre montre ce qui vient d'être dessiné : il en faut une copie.
                o.end();
                o.fill(to.behind!, to.drawn);
                o.move(to.drawn, DRAWN);
                o.begin(to.colors, to.drawn, to.depths, color, true, true);
                o.give(PAINT, paintForms, 0, table);
            }
            for (let b in clear) { color(o, b); }
            o.end();
            deliver(o, to, if (hasHalo) view.halo else 0, view.exposure);
        });
        to.result.takeInts(to.pixels);
        if (frames % IDLE == 0) { clean(); }
        return to.pixels;
    }

    // De même, en suivant la lumière : ajoute `rays` rayons par pixel à ceux d'avant, tant que rien n'a changé ; ou, si `seconds` est donné, ce que l'on peut
    // suivre pendant ce temps.
    method(int[]) trace(view: View, all: Solid[], width: int, height: int, rays: int, seconds: double?) {
        let until = if (seconds == null) null else clock() + seconds;
        let to = easelOf(width, height);
        let t = tracer ?? Tracer(frameForm, skinForm);
        tracer = t;
        poses = [];
        fill(view);
        let given = settings(view, all, false, width, height);
        given[40] = float(if (view.hasShadows) 0 else -1);
        let c = view.background;
        let values = [c.red() / 255.0, c.green() / 255.0, c.blue() / 255.0, c.alpha() / 255.0, 0, view.sunSize * PI / 360, view.lens, view.target.minus(view.eye).size(),
            if (view.panorama != null) 2 else if (view.hasSky) 1 else 0, 0];
        // Tout ce qui change l'image, sauf l'heure.
        let looks = given.copy();
        looks[35] = 0;
        for (let x in values) { looks.push(float(x)); }
        for (let l in view.lamps) { for (let x in [l.x, l.y, l.z, l.power, l.color.red(), l.color.green(), l.color.blue()]) { looks.push(float(x)); } }
        let paper = dressOf([view.panorama, null, null, null]);
        looks.push(float(paper.id));
        t.prepare(all, looks, width, height, s => linesOf(s), to.drawn);
        frame.put(given, 0);
        let table = tableFor(to);
        card.run(o => {
            surround(o, view, paper);
            for (let s in [shadows, to.behind ?? blank.sheet]) { if (s.layout == 0) { o.move(s, READY); } }
        });
        let before = t.number;
        for (let i in 0..<rays) { if (!t.more(table, paper.table, values, until) || until != null && clock() >= until) { break; } }
        // Un rayon à moitié suivi ne se montre pas encore.
        if (t.number == 0) { return (0..<width * height).toArray().map(i => 0); }
        if (t.number == before && traced == to) { return to.pixels; }
        traced = to;
        card.run(o => { t.finish(o, to.drawn); deliver(o, to, view.halo, view.exposure); });
        to.result.takeInts(to.pixels);
        if (frames % IDLE == 0) { clean(); }
        return to.pixels;
    }
    method(int) rays() { return tracer?.number ?? 0; }

    // Les lampes et les os de cette image. Une réserve trop petite est remplacée, et la table avec elle.
    private method fill(view: View) {
        if (view.lamps.length * 32 > lamps.size) { lamps = Store(card, view.lamps.length * 64, FOR_NUMBERS, Home.Written); frameTable = null; }
        let all: float[] = [];
        for (let l in view.lamps) {
            let c = lightOf(l.color).times(l.power);
            for (let x in [l.x, l.y, l.z, 1, c.x, c.y, c.z, 0]) { all.push(float(x)); }
        }
        lamps.put(all, 0);
        if (poses.length * 4 > bones.size) { bones = Store(card, poses.length * 8, FOR_NUMBERS, Home.Written); frameTable = null; }
        bones.put(poses, 0);
    }

    private method shade(o: Orders, b: Batch) {
        if (b.dress.isCut) {
            let p = b.paint.holes ?? card.drawing(b.paint.place, toolNamed("holes.frag").shader, paintForms, b.paint.from, false, true);
            b.paint.holes = p;
            o.use(PAINT, p);
            o.give(PAINT, paintForms, 1, b.dress.table);
        } else { o.use(PAINT, b.paint.shadow); }
        show(o, b, true);
    }

    private method color(o: Orders, b: Batch) {
        o.use(PAINT, b.paint.pipeline);
        o.hides(b.hides);
        o.give(PAINT, paintForms, 1, b.dress.table);
        o.tell(paintForms, 0x10, 0, b.values);
        show(o, b, false);
    }

    private method show(o: Orders, b: Batch, isShadow: bool) {
        o.tell(paintForms, 1, 64, b.moves);
        if (let l = b.lists) {
            o.give(PAINT, paintForms, 2, l);
            o.solids(solids);
            o.scatter(if (isShadow && b.isRound) b.corners * 3 else b.corners, 1, b.firstSolid);
        } else if (let m = b.mesh) {
            o.corners(m.corners, solids, m.faces);
            if (let x = m.bones) { o.bones(x); }
            o.draw(b.first, b.corners, b.firstSolid, b.count);
        }
    }

    // Les solides pareils ensemble. Ceux que l'on voit à travers viennent à la fin, du plus loin au plus près, puis les lueurs, qui s'ajoutent.
    private method sort(view: View, all: Solid[], solid: Batch[], clear: Batch[]) {
        let groups: Batch[int] = [];
        let through: Piece[] = [];
        let glows: Piece[] = [];
        let forward = view.target.minus(view.eye);
        for (let s in all) {
            let model = if (s.mover != null && s.fine != null) s.fine!() else s.model;
            // Un personnage prend la pose qu'on lui a demandée.
            var bone = -1;
            if (let k = model.skeleton) { bone = poses.length / 12; k.pose(s.plays, poses); }
            for (let i, part in model.parts) {
                let dress = dressOf(s, part);
                let isGlass = s.glassy >= 0 || part.glassy >= 0;
                let p = Piece { solid: s, model: model, part: i, dress: dress, bone: bone, isClear: isGlass || s.color.alpha() < 255 || part.color.alpha() < 255 || dress.isClear };
                if (s.cloud != null && s.cloud!.columns == 0 && !s.isLit) { glows.push(p); }
                else if (p.isClear) { through.push(p); }
                else { place(p, groups, solid); }
            }
        }
        through.sortDownBy(p => at(p.solid.x, p.solid.y, p.solid.z).minus(view.eye).dot(forward));
        for (let p in through + glows) { place(p, [], clear); }
    }

    private method place(p: Piece, groups: Batch[int], order: Batch[]) {
        let s = p.solid;
        let part = p.model.parts[p.part];
        let isLit = s.isLit && part.isLit;
        // On ne voit pas à travers un verre comme à travers une vitre teintée : il cache, et montre lui-même ce qui est derrière.
        let hides = s.color.alpha() == 255 && part.color.alpha() == 255;
        let paint = paintOf(s, p.bone >= 0);
        let values = sixteen(s.paint?.values ?? []);
        if (let c = s.cloud) {
            let hasColors = if (c.colors == null) 0.0 else 1.0;
            let corners = if (c.columns == 0) c.places.length / 4 * 6 else (c.columns - 1) * (c.rows - 1) * 6;
            let isRound = c.columns == 0 && corners <= MOST_ROUND * 6;
            let b = Batch { mesh: null, lists: listingOf(c), isRound: isRound, dress: p.dress, paint: paint, corners: corners, values: values,
                moves: sixteen(if (c.columns == 0) [c.size, hasColors, if (isRound) 1 else 0] else [c.columns, c.rows, hasColors]),
                hides: hides && (isLit || c.columns > 0), shades: !p.isClear && isLit };
            write(b.data, p, part);
            b.count = 1;
            order.push(b);
            return;
        }
        let mesh = meshOf(p.model);
        let key = mesh.id << 40 | p.dress.id << 20 | paint.id << 8 | min(p.part, 127) << 1 | (if (isLit) 1 else 0);
        var b = groups[key];
        if (b == null || b.first != part.first) {
            let one = Batch { mesh: mesh, lists: null, dress: p.dress, paint: paint, first: part.first, corners: part.count, values: values,
                moves: sixteen(s.mover?.values ?? []), hides: hides, shades: !p.isClear && isLit };
            groups[key] = one;
            order.push(one);
            b = one;
        }
        write(b!.data, p, part);
        b!.count++;
    }

    // Trois lignes qui tournent un solide, l'agrandissent et le déplacent.
    private method(double[12]) linesOf(s: Solid) {
        var a = 1.0; var b = 0.0; var c = 0.0;
        var d = 0.0; var e = 1.0; var f = 0.0;
        var g = 0.0; var h = 0.0; var i = 1.0;
        if (s.turnX != 0 || s.turnY != 0 || s.turnZ != 0) {
            let cx = cos(s.turnX * PI / 180); let sx = sin(s.turnX * PI / 180);
            let cy = cos(s.turnY * PI / 180); let sy = sin(s.turnY * PI / 180);
            let cz = cos(s.turnZ * PI / 180); let sz = sin(s.turnZ * PI / 180);
            a = cy * cz + sy * sx * sz; b = sy * sx * cz - cy * sz; c = sy * cx;
            d = cx * sz; e = cx * cz; f = -sx;
            g = cy * sx * sz - sy * cz; h = sy * sz + cy * sx * cz; i = cy * cx;
        }
        return [a * s.width, b * s.height, c * s.depth, s.x, d * s.width, e * s.height, f * s.depth, s.y, g * s.width, h * s.height, i * s.depth, s.z];
    }

    // Tout ce que corner.glsl attend de ce solide.
    private method write(to: float[], p: Piece, part: Part) {
        let s = p.solid;
        let glassy = if (s.glassy >= 0) s.glassy else part.glassy;
        // Ce que disent ses images : son relief, sa matière, sa lumière, et si elle a des trous.
        let says = (if (part.relief != null) 1 else 0) | (if (part.matter != null && s.rough < 0) 2 else 0) | (if (part.lights != null) 4 else 0) | (if (p.dress.isCut) 8 else 0);
        for (let x in linesOf(s)) { to.push(float(x)); }
        for (let x in [s.color.red() * part.color.red() / 65025.0, s.color.green() * part.color.green() / 65025.0, s.color.blue() * part.color.blue() / 65025.0,
            s.color.alpha() * part.color.alpha() / 65025.0, s.across, s.down, if (s.isLit && part.isLit) 1 else 0, max(p.bone, 0),
            if (s.rough >= 0) s.metallic else part.metallic, if (s.glassy >= 0) s.glassy else if (s.rough >= 0) s.rough else part.rough,
            if (glassy >= 0) max(p.model.thickness(s.width, s.height, s.depth), 0.001) else 0.0, s.light, part.shine.x, part.shine.y, part.shine.z, says]) { to.push(float(x)); }
    }

    // Les réglages de cette image : voir scene.glsl.
    private method(float[]) settings(view: View, all: Solid[], hasShadows: bool, width: int, height: int) {
        let sunColor = if (view.hasSky) sunThrough(view.sun.unit(at(0, 1, 0))) else at(1, 1, 1);
        let shape = double(height) / width;
        let front = view.target.minus(view.eye).unit(at(0, 0, -1));
        let right = front.cross(at(0, 1, 0)).unit(at(1, 0, 0));
        let top = right.cross(front);
        let zoom = 1 / tan(max(1, min(view.angle, 170)) * PI / 360);
        let wide = zoom * shape;
        let e = view.eye;
        let t: double[] = [
            right.x * wide, right.y * wide, right.z * wide, -right.dot(e) * wide,
            -top.x * zoom, -top.y * zoom, -top.z * zoom, top.dot(e) * zoom,
            0, 0, 0, NEAREST,
            front.x, front.y, front.z, -front.dot(e)];

        let sun = view.sun.unit(at(0, 1, 0));
        let side = sun.cross(if (abs(sun.y) > 0.99) at(1, 0, 0) else at(0, 1, 0)).unit(at(1, 0, 0));
        let over = side.cross(sun);
        var step = 0.0;
        var deep = 1.0;
        if (hasShadows) {
            // Une boule autour de tout ce qui compte, ou seulement de ce qui est assez près pour que ses ombres restent nettes.
            var low = at(1e30, 1e30, 1e30);
            var high = low.times(-1);
            for (let s in all) {
                if (!s.isLit) { continue; }
                // Où sont les points d'une liste, seule la carte le sait : on compte ce que regarde la caméra.
                let r = if (s.cloud == null) s.model.reach * max(abs(s.width), max(abs(s.height), abs(s.depth))) else view.target.minus(e).size() * 2;
                low = at(min(low.x, s.x - r), min(low.y, s.y - r), min(low.z, s.z - r));
                high = at(max(high.x, s.x + r), max(high.y, s.y + r), max(high.z, s.z + r));
            }
            var middle = low.plus(high).times(0.5);
            var reach = high.minus(low).size() / 2;
            let whole = reach;
            let near = max(view.target.minus(e).size() * 2.5, 4);
            if (reach > near) { middle = e.plus(front.times(near * 0.75)); reach = near; }
            step = 2 * reach / SHADOW_SIDE;
            deep = 2 * (whole + middle.minus(low.plus(high).times(0.5)).size());
            // Par pas entiers : sinon, le bord des ombres tremble quand la caméra bouge.
            let u = round(side.dot(middle) / step) * step;
            let v = round(over.dot(middle) / step) * step;
            t.pushAll([side.x / reach, side.y / reach, side.z / reach, -u / reach, over.x / reach, over.y / reach, over.z / reach, -v / reach,
                -sun.x / deep, -sun.y / deep, -sun.z / deep, 0.5 + sun.dot(middle) / deep, 0, 0, 0, 1]);
        } else { for (let i in 1..16) { t.push(0); } }
        t.pushAll([e.x, e.y, e.z, view.time, sun.x, sun.y, sun.z, view.ambient, step, deep]);
        let hasBack = view.hasSky || view.panorama != null;
        let mist = if (view.hasSky) horizon(sun) else at(view.background.red() / 255.0, view.background.green() / 255.0, view.background.blue() / 255.0);
        t.pushAll([max(view.fog, 0), if (hasBack) 1 else 0, mist.x, mist.y, mist.z, view.lamps.length, width, height, around.levels, view.ambient / 0.35,
            sunColor.x, sunColor.y, sunColor.z, 0]);
        return t.map(x => float(x));
    }

    private method clean() {
        for (let m, x in meshes.copy()) { if (frames - x.last > IDLE) { meshes.remove(m); } }
        for (let i, x in skins.copy()) { if (frames - x.last > IDLE) { dropDresses(x); skins.remove(i); } }
        for (let l, x in listings.copy()) { if (frames - x.last > IDLE) { listings.remove(l); } }
    }
}

// Une couleur d'écran, en lumière.
method(Vector) lightOf(c: Color) { return at(pow(c.red() / 255.0, 2.2), pow(c.green() / 255.0, 2.2), pow(c.blue() / 255.0, 2.2)); }

// Ce que sky.glsl calcule aussi : l'épaisseur d'air vers cette hauteur dans le ciel, ce qu'il reste du soleil, et la couleur du ciel à l'horizon.
private method(double) airTo(up: double, height: double) {
    let degrees = 90 - asin(max(-1.0, min(up, 1.0))) * 180 / PI;
    return height / (max(up, 0.0) + 0.15 * pow(max(93.885 - degrees, 0.5), -1.253));
}

private method(Vector) byColor(f: (double, double) => double) { return at(f(0.0058, 0.00065), f(0.0135, 0.00188), f(0.0331, 0.000085)); }

private method(Vector) sunLeft(sun: Vector) {
    let high = airTo(sun.y, 8.4) * 0.6;
    let ozone = airTo(sun.y, 16);
    let dust = 0.0044 * airTo(sun.y, 1.25);
    return byColor((air, kept) => exp(-air * high - kept * ozone - dust));
}

private method(double) between(low: double, high: double, x: double) {
    let t = max(0.0, min((x - low) / (high - low), 1.0));
    return t * t * (3 - 2 * t);
}

// La lumière du soleil sur la scène, un peu plus forte que le blanc à midi.
method(Vector) sunThrough(sun: Vector) { return sunLeft(sun).times(1.6 * between(-0.05, 0.07, sun.y)); }

// La couleur d'écran du ciel à l'horizon, sur le côté du soleil.
private method(Vector) horizon(sun: Vector) {
    let left = sunLeft(sun);
    let day = between(-0.16, 0.12, sun.y);
    let high = airTo(0, 8.4);
    let dusty = airTo(0, 1.25);
    let ahead = 0.0796 * 0.42 / pow(1.58, 1.5) * 1.6;
    let sent = byColor((air, kept) => {
        let lost = air * high + 0.004 * dusty;
        return 26 * (air * high * 0.0597 + 0.004 * dusty * ahead) / lost * (1 - exp(-lost)) * day;
    });
    let seen = (c: double, dark: double) => pow(1 - exp(-0.9 * c) + dark, 1 / 2.2);
    return at(seen(sent.x * left.x, 0.004), seen(sent.y * left.y, 0.006), seen(sent.z * left.z, 0.014));
}
