// Lire les fichiers .glb et .gltf, que Blender et les autres logiciels de 3D savent écrire : formes, matières, os et mouvements. Ce fichier sert à scene.gp :
// un programme n'en a pas besoin.
import scene;
import painter;

private let READABLE = ["KHR_materials_unlit", "KHR_materials_emissive_strength", "KHR_materials_transmission", "KHR_mesh_quantization", "KHR_texture_transform"];      // ce qu'un fichier peut exiger

// --- Les poses ---

// Une rotation, en quatre nombres.
struct Turn {
    x: double; y: double; z: double; w: double;

    // Entre celle-ci et une autre, par le chemin le plus court.
    method(Turn) toward(t: Turn, share: double) {
        let near = x * t.x + y * t.y + z * t.z + w * t.w;
        let k = if (near < 0) -share else share;
        var a = 1 - share; var b = k;
        if (abs(near) < 0.9995) {
            let angle = acos(min(abs(near), 1));
            a = sin((1 - share) * angle) / sin(angle);
            b = sin(share * angle) / sin(angle) * (if (near < 0) -1 else 1);
        }
        return Turn { x: x * a + t.x * b, y: y * a + t.y * b, z: z * a + t.z * b, w: w * a + t.w * b }.unit();
    }
    method(Turn) unit() {
        let s = sqrt(x * x + y * y + z * z + w * w);
        return if (s < 1e-12) Turn { x: 0, y: 0, z: 0, w: 1 } else Turn { x: x / s, y: y / s, z: z / s, w: w / s };
    }
}

// Où est un os par rapport à celui qui le porte.
struct Joint {
    place: Vector; turn: Turn; size: Vector;

    method(Joint) toward(j: Joint, share: double) {
        return Joint { place: place.plus(j.place.minus(place).times(share)), turn: turn.toward(j.turn, share), size: size.plus(j.size.minus(size).times(share)) };
    }

    // La même chose en trois lignes de quatre nombres.
    method(double[12]) lines() {
        let x = turn.x; let y = turn.y; let z = turn.z; let w = turn.w;
        return [(1 - 2 * (y * y + z * z)) * size.x, 2 * (x * y - w * z) * size.y, 2 * (x * z + w * y) * size.z, place.x,
            2 * (x * y + w * z) * size.x, (1 - 2 * (x * x + z * z)) * size.y, 2 * (y * z - w * x) * size.z, place.y,
            2 * (x * z - w * y) * size.x, 2 * (y * z + w * x) * size.y, (1 - 2 * (x * x + y * y)) * size.z, place.z];
    }
}

private let NOWHERE: double[12] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];

private method(double[12]) after(a: double[12], b: double[12]) {
    var r: double[12] = [0; 12];
    for (let i in 0..8 by 4) {
        for (let j in 0..3) { r[i + j] = a[i] * b[j] + a[i + 1] * b[4 + j] + a[i + 2] * b[8 + j]; }
        r[i + 3] += a[i + 3];
    }
    return r;
}

enum Moved { Place, Turn, Size }

// Ce qui arrive à un os pendant un mouvement : des moments, et ce qu'il est à chacun.
class Track {
    let node: int;
    let what: Moved;
    let times: double[];
    let values: double[];
    let kind: string;                       // LINEAR, STEP ou CUBICSPLINE

    // Sa valeur au moment `t`, sur l'os `j`.
    method(Joint) on(j: Joint, t: double) {
        var low = 0;
        var high = times.length - 1;
        while (high - low > 1) { let m = (low + high) / 2; if (times[m] <= t) { low = m; } else { high = m; } }
        let step = times[high] - times[low];
        let share = if (step <= 0) 0.0 else max(0.0, min((t - times[low]) / step, 1.0));
        if (kind == "STEP") { return put(j, if (share >= 1) high else low, high, 0, step); }
        return put(j, low, high, share, step);
    }

    private method(double) value(at: int, k: int) { return values[at + k]; }

