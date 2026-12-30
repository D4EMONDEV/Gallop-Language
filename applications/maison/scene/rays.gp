// Le lancer de rayons : ranger les triangles d'une scène pour qu'un rayon n'en regarde que quelques-uns, puis faire suivre la lumière par la carte. Ce fichier
// sert à scene.gp : un programme n'en a pas besoin.
import scene;
import painter;
import vulkan;

private let BINS = 12;                      // en combien d'endroits on essaie de couper une boîte
private let SOLID = 5 * 4;                  // les nombres d'un solide, d'une matière et d'un triangle : voir path.comp
private let STUFF = 5 * 4;
private let FACE = 4 * 4;
private let MOST_POINTS = 200000;
private let BAND = 1 << 17;                 // une plus grande image se fait en plusieurs fois : la carte sert aussi à l'écran
private let THIN = 1 << 15;                 // et en plus petits morceaux encore quand le temps est compté

// Un arbre de boîtes : chacune en contient deux autres, ou quelques-unes des choses à ranger.
class Tree {
    let nodes: float[] = [];                // huit nombres par boîte : son coin bas et sa première suivante, son coin haut et combien de choses elle a
    let order: int[] = [];                  // les choses, dans l'ordre où les boîtes les prennent
    private let low: double[];
    private let high: double[];
    private let most: int;

    // Trois nombres par chose et par coin. `most` : combien de choses au plus dans une boîte.
    constructor(low: double[], high: double[], most: int) {
        this.low = low;
        this.high = high;
        this.most = most;
        for (let i in 0..<low.length / 3) { order.push(i); }
        for (let i in 0..<8) { nodes.push(0); }
        split(0, 0, order.length, 0);
    }

    private method split(node: int, from: int, to: int, depth: int) {
        var ax = 1e30; var ay = 1e30; var az = 1e30;            // la boîte
        var bx = -1e30; var by = -1e30; var bz = -1e30;
        var cx = 1e30; var cy = 1e30; var cz = 1e30;            // et celle des milieux
        var dx = -1e30; var dy = -1e30; var dz = -1e30;
        for (let k in from..<to) {
            let i = order[k] * 3;
            let x = low[i]; let y = low[i + 1]; let z = low[i + 2];
            let u = high[i]; let v = high[i + 1]; let w = high[i + 2];
            ax = min(ax, x); ay = min(ay, y); az = min(az, z);
            bx = max(bx, u); by = max(by, v); bz = max(bz, w);
            cx = min(cx, x + u); cy = min(cy, y + v); cz = min(cz, z + w);
            dx = max(dx, x + u); dy = max(dy, y + v); dz = max(dz, z + w);
        }
        let n = node * 8;
        nodes[n] = float(ax); nodes[n + 1] = float(ay); nodes[n + 2] = float(az);
        nodes[n + 4] = float(bx); nodes[n + 5] = float(by); nodes[n + 6] = float(bz);
        let count = to - from;
        let axis = if (dx - cx >= dy - cy && dx - cx >= dz - cz) 0 else if (dy - cy >= dz - cz) 1 else 2;
        let start = if (axis == 0) cx else if (axis == 1) cy else cz;
        let wide = (if (axis == 0) dx else if (axis == 1) dy else dz) - start;
        var middle = -1;
        if (count > most) {
            middle = if (wide > 1e-12 && depth < 60) cut(from, to, axis, start, BINS / wide) else (from + to) / 2;
            if (middle <= from || middle >= to) { middle = (from + to) / 2; }
        }
        if (middle < 0) {
            nodes[n + 3] = float(from);
            nodes[n + 7] = float(count);
            return;
        }
        let next = nodes.length / 8;
        for (let i in 0..<16) { nodes.push(0); }
        nodes[n + 3] = float(next);
        split(next, from, middle, depth + 1);
        split(next + 1, middle, to, depth + 1);
    }

