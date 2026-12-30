// Les formes simples, faites de triangles. Ce fichier sert à scene.gp : un programme n'en a pas besoin.
import scene;
import painter;

private let AROUND = 48;                    // combien de côtés a un rond

// Un modèle en train de se faire, coin par coin.
class Builder {
    let corners: float[] = [];
    let faces: int[] = [];

    // Ajoute un coin, et donne son numéro.
    method(int) corner(p: Vector, side: Vector, u: double, v: double) {
        for (let x in [p.x, p.y, p.z, side.x, side.y, side.z, u, v]) { corners.push(float(x)); }
        return corners.length / 8 - 1;
    }

    // Deux triangles, entre quatre coins qui se suivent.
    method square(a: int, b: int, c: int, d: int) { faces.pushAll([a, b, c, a, c, d]); }

    method(Model) finish() {
        return Model(corners, faces, [Part { first: 0, count: faces.length, color: Color.White, picture: null }], [], null);
    }
}

method(Model) cubeModel() {
    let b = Builder { };
    let face = (side: Vector, right: Vector, top: Vector) => {
        let corner = (u: double, v: double) => b.corner(side.times(0.5).plus(right.times(u - 0.5)).plus(top.times(0.5 - v)), side, u, v);
        b.square(corner(0, 1), corner(1, 1), corner(1, 0), corner(0, 0));
    };
    face(at(0, 0, 1), at(1, 0, 0), at(0, 1, 0));
    face(at(1, 0, 0), at(0, 0, -1), at(0, 1, 0));
    face(at(0, 0, -1), at(-1, 0, 0), at(0, 1, 0));
    face(at(-1, 0, 0), at(0, 0, 1), at(0, 1, 0));
    face(at(0, 1, 0), at(1, 0, 0), at(0, 0, -1));
    face(at(0, -1, 0), at(1, 0, 0), at(0, 0, 1));
    return b.finish();
}

// L'image fait le tour : son milieu est devant.
private method(Vector) around(u: double) { return at(sin((u - 0.5) * 2 * PI), 0, cos((u - 0.5) * 2 * PI)); }

method(Model) ballModel() {
    let b = Builder { };
    let rows = AROUND / 2;
    for (let row in 0..rows) {
        let v = double(row) / rows;
        for (let i in 0..AROUND) {
            let u = double(i) / AROUND;
            let p = around(u).times(sin(v * PI)).plus(at(0, cos(v * PI), 0));
            b.corner(p, p, u, v);
        }
    }
    let wide = AROUND + 1;
    for (let row in 0..<rows) { for (let i in 0..<AROUND) { b.square((row + 1) * wide + i, (row + 1) * wide + i + 1, row * wide + i + 1, row * wide + i); } }
    return b.finish();
}

// Un rond à plat, à cette hauteur.
private method disc(b: Builder, y: double, side: Vector) {
    let middle = b.corner(at(0, y, 0), side, 0.5, 0.5);
    for (let i in 0..AROUND) {
        let p = around(double(i) / AROUND);
        b.corner(at(p.x, y, p.z), side, 0.5 + p.x / 2, 0.5 + p.z / 2 * side.y);
        if (i > 0) { b.faces.pushAll([middle, middle + i, middle + i + 1]); }
    }
}

method(Model) tubeModel() {
    let b = Builder { };
    for (let i in 0..AROUND) {
        let u = double(i) / AROUND;
        let p = around(u);
        let low = b.corner(at(p.x, -0.5, p.z), p, u, 1);
        b.corner(at(p.x, 0.5, p.z), p, u, 0);
        if (i > 0) { b.square(low - 2, low, low + 1, low - 1); }
    }
    disc(b, 0.5, at(0, 1, 0));
    disc(b, -0.5, at(0, -1, 0));
    return b.finish();
}

method(Model) hornModel() {
    let b = Builder { };
    for (let i in 0..AROUND) {
        let u = double(i) / AROUND;
        let p = around(u);
        let side = p.plus(at(0, 1, 0)).unit(p);
        let low = b.corner(at(p.x, -0.5, p.z), side, u, 1);
        b.corner(at(0, 0.5, 0), side, u, 0);
        if (i > 0) { b.faces.pushAll([low - 2, low, low - 1]); }
    }
    disc(b, -0.5, at(0, -1, 0));
    return b.finish();
}

// Autant de carreaux de chaque côté.
method(Model) sheetModel(count: int) {
    let b = Builder { };
    for (let row in 0..count) {
        for (let i in 0..count) { b.corner(at(double(i) / count - 0.5, 0, double(row) / count - 0.5), at(0, 1, 0), double(i) / count, double(row) / count); }
    }
    let wide = count + 1;
    for (let row in 0..<count) { for (let i in 0..<count) { b.square((row + 1) * wide + i, (row + 1) * wide + i + 1, row * wide + i + 1, row * wide + i); } }
    return b.finish();
}