    private method(Joint) put(j: Joint, low: int, high: int, share: double, step: double) {
        let wide = if (what == Moved.Turn) 4 else 3;
        if (kind == "CUBICSPLINE") {
            // Entre deux moments, une courbe : chaque valeur est entourée de ses deux pentes.
            let t2 = share * share; let t3 = t2 * share;
            let curve = (k: int) => (2 * t3 - 3 * t2 + 1) * value((low * 3 + 1) * wide, k) + step * (t3 - 2 * t2 + share) * value((low * 3 + 2) * wide, k)
                + (3 * t2 - 2 * t3) * value((high * 3 + 1) * wide, k) + step * (t3 - t2) * value(high * 3 * wide, k);
            return with(j, [curve(0), curve(1), curve(2), if (wide == 4) curve(3) else 0]);
        }
        let a = low * wide; let b = high * wide;
        if (what == Moved.Turn) {
            let from = Turn { x: values[a], y: values[a + 1], z: values[a + 2], w: values[a + 3] };
            return j with { turn: from.toward(Turn { x: values[b], y: values[b + 1], z: values[b + 2], w: values[b + 3] }, share) };
        }
        let between = (k: int) => values[a + k] + (values[b + k] - values[a + k]) * share;
        return with(j, [between(0), between(1), between(2), 0]);
    }

    private method(Joint) with(j: Joint, v: double[4]) {
        return match (what) {
            Place => j with { place: at(v[0], v[1], v[2]) };
            Turn => j with { turn: Turn { x: v[0], y: v[1], z: v[2], w: v[3] }.unit() };
            Size => j with { size: at(v[0], v[1], v[2]) };
        };
    }
}

class Move {
    let name: string;
    let tracks: Track[];
    let length: double;                     // en secondes
}

// Un mouvement demandé : où il en est, et sa part s'il se mêle aux autres.
struct Play { what: Move; time: double; share: double; isOnce: bool; }

// Un os, et où il était quand le modèle a été fait.
struct Bone { node: int; inverse: double[12]; }

class Skeleton {
    let joints: Joint[];                    // la pose de départ
    let parents: int[];                     // qui porte chacun, -1 si personne
    let order: int[];                       // ceux qui portent avant ceux qui sont portés
    let bones: Bone[];
    let moves: Move[];

    method(string[]) names() { return moves.map(m => m.name); }

    method(Move) named(name: string) {
        return moves.find(m => m.name == name) ?? throw SceneError { message: if (moves.length == 0) "ce modèle n'a aucun mouvement" else "ce modèle n'a pas de mouvement « ${name} » ; il a : ${names().join(", ")}" };
    }

    // Ajoute les os de cette pose, douze nombres chacun.
    method pose(plays: Play[], to: float[]) {
        var now = joints;
        for (let i, p in plays) {
            let m = p.what;
            let t = if (m.length <= 0) 0.0 else if (p.isOnce) max(0.0, min(p.time, m.length)) else p.time - floor(p.time / m.length) * m.length;
            let next = joints.copy();
            for (let k in m.tracks) { next[k.node] = k.on(next[k.node], t); }
            now = if (i == 0 || p.share >= 1) next else mixed(now, next, p.share);
        }
        let all = placed(now);
        for (let b in bones) { for (let x in after(all[b.node], b.inverse)) { to.push(float(x)); } }
    }

    private method(Joint[]) mixed(a: Joint[], b: Joint[], share: double) {
        let all: Joint[] = [];
        for (let i, j in a) { all.push(j.toward(b[i], share)); }
        return all;
    }

    // Où est chaque os dans le modèle.
    method(double[12][]) placed(now: Joint[]) {
        let all: double[12][] = [];
        for (let j in now) { all.push(NOWHERE); }
        for (let n in order) {
            let own = now[n].lines();
            all[n] = if (parents[n] < 0) own else after(all[parents[n]], own);
        }
        return all;
    }
}

// --- Le fichier ---

// Une matière du fichier. Elle a déjà les couleurs d'un écran.
private class Stuff {
    let color: Color = Color.White;
    let picture: Image? = null;
    let metallic: double = 0;
    let rough: double = -1;
    let glassy: double = -1;
    let isLit: bool = true;
    let shine: Vector = Vector { x: 0, y: 0, z: 0 };
    let relief: Image? = null;
    let matter: Image? = null;
    let lights: Image? = null;
    let spots: int = 0;                         // laquelle des places sur l'image il faut prendre
    let across: double[6] = [1, 0, 0, 0, 1, 0]; // et comment la changer
    let faces: int[] = [];
}