    // Coupe là où un rayon aura le moins de choses à regarder : chaque côté compte pour sa surface, fois ce qu'il contient.
    private method(int) cut(from: int, to: int, axis: int, start: double, scale: double) {
        let counts = [0; BINS];
        let lows = [1e30; BINS * 3];
        let highs = [-1e30; BINS * 3];
        for (let k in from..<to) {
            let i = order[k] * 3;
            let b = min(int((low[i + axis] + high[i + axis] - start) * scale), BINS - 1);
            counts[b]++;
            for (let j in 0..2) { lows[b * 3 + j] = min(lows[b * 3 + j], low[i + j]); highs[b * 3 + j] = max(highs[b * 3 + j], high[i + j]); }
        }
        let costs = [0.0; BINS];
        for (let isBack in [false, true]) {
            var x = 1e30; var y = 1e30; var z = 1e30; var u = -1e30; var v = -1e30; var w = -1e30;
            var sum = 0;
            for (let i in 0..<BINS - 1) {
                let b = if (isBack) BINS - 1 - i else i;
                sum += counts[b];
                x = min(x, lows[b * 3]); y = min(y, lows[b * 3 + 1]); z = min(z, lows[b * 3 + 2]);
                u = max(u, highs[b * 3]); v = max(v, highs[b * 3 + 1]); w = max(w, highs[b * 3 + 2]);
                let area = if (sum == 0) 0.0 else (u - x) * (v - y) + (v - y) * (w - z) + (w - z) * (u - x);
                costs[if (isBack) b - 1 else b] += sum * area;
            }
        }
        var best = 0;
        for (let i in 1..<BINS - 1) { if (costs[i] < costs[best]) { best = i; } }
        var a = from;
        var b = to - 1;
        while (a <= b) {
            let i = order[a] * 3;
            if (min(int((low[i + axis] + high[i + axis] - start) * scale), BINS - 1) <= best) { a++; }
            else { order[a] = order[b]; order[b] = i / 3; b--; }
        }
        return a;
    }
}

// Un modèle, rangé dans des boîtes.
class Rayed {
    let nodes: float[];
    let faces: float[] = [];
    let corners: float[];
    var node: int = 0;                      // où il commence dans les listes de la scène
    var face: int = 0;
    var corner: int = 0;
    var last: int = 0;

    constructor(corners: float[], faces: int[], parts: Part[]) {
        this.corners = corners;
        let low: double[] = [];
        let high: double[] = [];
        for (let i in 0..<faces.length by 3) {
            let a = faces[i] * 8; let b = faces[i + 1] * 8; let c = faces[i + 2] * 8;
            for (let k in 0..2) {
                let x = double(corners[a + k]); let y = double(corners[b + k]); let z = double(corners[c + k]);
                low.push(min(x, min(y, z)));
                high.push(max(x, max(y, z)));
            }
        }
        let tree = Tree(low, high, 3);
        nodes = tree.nodes;
        let part: int[] = [];
        for (let i, p in parts) { for (let k in 0..<p.count / 3) { part.push(i); } }
        for (let t in tree.order) {
            let a = faces[t * 3]; let b = faces[t * 3 + 1]; let c = faces[t * 3 + 2];
            let place = (i: int, k: int) => corners[i * 8 + k];
            for (let k in 0..2) { this.faces.push(place(a, k)); }
            this.faces.push(float(a));
            for (let k in 0..2) { this.faces.push(float(double(place(b, k)) - double(place(a, k)))); }
            this.faces.push(float(b));
            for (let k in 0..2) { this.faces.push(float(double(place(c, k)) - double(place(a, k)))); }
            this.faces.push(float(c));
            for (let x in [part[t], 0, 0, 0]) { this.faces.push(float(x)); }
        }
    }
}

// Un modèle fait pour une seule image : la pose d'un personnage, une toile.
private class Made {
    let what: Model?;
    let given: double[];
    let rayed: Rayed;
}

// Une réserve qui grandit avec la scène.
private class Shelf {
    private let card: Card;
    var store: Store;
    constructor(card: Card) { this.card = card; store = Store(card, 256, FOR_NUMBERS, Home.Written); }
    // Vrai s'il a fallu en prendre une autre.
    private method(bool) grow(count: int) {
        if (count * 4 <= store.size) { return false; }
        store = Store(card, count * 6, FOR_NUMBERS, Home.Written);
        return true;
    }
    method(bool) put(all: float[]) { let isNew = grow(all.length); store.put(all, 0); return isNew; }
    method(bool) putInts(all: int[]) { let isNew = grow(all.length); store.putInts(all, 0); return isNew; }
}

