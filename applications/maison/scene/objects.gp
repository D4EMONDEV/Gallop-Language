// Lire les objets des logiciels de 3D : un fichier .obj, du texte, et le fichier .mtl qui donne ses couleurs. Ce fichier sert à scene.gp : un programme
// n'en a pas besoin.
import scene;
import painter;
import shapes;

private let CREASE = 0.7;                   // deux faces qui se penchent moins que cela l'une vers l'autre forment un arrondi : 45 degrés

// Une matière du fichier .mtl.
private struct Matter { color: Color; picture: Image?; }

// Un triangle : ses coins, dans `points`, `spots` et `sides` ; -1 s'il ne le dit pas.
private struct Triangle { points: int[3]; spots: int[3]; sides: int[3]; }

private class Reader {
    let path: string;
    let folder: string;
    let points: Vector[] = [];
    let spots: Vector[] = [];
    let sides: Vector[] = [];
    let matters: Matter[string] = [];
    let groups: Triangle[][string] = [];    // les triangles de chaque matière
    var line: int = 0;

    method(SceneError) wrong(what: string) { return SceneError { message: "${path}, ligne ${line} : ${what}" }; }

    method(double) number(words: string[], i: int) {
        if (i >= words.length) { throw wrong("il manque un nombre"); }
        return words[i].toDouble() ?? throw wrong("« ${words[i]} » n'est pas un nombre");
    }

    method(Vector) vector(words: string[]) { return at(number(words, 1), number(words, 2), number(words, 3)); }

    // Un numéro d'un coin : 1 est le premier, -1 le dernier lu.
    method(int) index(text: string, count: int) {
        let n = text.toInt() ?? throw wrong("« ${text} » n'est pas un numéro");
        let i = if (n < 0) count + n else n - 1;
        if (i < 0 || i >= count) { throw wrong("le numéro ${n} ne désigne rien : il y en a ${count}"); }
        return i;
    }

    method read(lines: string[]) {
        var matter = "";
        for (let text in lines) {
            line++;
            let words = text.replace("\t", " ").split(" ").filter(w => w != "");
            if (words.length == 0) { continue; }
            match (words[0]) {
                "v" => points.push(vector(words));
                "vn" => sides.push(vector(words));
                "vt" => spots.push(at(number(words, 1), if (words.length > 2) 1 - number(words, 2) else 0, 0));
                "f" => face(words, matter);
                "usemtl" => { matter = rest(text, "usemtl"); }
                "mtllib" => readMatters("${folder}${rest(text, "mtllib")}");
                else => { }
            }
        }
    }

    private method(string) rest(text: string, word: string) { return text.trim().substring(word.length, text.trim().length).trim(); }

    private method face(words: string[], matter: string) {
        if (words.length < 4) { throw wrong("une face a au moins trois coins"); }
        let corners: int[3][] = [];
        for (let i in 1..<words.length) {
            let p = words[i].split("/");
            corners.push([index(p[0], points.length), if (p.length > 1 && p[1] != "") index(p[1], spots.length) else -1,
                if (p.length > 2 && p[2] != "") index(p[2], sides.length) else -1]);
        }
        if (groups[matter] == null) { groups[matter] = []; }
        let group = groups[matter]!;
        for (let i in 2..<corners.length) {         // une face de plus de trois coins se découpe en éventail
            let a = corners[0]; let b = corners[i - 1]; let c = corners[i];
            group.push(Triangle { points: [a[0], b[0], c[0]], spots: [a[1], b[1], c[1]], sides: [a[2], b[2], c[2]] });
        }
    }