private class SceneReader {
    let path: string;
    let folder: string;
    let doc: Json;
    let inside: int[];                          // ce que contient un .glb après son texte
    private let buffers: int[][int] = [];
    private let images: Image[string] = [];
    private let stuffs: Stuff[int] = [];
    private var temp: string? = null;
    private let corners: float[] = [];
    private let bones: float[] = [];
    private let list: Bone[] = [];
    private var places: double[12][] = [];

    method(SceneError) wrong(what: string) { return SceneError { message: "${path} : ${what}" }; }

    // L'élément `i` de cette liste du fichier.
    private method(Json) item(list: string, i: int?) {
        if (i == null || i < 0 || i >= doc[list].items().length) { throw wrong("il manque un élément de « ${list} »${if (i == null) "" else ", le numéro ${i}"}"); }
        return doc[list][i];
    }

    // --- Les nombres ---

    private method(int[]) buffer(i: int) {
        if (let b = buffers[i]) { return b; }
        let uri = item("buffers", i)["uri"].text();
        let b = if (uri == null) inside else bytesOf(uri);
        buffers[i] = b;
        return b;
    }

    private method(int[]) bytesOf(uri: string) {
        if (uri.startsWith("data:")) { return decoded(uri.substring((uri.indexOf(",") ?? throw wrong("des données illisibles")) + 1, uri.length)); }
        return readBytes(fileOf(uri)) ?? throw wrong("impossible de lire « ${fileOf(uri)} »");
    }

    // Une adresse écrit un espace « %20 ».
    private method(string) fileOf(uri: string) {
        let bytes: int[] = [];
        let all = uri.toBytes();
        var i = 0;
        while (i < all.length) {
            if (all[i] == 37 && i + 2 < all.length && let n = (all.slice(i + 1, i + 3).toText() ?? "").toInt(16)) { bytes.push(n); i += 3; }
            else { bytes.push(all[i]); i++; }
        }
        return folder + (bytes.toText() ?? uri);
    }

    // Les octets que désigne une « bufferView », et tous les combien ils se suivent.
    private method(Span) view(i: int?, from: int, size: int, count: int) {
        let v = item("bufferViews", i);
        let bytes = buffer(v["buffer"].toInt() ?? 0);
        let start = (v["byteOffset"].toInt() ?? 0) + from;
        let step = v["byteStride"].toInt() ?? size;
        if (start < 0 || step < size || count > 0 && start + (count - 1) * step + size > bytes.length) { throw wrong("le fichier est coupé, ou abîmé"); }
        return Span { bytes: bytes, start: start, step: step };
    }

    // Tous les nombres d'un « accessor », `wide` à la fois.
    private method(double[]) numbers(i: int?, wide: int) {
        let a = item("accessors", i);
        let known = match (a["type"].text() ?? "") { "SCALAR" => 1; "VEC2" => 2; "VEC3" => 3; "VEC4", "MAT2" => 4; "MAT3" => 9; "MAT4" => 16; else => 0; };
        let kind = a["componentType"].toInt() ?? 0;
        let count = a["count"].toInt() ?? 0;
        if (known < wide || count < 0) { throw wrong("une liste de nombres n'a pas la forme attendue"); }
        let isShare = a["normalized"].toBool() ?? false;
        let from = a["byteOffset"].toInt() ?? 0;
        let all: double[] = [];
        if (a["bufferView"].isNull()) { for (let k in 0..<count * wide) { all.push(0); } }
        else {
            let size = sizeOf(kind);
            let v = view(a["bufferView"].toInt(), from, size * known, count);
            for (let k in 0..<count) { for (let j in 0..<wide) { all.push(number(v.bytes, v.start + k * v.step + j * size, kind, isShare)); } }
        }
        let s = a["sparse"];
        if (!s.isNull()) {                      // seuls quelques nombres diffèrent
            let some = s["count"].toInt() ?? 0;
            let at = s["indices"]["componentType"].toInt() ?? 0;
            let where = view(s["indices"]["bufferView"].toInt(), s["indices"]["byteOffset"].toInt() ?? 0, sizeOf(at), some);
            let size = sizeOf(kind);
            let what = view(s["values"]["bufferView"].toInt(), s["values"]["byteOffset"].toInt() ?? 0, size * known, some);
            for (let k in 0..<some) {
                let n = int(number(where.bytes, where.start + k * where.step, at, false));
                if (n >= count) { throw wrong("le fichier est abîmé"); }
                for (let j in 0..<wide) { all[n * wide + j] = number(what.bytes, what.start + k * what.step + j * size, kind, isShare); }
            }
        }
        return all;
    }