class Tracer {
    private let card: Card;
    private let sceneForm: Kept;
    private let path: Kept;
    private let pathForms: Kept;
    private let developForm: Kept;
    private let develop: Kept;
    private let developForms: Kept;
    private let shelves: Shelf[] = [];      // boîtes, triangles, coins, solides, matières, images
    private var width: int = 0;
    private var height: int = 0;
    private var sums: Store? = null;
    private var guides: Store? = null;
    private var plains: Store? = null;
    private var soft: Store? = null;
    private var table: Table? = null;
    private var to: Sheet? = null;          // l'image où il dessine
    private var developTable: Table? = null;

    private var known: Rayed[Model] = [];
    private var made: Made[] = [];
    private var shown: Rayed[] = [];
    private var shownImages: Image[] = [];
    private let imagePlaces: int[Image] = [];
    private var before: float[] = [];       // la scène d'avant : tant qu'elle ne change pas, les rayons s'ajoutent
    private var turn: int = 0;
    var number: int = 0;                    // combien de rayons par pixel ont été suivis
    private var row: int = 0;               // où en est le suivant

    constructor(frameForm: Kept, skinForm: Kept) {
        let c = Card.get();
        card = c;
        let s = c.form((0..<9).toArray().map(i => NUMBERS), 0x20);
        sceneForm = s;
        let forms = c.forms([frameForm, skinForm, s], [0x20, 0, 48]);
        pathForms = forms;
        path = c.computing(c.shader(readBytes(inside("shaders/path.comp.spv"))!), forms);
        let d = c.form([NUMBERS, NUMBERS, NUMBERS, NUMBERS, WRITE], 0x20);
        developForm = d;
        let all = c.forms([d], [0x20, 0, 12]);
        developForms = all;
        develop = c.computing(c.shader(readBytes(inside("shaders/develop.comp.spv"))!), all);
        for (let i in 0..<6) { shelves.push(Shelf(c)); }
    }

    // Une image a changé : il faut la relire.
    method forget(i: Image) { shownImages = []; }

    // Range la scène. `settings` contient tout ce qui, à part les solides, change l'image.
    method prepare(all: Solid[], settings: float[], width: int, height: int, linesOf: (Solid) => double[12], drawn: Sheet) {
        turn++;
        if (to != drawn) { to = drawn; developTable = null; }
        let solids: float[] = [];
        let stuffs: float[] = [];
        let low: double[] = [];
        let high: double[] = [];
        let models: Rayed[] = [];
        let images: Image[] = [];
        for (let i in imagePlaces.keys()) { imagePlaces.remove(i); }
        for (let s in all) { add(s, linesOf(s), solids, stuffs, low, high, models, images); }
        made = made.filter(m => m.rayed.last == turn);
        if (low.length == 0) { add(NOTHING_AT, solids, stuffs, low, high); }
        let scene = settings + solids + stuffs;
        let isSame = scene == before && models == shown && images == shownImages && this.width == width && this.height == height;
        if (isSame && developTable != null) { return; }
        number = 0;
        row = 0;
        before = scene;
        var isNew = false;
        if (this.width != width || this.height != height) {
            this.width = width;
            this.height = height;
            soft = null;
            let count = width * height * 16;
            sums = Store(card, count, FOR_NUMBERS, Home.Card);
            guides = Store(card, count, FOR_NUMBERS, Home.Card);
            plains = Store(card, count, FOR_NUMBERS, Home.Card);
            soft = Store(card, count * 2, FOR_NUMBERS, Home.Card);
            isNew = true;
        }

        // Les solides dans l'ordre des boîtes : les premières boîtes sont les leurs, puis viennent celles de chaque modèle.
        let tree = Tree(low, high, 1);
        let count = tree.nodes.length / 8;
        if (models != shown || count != firstNode) {
            firstNode = count;
            shown = models;
            var node = count;
            var face = 0;
            var corner = 0;
            let nodes: float[] = tree.nodes.copy();
            let faces: float[] = [];
            let corners: float[] = [];
            for (let m in models) {
                m.node = node; m.face = face; m.corner = corner;
                nodes.pushAll(m.nodes); faces.pushAll(m.faces); corners.pushAll(m.corners);
                node += m.nodes.length / 8; face += m.faces.length / FACE; corner += m.corners.length / 8;
            }
            if (shelves[0].put(nodes)) { isNew = true; }
            if (shelves[1].put(faces)) { isNew = true; }
            if (shelves[2].put(corners)) { isNew = true; }
        } else { shelves[0].store.put(tree.nodes, 0); }
        let sorted: float[] = [];
        for (let i in tree.order) {
            let at = i * SOLID;
            sorted.pushAll(solids.slice(at, at + SOLID));
            let model = int(double(solids[at + SOLID - 1]));
            if (model >= 0) {
                let m = models[model];
                let to = sorted.length - SOLID;
                sorted[to + 12] = float(m.node);
                sorted[to + 15] = float(m.face);
                sorted[to + 16] = float(m.corner);
            }
        }
        if (shelves[3].put(sorted)) { isNew = true; }
        if (shelves[4].put(stuffs)) { isNew = true; }
        if (images != shownImages) {
            shownImages = images;
            let texels: int[] = [];
            for (let i in 0..<images.length * 4) { texels.push(0); }
            for (let i, x in images) {
                texels[i * 4] = texels.length; texels[i * 4 + 1] = x.width; texels[i * 4 + 2] = x.height; texels[i * 4 + 3] = if (x.isSmooth) 1 else 0;
                texels.pushAll(x.pixels());
            }
            if (shelves[5].putInts(texels)) { isNew = true; }
        }
        if (isNew || table == null) {
            let given = shelves.map(s => Given.Bytes(NUMBERS, s.store));
            for (let s in [sums!, guides!, plains!]) { given.push(Given.Bytes(NUMBERS, s)); }
            table = Table(card, sceneForm, given);
            developTable = null;
        }
        if (developTable == null) {
            developTable = Table(card, developForm, [Given.Bytes(NUMBERS, sums!), Given.Bytes(NUMBERS, guides!), Given.Bytes(NUMBERS, plains!), Given.Bytes(NUMBERS, soft!), Given.Blank(drawn)]);
        }
        if (turn % 100 == 0) { for (let m, x in known.copy()) { if (turn - x.last > 600) { known.remove(m); } } }
    }
    private var firstNode: int = 0;