    // Les matières. Sans leur fichier, tout reste blanc.
    private method readMatters(file: string) {
        let lines = readLines(file) ?? return;
        var name = "";
        for (let text in lines) {
            let words = text.replace("\t", " ").split(" ").filter(w => w != "");
            if (words.length == 0) { continue; }
            match (words[0]) {
                "newmtl" => { name = rest(text, "newmtl"); matters[name] = Matter { color: Color.White, picture: null }; }
                "Kd" => change(name, m => m with { color: tint(words, m.color.alpha()) });
                "d" => change(name, m => m with { color: rgb(m.color.red(), m.color.green(), m.color.blue(), round(number(words, 1) * 255)) });
                "map_Kd" => {
                    let whole = rest(text, "map_Kd");
                    let picture = "${folder}${(if (whole.startsWith("-")) words.last() else whole).replace("\\", "/")}";     // après des options, le dernier mot
                    try { let i = loadImage(picture); change(name, m => m with { picture: i }); }
                    catch (e: MediaError) { throw SceneError { message: "${file} : ${e.message}" }; }
                }
                else => { }
            }
        }
    }

    private method change(name: string, how: (Matter) => Matter) { if (let m = matters[name]) { matters[name] = how(m); } }

    // Ces fichiers donnent la quantité de lumière, comme Blender, et un écran attend une autre échelle.
    private method(Color) tint(words: string[], alpha: int) {
        let part = (i: int) => round(pow(max(0, min(number(words, i), 1)), 1 / 2.2) * 255);
        return rgb(part(1), part(2), part(3), alpha);
    }

    method(Model) finish() {
        let b = Builder { };
        let parts: Part[] = [];
        let known: int[int] = [];                   // les coins déjà faits : chacun ne l'est qu'une fois
        let rounds = Rounds { reader: this };
        for (let name, group in groups) {
            let first = b.faces.length;
            for (let t in group) {
                let flat = faceSide(t);
                for (let k in 0..<3) {
                    let point = t.points[k]; let spot = t.spots[k]; let side = t.sides[k];
                    let key = point << 42 | (spot + 1) << 21 | side + 1;
                    let isKept = side >= 0 && max(point, max(spot, side)) < 1 << 21 - 1;
                    if (isKept && let n = known[key]) { b.faces.push(n); continue; }
                    let place = if (spot >= 0) spots[spot] else at(0, 0, 0);
                    let n = b.corner(points[point], if (side >= 0) sides[side].unit(flat) else rounds.sideOf(point, flat), place.x, place.y);
                    if (isKept) { known[key] = n; }
                    b.faces.push(n);
                }
            }
            let m = matters[name] ?? Matter { color: Color.White, picture: null };
            parts.push(Part { first: first, count: b.faces.length - first, color: if (m.picture == null) m.color else rgb(255, 255, 255, m.color.alpha()),
                picture: m.picture });
        }
        return Model(b.corners, b.faces, parts, [], null);
    }

    method(Vector) faceSide(t: Triangle) {
        let a = points[t.points[0]];
        return points[t.points[1]].minus(a).cross(points[t.points[2]].minus(a)).unit(at(0, 1, 0));
    }
}

// Pour un fichier qui ne dit pas vers où regardent ses coins : ceux d'un arrondi regardent entre leurs faces, ceux d'une arête restent nets.
private class Rounds {
    let reader: Reader;
    private var sides: Vector[][] = [];     // pour chaque point, vers où regardent les faces autour de lui

    method(Vector) sideOf(point: int, flat: Vector) {
        if (sides.length == 0) {
            for (let p in reader.points) { sides.push([]); }
            for (let name, group in reader.groups) {
                for (let t in group) { let side = reader.faceSide(t); for (let p in t.points) { sides[p].push(side); } }
            }
        }
        var sum = at(0, 0, 0);
        for (let s in sides[point]) { if (s.dot(flat) > CREASE) { sum = sum.plus(s); } }
        return sum.unit(flat);
    }
}

method(Model) readObject(path: string) {
    let lines = readLines(path) ?? throw SceneError { message: "impossible de lire « ${path} »" };
    let r = Reader { path: path, folder: path.substring(0, (path.lastIndexOf("/") ?? -1) + 1) };
    r.read(lines);
    if (r.groups.length == 0) { throw SceneError { message: "« ${path} » ne contient aucune face" }; }
    return r.finish();
}