    private method(int) sizeOf(kind: int) { return match (kind) { 5120, 5121 => 1; 5122, 5123 => 2; 5125, 5126 => 4; else => { throw wrong("une sorte de nombre inconnue : ${kind}"); } }; }

    private method(double) number(bytes: int[], at: int, kind: int, isShare: bool) {
        return match (kind) {
            5126 => bytes.littleDoubleAt(at, 4);
            5121 => bytes[at] / (if (isShare) 255.0 else 1);
            5123 => bytes.littleIntAt(at, 2) / (if (isShare) 65535.0 else 1);
            5120 => { let n = bytes[at]; let x = double(if (n > 127) n - 256 else n); give if (isShare) max(x / 127, -1) else x; }
            5122 => { let n = bytes.littleIntAt(at, 2); let x = double(if (n > 32767) n - 65536 else n); give if (isShare) max(x / 32767, -1) else x; }
            else => double(bytes.littleIntAt(at, 4));
        };
    }

    private method(double[]) listOf(j: Json, other: double[]) {
        let all = j.items();
        return if (all.length < other.length) other else all.map(x => x.toDouble() ?? 0.0);
    }

    // --- Les matières ---

    // L'image de cette texture. `cut` dit que faire de son opacité : la garder (-1), l'oublier (0), ou couper net à cette valeur.
    private method(Image?) imageOf(texture: Json, cut: double) {
        let i = texture["index"].toInt() ?? return null;
        let t = item("textures", i);
        let source = t["source"].toInt() ?? return null;
        let isSmooth = t["sampler"].isNull() || (item("samplers", t["sampler"].toInt())["magFilter"].toInt() ?? 9729) != 9728;
        let key = "${source} ${cut} ${isSmooth}";
        if (let known = images[key]) { return known; }
        var image = loaded(item("images", source));
        let pixels = image.pixels();
        if (cut >= 0 && pixels.any(p => p >>> 24 < 255)) {
            let limit = round(cut * 255);
            let sheet = Canvas(image.width, image.height);
            sheet.setPixels(pixels.map(p => p & 0xFFFFFF | (if (p >>> 24 >= limit) 0xFF000000 else 0)), image.width, image.height);
            image = sheet;
        }
        image.isSmooth = isSmooth;
        images[key] = image;
        return image;
    }

    private method(Image) loaded(image: Json) {
        let uri = image["uri"].text();
        var file = if (uri == null) "" else fileOf(uri);
        if (uri == null || uri.startsWith("data:")) {
            // Rangée dans le fichier : elle en sort le temps d'être lue.
            var bytes: int[] = [];
            if (uri != null) { bytes = bytesOf(uri); }
            else {
                let size = item("bufferViews", image["bufferView"].toInt())["byteLength"].toInt() ?? 0;
                let v = view(image["bufferView"].toInt(), 0, 1, 0);
                if (v.start + size > v.bytes.length) { throw wrong("le fichier est coupé, ou abîmé"); }
                bytes = v.bytes.slice(v.start, v.start + size);
            }
            let to = temp ?? createTempFolder() ?? throw wrong("aucun dossier provisoire pour ses images");
            temp = to;
            file = "${to}/${images.length}.${if (bytes.length > 0 && bytes[0] == 0xFF) "jpg" else "png"}";
            writeBytes(file, bytes);
        }
        try { return loadImage(file); }
        catch (e: MediaError) { throw wrong("une de ses images est illisible. ${e.message}"); }
    }

    private method(Stuff) stuffOf(i: int?) {
        let key = i ?? -1;
        if (let s = stuffs[key]) { return s; }
        let s = if (i == null) Stuff { } else readStuff(item("materials", i));
        stuffs[key] = s;
        return s;
    }