    // Ce que scene.gp sait d'un solide, en nombres.
    private method add(s: Solid, m: double[12], solids: float[], stuffs: float[], low: double[], high: double[], models: Rayed[], images: Image[]) {
        if (s.paint != null || s.mover != null) { throw SceneError { message: "trace() ne se sert pas des shaders : cette forme se dessine avec draw()" }; }
        let back = undone(m) ?? return;                     // aplatie jusqu'à disparaître
        let imageAt = (i: Image?) => {
            if (i == null) { return -1; }
            if (let k = imagePlaces[i]) { return k; }
            images.push(i);
            imagePlaces[i] = images.length - 1;
            return images.length - 1;
        };
        let firstStuff = stuffs.length / STUFF;
        var isWhole = s.color.alpha() == 255 && s.isLit && s.glassy < 0;
        for (let p in s.model.parts) {
            let picture = s.picture ?? p.picture;
            let glassy = if (s.glassy >= 0) s.glassy else p.glassy;
            let isLit = s.isLit && p.isLit;
            if (picture != null || p.color.alpha() < 255 || glassy >= 0 || !isLit) { isWhole = false; }
            let says = (if (p.relief != null) 1 else 0) | (if (p.matter != null && s.rough < 0) 2 else 0) | (if (p.lights != null) 4 else 0);
            for (let x in [s.color.red() * p.color.red() / 65025.0, s.color.green() * p.color.green() / 65025.0, s.color.blue() * p.color.blue() / 65025.0, s.color.alpha() * p.color.alpha() / 65025.0,
                if (s.rough >= 0) s.metallic else p.metallic, if (s.rough >= 0) s.rough else p.rough, glassy, s.light,
                p.shine.x, p.shine.y, p.shine.z, says,
                imageAt(picture), imageAt(p.relief), if (says & 2 != 0) imageAt(p.matter) else -1, imageAt(p.lights),
                s.across, s.down, if (isLit) 1 else 0, 0]) { stuffs.push(float(x)); }
        }
        if (let c = s.cloud) {
            if (c.columns == 0) { addPoints(s, c, m, firstStuff, isWhole, solids, stuffs, low, high); return; }
            place(back, m, surfaceOf(c), firstStuff, isWhole && c.colors == null, solids, low, high, models);
            return;
        }
        if (s.isBall) {
            // Une boule se passe de triangles.
            for (let x in back) { solids.push(float(x)); }
            for (let x in [0, 1, firstStuff, 0, 0, if (isWhole) 1 else 0, 0, -1]) { solids.push(float(x)); }
            for (let k in 0..8 by 4) {
                let r = sqrt(m[k] * m[k] + m[k + 1] * m[k + 1] + m[k + 2] * m[k + 2]);
                low.push(m[k + 3] - r);
                high.push(m[k + 3] + r);
            }
            return;
        }
        place(back, m, rayedOf(s), firstStuff, isWhole, solids, low, high, models);
    }

    private method place(back: double[12], m: double[12], r: Rayed, firstStuff: int, isWhole: bool, solids: float[], low: double[], high: double[], models: Rayed[]) {
        for (let x in back) { solids.push(float(x)); }
        var i = models.indexOf(r) ?? -1;
        if (i < 0) { models.push(r); i = models.length - 1; }
        for (let x in [0, 0, firstStuff, 0, 0, if (isWhole) 1 else 0, 0, i]) { solids.push(float(x)); }
        for (let k in 0..8 by 4) {
            var a = m[k + 3]; var b = a;
            for (let j in 0..2) {
                let x = m[k + j] * double(r.nodes[j]); let y = m[k + j] * double(r.nodes[4 + j]);
                a += min(x, y); b += max(x, y);
            }
            low.push(a);
            high.push(b);
        }
    }

    // Une scène vide a quand même une boîte, où il n'y a rien.
    private method add(at: double, solids: float[], stuffs: float[], low: double[], high: double[]) {
        for (let i in 0..<SOLID) { solids.push(0); stuffs.push(0); }
        solids[13] = 1; solids[SOLID - 1] = -1;
        solids[3] = 2;                                      // le rayon passe toujours à côté
        for (let i in 0..2) { low.push(at); high.push(at); }
    }

    // Chaque point est une boule.
    private method addPoints(s: Solid, c: Cloud, m: double[12], firstStuff: int, isWhole: bool, solids: float[], stuffs: float[], low: double[], high: double[]) {
        let p = c.places.take();
        let count = p.length / 4;
        if (count > MOST_POINTS) { throw SceneError { message: "trace() dessine ${MOST_POINTS} points au plus, et non ${count}" }; }
        let colors = c.colors?.take();
        let model = stuffs.slice(firstStuff * STUFF, firstStuff * STUFF + STUFF);
        if (colors != null) { for (let i in 0..<STUFF) { stuffs.pop(); } }
        for (let i in 0..<count) {
            let r = p[i * 4 + 3] * c.size;
            if (r <= 0) { continue; }
            var stuff = firstStuff;
            if (colors != null) {
                stuff = stuffs.length / STUFF;
                for (let k in 0..<STUFF) { stuffs.push(if (k < 4) float(double(model[k]) * colors[i * 4 + k]) else model[k]); }
            }
            let x = p[i * 4]; let y = p[i * 4 + 1]; let z = p[i * 4 + 2];
            for (let v in [1 / r, 0, 0, -x / r, 0, 1 / r, 0, -y / r, 0, 0, 1 / r, -z / r, 0, 1, stuff, 0, 0, if (isWhole && (colors == null || colors[i * 4 + 3] >= 1)) 1 else 0, 0, -1]) { solids.push(float(v)); }
            low.pushAll([x - r, y - r, z - r]);
            high.pushAll([x + r, y + r, z + r]);
        }
    }

    // Une toile et une pose changent sans prévenir : on regarde si elles sont restées les mêmes.
    private method(Rayed) madeOf(what: Model?, given: double[], make: () => Rayed) {
        if (let m = made.find(m => m.what == what && m.given == given)) { m.rayed.last = turn; return m.rayed; }
        let m = Made { what: what, given: given, rayed: make() };
        m.rayed.last = turn;
        made.push(m);
        return m.rayed;
    }

    private method(Rayed) surfaceOf(c: Cloud) {
        let p = c.places.take();
        return madeOf(null, p + [double(c.columns)], () => surfaceFrom(c, p));
    }