    private method(Stuff) readStuff(m: Json) {
        let p = m["pbrMetallicRoughness"];
        let base = p["baseColorTexture"];
        let c = listOf(p["baseColorFactor"], [1, 1, 1, 1]);
        let mode = m["alphaMode"].text() ?? "OPAQUE";
        let e = listOf(m["emissiveFactor"], [0, 0, 0]);
        let more = m["extensions"];
        let force = more["KHR_materials_emissive_strength"]["emissiveStrength"].toDouble() ?? 1;
        let through = more["KHR_materials_transmission"]["transmissionFactor"].toDouble() ?? 0;
        let rough = p["roughnessFactor"].toDouble() ?? 1;
        let part = (x: double) => round(pow(max(0.0, min(x, 1.0)), 1 / 2.2) * 255);
        let first = if (base.isNull()) m["normalTexture"] else base;
        let moved = first["extensions"]["KHR_texture_transform"];
        let by = listOf(moved["scale"], [1, 1]);
        let to = listOf(moved["offset"], [0, 0]);
        let angle = moved["rotation"].toDouble() ?? 0;
        return Stuff {
            color: rgb(part(c[0]), part(c[1]), part(c[2]), if (mode == "BLEND") round(max(0.0, min(c[3], 1.0)) * 255) else 255),
            picture: imageOf(base, match (mode) { "BLEND" => -1.0; "MASK" => m["alphaCutoff"].toDouble() ?? 0.5; else => 0.0; }),
            metallic: p["metallicFactor"].toDouble() ?? 1, rough: rough, glassy: if (through > 0.5) rough else -1,
            isLit: more["KHR_materials_unlit"].isNull(), shine: at(e[0], e[1], e[2]).times(force),
            relief: imageOf(m["normalTexture"], 0), matter: imageOf(p["metallicRoughnessTexture"], 0), lights: imageOf(m["emissiveTexture"], 0),
            spots: moved["texCoord"].toInt() ?? first["texCoord"].toInt() ?? 0,
            across: [cos(angle) * by[0], sin(angle) * by[1], to[0], -sin(angle) * by[0], cos(angle) * by[1], to[1]]
        };
    }

    // --- Les formes ---

    // Ajoute les triangles de cette forme, portée par ce nœud. Un modèle animé garde ses coins où ils sont : ses os les placeront.
    private method addMesh(mesh: Json, node: int, skin: int?, firstBone: int, isPosed: bool) {
        for (let p in mesh["primitives"].items()) {
            let mode = p["mode"].toInt() ?? 4;
            if (mode < 4) { continue; }                         // des points et des lignes
            if (!p["extensions"]["KHR_draco_mesh_compression"].isNull()) { throw wrong("ses formes sont comprimées ; exportez-le sans « Compression »"); }
            let stuff = stuffOf(p["material"].toInt());
            let has = p["attributes"];
            if (has["POSITION"].isNull()) { continue; }
            let points = numbers(has["POSITION"].toInt(), 3);
            let count = points.length / 3;
            let sides = if (has["NORMAL"].isNull()) null else numbers(has["NORMAL"].toInt(), 3);
            let name = "TEXCOORD_${stuff.spots}";
            let spots = if (has[name].isNull()) null else numbers(has[name].toInt(), 2);
            let isSoft = isPosed && skin != null && !has["JOINTS_0"].isNull() && !has["WEIGHTS_0"].isNull();
            let which = if (isSoft) numbers(has["JOINTS_0"].toInt(), 4) else [];
            let pulls = if (isSoft) numbers(has["WEIGHTS_0"].toInt(), 4) else [];
            if ((sides?.length ?? count * 3) < count * 3 || (spots?.length ?? count * 2) < count * 2 || isSoft && min(which.length, pulls.length) < count * 4) { throw wrong("le fichier est abîmé"); }
            let given = if (p["indices"].isNull()) (0..<count).toArray() else numbers(p["indices"].toInt(), 1).map(x => int(x));
            if (given.any(i => i < 0 || i >= count)) { throw wrong("le fichier est abîmé"); }
            let faces = triangles(given, mode);
            let m = if (isPosed) NOWHERE else places[node];
            let turn = (v: Vector) => at(m[0] * v.x + m[1] * v.y + m[2] * v.z, m[4] * v.x + m[5] * v.y + m[6] * v.z, m[8] * v.x + m[9] * v.y + m[10] * v.z);
            let x = at(m[0], m[4], m[8]); let y = at(m[1], m[5], m[9]); let z = at(m[2], m[6], m[10]);
            let a = y.cross(z); let b = z.cross(x); let c = x.cross(y);         // une surface étirée ne regarde plus du même côté
            let isTurned = x.dot(a) < 0;
            let put = (i: int, side: Vector) => {
                let q = turn(at(points[i * 3], points[i * 3 + 1], points[i * 3 + 2]));
                let n = a.times(side.x).plus(b.times(side.y)).plus(c.times(side.z)).unit(at(0, 1, 0)).times(if (isTurned) -1 else 1);
                let u = if (spots == null) 0.0 else spots[i * 2];
                let v = if (spots == null) 0.0 else spots[i * 2 + 1];
                let t = stuff.across;
                for (let k in [q.x + m[3], q.y + m[7], q.z + m[11], n.x, n.y, n.z, t[0] * u + t[1] * v + t[2], t[3] * u + t[4] * v + t[5]]) { corners.push(float(k)); }
                if (isPosed) {
                    var sum = 0.0;
                    if (isSoft) { for (let k in 0..3) { sum += pulls[i * 4 + k]; } }
                    for (let k in 0..3) { bones.push(float(firstBone + (if (isSoft) int(which[i * 4 + k]) else 0))); }
                    for (let k in 0..3) { bones.push(float(if (sum > 0) pulls[i * 4 + k] / sum else if (k == 0) 1 else 0)); }
                }
                return corners.length / 8 - 1;
            };
            if (sides == null) {
                // Rien ne dit vers où regardent ses coins : chaque face est plate.
                for (let f in 0..<faces.length by 3) {
                    let p = (k: int) => at(points[faces[f + k] * 3], points[faces[f + k] * 3 + 1], points[faces[f + k] * 3 + 2]);
                    let side = p(1).minus(p(0)).cross(p(2).minus(p(0))).unit(at(0, 1, 0));
                    for (let k in 0..2) { stuff.faces.push(put(faces[f + k], side)); }
                }
            } else {
                let first = corners.length / 8;
                for (let i in 0..<count) { put(i, at(sides[i * 3], sides[i * 3 + 1], sides[i * 3 + 2])); }
                for (let i in faces) { stuff.faces.push(first + i); }
            }
        }
    }