    private method(Rayed) surfaceFrom(c: Cloud, p: double[]) {
        let corners: float[] = [];
        let place = (x: int, y: int) => {
            let i = (max(0, min(y, c.rows - 1)) * c.columns + max(0, min(x, c.columns - 1))) * 4;
            return at(p[i], p[i + 1], p[i + 2]);
        };
        for (let y in 0..<c.rows) {
            for (let x in 0..<c.columns) {
                let q = place(x, y);
                let n = place(x, y + 1).minus(place(x, y - 1)).cross(place(x + 1, y).minus(place(x - 1, y))).unit(at(0, 1, 0));
                for (let v in [q.x, q.y, q.z, n.x, n.y, n.z, double(x) / (c.columns - 1), double(y) / (c.rows - 1)]) { corners.push(float(v)); }
            }
        }
        let faces: int[] = [];
        for (let y in 0..<c.rows - 1) { for (let x in 0..<c.columns - 1) { let i = y * c.columns + x; faces.pushAll([i, i + c.columns, i + c.columns + 1, i, i + c.columns + 1, i + 1]); } }
        return Rayed(corners, faces, [Part { first: 0, count: faces.length, color: Color.White, picture: null }]);
    }

    private method(Rayed) rayedOf(s: Solid) {
        let m = s.model;
        if (let k = m.skeleton) {
            // Un personnage : ses os placent d'abord ses coins.
            let pose: float[] = [];
            k.pose(s.plays, pose);
            return madeOf(m, pose.map(x => double(x)), () => Rayed(m.posedCorners(pose), m.faces, m.parts));
        }
        let r = known[m] ?? Rayed(m.corners, m.faces, m.parts);
        r.last = turn;
        known[m] = r;
        return r;
    }

    // Ajoute un rayon par pixel. Après cette heure de clock(), s'arrête où il en est : la fois suivante reprend là. Vrai si le rayon est entier.
    method(bool) more(frame: Table, dress: Table, values: double[], until: double?) {
        let given = values.map(x => float(x));
        given[4] = float(number);
        let rows = max((if (until == null) BAND else THIN) / width, 8) / 8 * 8;
        while (row < height) {
            given[9] = float(row);
            let row = row;
            card.run(o => {
                o.use(COUNT, path);
                o.give(COUNT, pathForms, 0, frame);
                o.give(COUNT, pathForms, 1, dress);
                o.give(COUNT, pathForms, 2, table!);
                o.tell(pathForms, 0x20, 0, given);
                o.compute((width + 7) / 8, (min(rows, height - row) + 7) / 8);
                o.settle();
            });
            this.row += rows;
            if (until != null && this.row < height && clock() >= until) { return false; }
        }
        row = 0;
        number++;
        return true;
    }

    // Fait l'image avec tous les rayons suivis jusque-là.
    method finish(o: Orders, drawn: Sheet) {
        // Les voisins aident d'autant moins que l'image est nette.
        let turns = if (number >= 1024) 0 else if (number >= 256) 2 else if (number >= 64) 3 else 5;
        o.move(drawn, WRITTEN);
        o.use(COUNT, develop);
        o.give(COUNT, developForms, 0, developTable!);
        for (let i in 0..turns + 1) {
            o.tell(developForms, 0x20, 0, [float(number), float(i), float(turns)]);
            o.compute((width + 7) / 8, (height + 7) / 8);
            o.settle();
        }
    }
}

private let NOTHING_AT = 1e6;

// Le chemin contraire de ces trois lignes, ou null s'il n'y en a pas.
private method(double[12]?) undone(m: double[12]) {
    let x = at(m[0], m[1], m[2]); let y = at(m[4], m[5], m[6]); let z = at(m[8], m[9], m[10]);
    let a = y.cross(z); let b = z.cross(x); let c = x.cross(y);
    let det = x.dot(a);
    if (abs(det) < 1e-30) { return null; }
    let k = 1 / det;
    let line = (p: double, q: double, r: double) => -(p * m[3] + q * m[7] + r * m[11]) * k;
    return [a.x * k, b.x * k, c.x * k, line(a.x, b.x, c.x), a.y * k, b.y * k, c.y * k, line(a.y, b.y, c.y), a.z * k, b.z * k, c.z * k, line(a.z, b.z, c.z)];
}