    // Trois coins par triangle, même quand le fichier les donne en ruban ou en éventail.
    private method(int[]) triangles(given: int[], mode: int) {
        if (mode == 4) { return given.slice(0, given.length / 3 * 3); }
        let all: int[] = [];
        for (let i in 2..<given.length) {
            if (mode == 6) { all.pushAll([given[0], given[i - 1], given[i]]); }
            else if (i % 2 == 0) { all.pushAll([given[i - 2], given[i - 1], given[i]]); }
            else { all.pushAll([given[i - 1], given[i - 2], given[i]]); }
        }
        return all;
    }

    // --- Le tout ---

    method(Model) finish() {
        if (!(doc["asset"]["version"].text() ?? "").startsWith("2")) { throw wrong("ce n'est pas un fichier glTF de version 2"); }
        for (let x in doc["extensionsRequired"].items()) {
            let name = x.text() ?? "";
            if (name == "KHR_draco_mesh_compression") { throw wrong("ses formes sont comprimées ; exportez-le sans « Compression »"); }
            if (!READABLE.contains(name)) { throw wrong("il demande « ${name} », que ce paquet ne connaît pas"); }
        }
        let nodes = doc["nodes"].items();
        let joints = nodes.map(n => jointOf(n));
        let parents = nodes.map(n => -1);
        for (let i, n in nodes) {
            for (let c in n["children"].items()) {
                let k = c.toInt() ?? -1;
                if (k < 0 || k >= nodes.length || parents[k] >= 0 || k == i) { throw wrong("le fichier est abîmé"); }
                parents[k] = i;
            }
        }
        let order: int[] = [];
        for (let i, p in parents) { if (p < 0) { order.push(i); } }
        let under = (all: int[]) => {
            var i = 0;
            while (i < all.length) { for (let c in nodes[all[i]]["children"].items()) { all.push(c.toInt()!); } i++; }
        };
        under(order);
        if (order.length < nodes.length) { throw wrong("le fichier est abîmé"); }

        let moves = doc["animations"].items().map(a => a);
        let isPosed = moves.length > 0 || doc["skins"].items().length > 0;
        let all: Move[] = [];
        for (let i, a in moves) { all.push(moveOf(a, i, nodes.length, all)); }
        let rest = Skeleton { joints: joints, parents: parents, order: order, bones: list, moves: all };
        places = rest.placed(joints);

        // Ce que montre la scène du fichier, ou tout s'il n'en a pas.
        let scenes = doc["scenes"].items();
        let shown = if (scenes.length == 0) order else item("scenes", doc["scene"].toInt() ?? 0)["nodes"].items().map(n => n.toInt() ?? -1);
        if (shown.any(n => n < 0 || n >= nodes.length)) { throw wrong("le fichier est abîmé"); }
        if (scenes.length > 0) { under(shown); }
        for (let n in shown) {
            if (nodes[n]["mesh"].isNull()) { continue; }
            let skin = nodes[n]["skin"].toInt();
            let first = list.length;
            if (isPosed) { if (skin != null) { addSkin(item("skins", skin), nodes.length); } else { list.push(Bone { node: n, inverse: NOWHERE }); } }
            addMesh(item("meshes", nodes[n]["mesh"].toInt()), n, skin, first, isPosed);
        }
        for (let i in 0..<bones.length by 8) { for (let k in i..<i + 4) { if (double(bones[k]) >= list.length) { throw wrong("le fichier est abîmé"); } } }

        let faces: int[] = [];
        let parts: Part[] = [];
        for (let key, s in stuffs) {
            if (s.faces.length == 0) { continue; }
            parts.push(Part { first: faces.length, count: s.faces.length, color: s.color, picture: s.picture, metallic: s.metallic, rough: s.rough, glassy: s.glassy,
                isLit: s.isLit, shine: s.shine, relief: s.relief, matter: s.matter, lights: s.lights });
            faces.pushAll(s.faces);
        }
        if (faces.length == 0) { throw wrong("il ne contient aucune face"); }
        return Model(corners, faces, parts, bones, if (isPosed) rest else null);
    }

    private method addSkin(skin: Json, count: int) {
        let joints = skin["joints"].items().map(j => j.toInt() ?? -1);
        if (joints.length == 0 || joints.any(j => j < 0 || j >= count)) { throw wrong("le fichier est abîmé"); }
        let m = if (skin["inverseBindMatrices"].isNull()) null else numbers(skin["inverseBindMatrices"].toInt(), 16);
        if (m != null && m.length < joints.length * 16) { throw wrong("le fichier est abîmé"); }
        for (let i, j in joints) { list.push(Bone { node: j, inverse: if (m == null) NOWHERE else linesOf(m.slice(i * 16, i * 16 + 16)) }); }
    }

    // Le fichier range ses matrices par colonnes.
    private method(double[12]) linesOf(m: double[]) { return [m[0], m[4], m[8], m[12], m[1], m[5], m[9], m[13], m[2], m[6], m[10], m[14]]; }

    private method(Joint) jointOf(n: Json) {
        if (!n["matrix"].isNull()) {
            let m = linesOf(listOf(n["matrix"], [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
            return split(m);
        }
        let t = listOf(n["translation"], [0, 0, 0]);
        let r = listOf(n["rotation"], [0, 0, 0, 1]);
        let s = listOf(n["scale"], [1, 1, 1]);
        return Joint { place: at(t[0], t[1], t[2]), turn: Turn { x: r[0], y: r[1], z: r[2], w: r[3] }.unit(), size: at(s[0], s[1], s[2]) };
    }

    // Retrouve la rotation et la taille dans une matrice.
    private method(Joint) split(m: double[12]) {
        var x = at(m[0], m[4], m[8]); let y = at(m[1], m[5], m[9]); let z = at(m[2], m[6], m[10]);
        let isTurned = x.dot(y.cross(z)) < 0;
        let size = at(x.size() * (if (isTurned) -1 else 1), y.size(), z.size());
        x = x.times(if (isTurned) -1 else 1).unit(at(1, 0, 0));
        let a = y.unit(at(0, 1, 0)); let b = z.unit(at(0, 0, 1));
        // Le plus grand des quatre nombres d'abord : les autres s'en déduisent sans perdre de précision.
        let w = 1 + x.x + a.y + b.z; let i = 1 + x.x - a.y - b.z; let j = 1 - x.x + a.y - b.z; let k = 1 - x.x - a.y + b.z;
        let turn = if (w >= max(i, max(j, k))) Turn { x: a.z - b.y, y: b.x - x.z, z: x.y - a.x, w: w }
            else if (i >= max(j, k)) Turn { x: i, y: x.y + a.x, z: b.x + x.z, w: a.z - b.y }
            else if (j >= k) Turn { x: x.y + a.x, y: j, z: a.z + b.y, w: b.x - x.z }
            else Turn { x: b.x + x.z, y: a.z + b.y, z: k, w: x.y - a.x };
        return Joint { place: at(m[3], m[7], m[11]), turn: turn.unit(), size: size };
    }

    private method(Move) moveOf(a: Json, number: int, count: int, before: Move[]) {
        let tracks: Track[] = [];
        var start = INFINITE;
        var end = 0.0;
        for (let c in a["channels"].items()) {
            let node = c["target"]["node"].toInt() ?? continue;
            let what = match (c["target"]["path"].text() ?? "") { "translation" => Moved.Place; "rotation" => Moved.Turn; "scale" => Moved.Size; else => null; } ?? continue;
            let samplers = a["samplers"].items();
            let n = c["sampler"].toInt() ?? -1;
            if (n < 0 || n >= samplers.length || node < 0 || node >= count) { throw wrong("le fichier est abîmé"); }
            let times = numbers(samplers[n]["input"].toInt(), 1);
            let wide = if (what == Moved.Turn) 4 else 3;
            let values = numbers(samplers[n]["output"].toInt(), wide);
            let kind = samplers[n]["interpolation"].text() ?? "LINEAR";
            if (times.length == 0 || values.length < times.length * wide * (if (kind == "CUBICSPLINE") 3 else 1)) { throw wrong("le fichier est abîmé"); }
            start = min(start, times[0]);
            end = max(end, times.last());
            tracks.push(Track { node: node, what: what, times: times, values: values, kind: kind });
        }
        var name = a["name"].text() ?? "";
        if (name == "") { name = "${number + 1}"; }
        if (before.any(m => m.name == name)) { name = "${name} ${number + 1}"; }
        // Blender commence à l'image 1 : ce qui précède le premier moment ne sert à rien.
        if (tracks.length > 0 && start != 0) {
            return Move { name: name, tracks: tracks.map(t => Track { node: t.node, what: t.what, times: t.times.map(x => x - start), values: t.values, kind: t.kind }), length: end - start };
        }
        return Move { name: name, tracks: tracks, length: end };
    }
}

private let INFINITE = 1.0 / 0;

// Un morceau de la mémoire du fichier.
private struct Span { bytes: int[]; start: int; step: int; }

// Des octets écrits en lettres : quatre lettres pour trois octets.
private method(int[]) decoded(text: string) {
    let all: int[] = [];
    var kept = 0;
    var count = 0;
    for (let c in text.toBytes()) {
        let n = if (c is 65..90) c - 65 else if (c is 97..122) c - 71 else if (c is 48..57) c + 4 else if (c is 43 or 45) 62 else if (c is 47 or 95) 63 else -1;
        if (n < 0) { continue; }
        kept = kept << 6 | n;
        count++;
        if (count == 4) { all.pushAll([kept >> 16 & 255, kept >> 8 & 255, kept & 255]); kept = 0; count = 0; }
    }
    if (count >= 2) { all.push(kept >> (count * 6 - 8) & 255); }
    if (count == 3) { all.push(kept >> 2 & 255); }
    return all;
}

method(Model) readScene(path: string) {
    let bytes = readBytes(path) ?? throw SceneError { message: "impossible de lire « ${path} »" };
    let wrong = (what: string) => SceneError { message: "${path} : ${what}" };
    var text = bytes;
    var inside: int[] = [];
    if (bytes.length >= 20 && bytes.littleIntAt(0, 4) == 0x46546C67) {
        // Un .glb : le texte, puis tout le reste, chacun avec sa longueur.
        let end = 20 + bytes.littleIntAt(12, 4);
        if (end > bytes.length) { throw wrong("le fichier est coupé, ou abîmé"); }
        text = bytes.slice(20, end);
        if (end + 8 <= bytes.length) { inside = bytes.slice(end + 8, min(end + 8 + bytes.littleIntAt(end, 4), bytes.length)); }
    }
    try {
        let doc = parseJson(text.toText() ?? throw wrong("ce n'est pas un fichier glTF"));
        return SceneReader { path: path, folder: path.substring(0, (path.lastIndexOf("/") ?? -1) + 1), doc: doc, inside: inside }.finish();
    } catch (e: JsonError) { throw wrong("ce n'est pas un fichier glTF. ${e.message}"); }
}
