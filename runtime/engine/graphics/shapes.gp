// --- Remplir une forme, aux bords adoucis ---------------------------------------------------------------------
// Une forme est la liste de ses côtés, en pixels de l'écran : x0, y0, x1, y1. Un point est dedans si la forme en fait le tour. Pour la remplir, chaque
// côté note dans Drawing.cover ce qu'il change à la part de chaque pixel qu'elle recouvre ; de gauche à droite, leur somme donne cette part.

private let EDGE_SIZE = 32;

private method addEdge(x0: double, y0: double, x1: double, y1: double) {
    if (Drawing.edgeCount == Drawing.edgeRoom) {
        let old = Drawing.edgeRoom * EDGE_SIZE;
        let room = Drawing.edgeRoom * 2 + 64;
        Engine.lastly = codeOf("cleanDrawing");
        Drawing.edges = if (old == 0) take(room * EDGE_SIZE) else widen(Drawing.edges, old, old, room * EDGE_SIZE);
        Drawing.edgeRoom = room;
    }
    let e = Drawing.edges + Drawing.edgeCount * EDGE_SIZE;
    poke(e, bitsOf(x0));
    poke(e + 8, bitsOf(y0));
    poke(e + 16, bitsOf(x1));
    poke(e + 24, bitsOf(y1));
    Drawing.edgeCount++;
}

private method changeCover(at: int, by: double) { poke(at, bitsOf(realOf(peek(at)) + by)); }

// Un côté dans une seule ligne de pixels, de xa à xb. `d` : la hauteur parcourue, négative vers le haut.
private method coverCell(row: int, xa: double, xb: double, d: double) {
    let x0 = min(xa, xb);
    let x1 = max(xa, xb);
    let i0 = int(x0);
    let i1 = ceil(x1);
    let at = row + i0 * 8;
    if (i1 <= i0 + 1) {
        let part = d * (0.5 * (x0 + x1) - double(i0));
        changeCover(at, d - part);
        changeCover(at + 8, part);
        return;
    }
    let s = 1.0 / (x1 - x0);
    let f0 = x0 - double(i0);
    let f1 = x1 - double(i1) + 1.0;
    let first = 0.5 * s * (1.0 - f0) * (1.0 - f0);
    let last = 0.5 * s * f1 * f1;
    changeCover(at, d * first);
    if (i1 == i0 + 2) { changeCover(at + 8, d * (1.0 - first - last)); }
    else {
        let second = s * (1.5 - f0);
        changeCover(at + 8, d * (second - first));
        for (let i in i0 + 2..<i1 - 1) { changeCover(row + i * 8, d * s); }
        changeCover(row + (i1 - 1) * 8, d * (1.0 - (second + double(i1 - i0 - 3) * s) - last));
    }
    changeCover(row + i1 * 8, d * last);
}

// De même, mais xa et xb peuvent sortir de la partie visible, large de w : ce qui est à gauche compte encore, pas ce qui est à droite. `range` : la partie
// touchée de cette ligne.
private method coverRow(row: int, range: int, w: int, xa: double, xb: double, d: double) {
    let wide = double(w);
    if (xa >= wide && xb >= wide) { poke(range + 8, w); return; }
    if (xa <= 0.0 && xb <= 0.0) {
        poke(range, 0);
        poke(range + 8, max(peek(range + 8), 1));
        coverCell(row, 0.0, 0.0, d);
        return;
    }
    if (min(xa, xb) < 0.0 || max(xa, xb) > wide) {
        let cut = if (min(xa, xb) < 0.0) 0.0 else wide;
        let part = (cut - xa) / (xb - xa);
        coverRow(row, range, w, xa, cut, d * part);
        coverRow(row, range, w, cut, xb, d * (1.0 - part));
        return;
    }
    poke(range, min(peek(range), int(min(xa, xb))));
    poke(range + 8, max(peek(range + 8), int(max(xa, xb)) + 1));
    coverCell(row, xa, xb, d);
}

// Remplit la forme, puis l'oublie : dans une image, ou dans `mask`, qui reçoit de 0 à 255 pour chaque pixel.
private method fillShape(c: int, color: int, mask: int, w: int, h: int) {
    let edges = Drawing.edges;
    let count = Drawing.edgeCount;
    Drawing.edgeCount = 0;
    if (count == 0) { return; }
    var x0 = 1e300; var y0 = 1e300; var x1 = -1e300; var y1 = -1e300;
    for (let i in 0..<count) {
        let e = edges + i * EDGE_SIZE;
        let ax = realOf(peek(e)); let ay = realOf(peek(e + 8)); let bx = realOf(peek(e + 16)); let by = realOf(peek(e + 24));
        if (!isUsable(ax + ay + bx + by)) { return; }       // une division par zéro dans le programme : rien à montrer
        x0 = min(x0, min(ax, bx)); x1 = max(x1, max(ax, bx));
        y0 = min(y0, min(ay, by)); y1 = max(y1, max(ay, by));
    }
    if (!(x1 > 0.0 && y1 > 0.0 && x0 < double(w) && y0 < double(h))) { return; }        // dehors
    let left = int(max(x0, 0.0));
    let top = int(max(y0, 0.0));
    let wide = ceil(min(x1, double(w))) - left;
    let tall = ceil(min(y1, double(h))) - top;
    if (wide <= 0 || tall <= 0) { return; }
    let stride = (wide + 2) * 8;
    if (stride * tall > Drawing.coverRoom) {    // toujours rempli de zéros entre deux formes
        if (Drawing.coverRoom > 0) { give(Drawing.cover, Drawing.coverRoom); }
        Drawing.coverRoom = stride * tall;
        Drawing.cover = take(Drawing.coverRoom);
        fillBytes(Drawing.cover, 0, Drawing.coverRoom);
    }
    if (tall * 16 > Drawing.rowRoom) {
        if (Drawing.rowRoom > 0) { give(Drawing.rows, Drawing.rowRoom); }
        Drawing.rowRoom = tall * 16;
        Drawing.rows = take(Drawing.rowRoom);
    }
    let rows = Drawing.rows;
    for (let y in 0..<tall) {
        poke(rows + y * 16, wide);
        poke(rows + y * 16 + 8, 0);
    }
    for (let i in 0..<count) { coverEdge(edges + i * EDGE_SIZE, left, top, wide, tall, stride); }
    for (let y in 0..<tall) {
        let row = Drawing.cover + y * stride;
        let last = peek(rows + y * 16 + 8);
        let at = (top + y) * w + left;
        var sum = 0.0;
        var x = peek(rows + y * 16);
        while (x <= last) {
            sum += realOf(peek(row + x * 8));
            poke(row + x * 8, 0);
            var next = x + 1;
            while (next <= last && peek(row + next * 8) << 1 == 0) { next++; }      // l'intérieur : partout la même part
            let part = abs(sum);
            let a = if (part >= 1.0) 255 else int(part * 255.0 + 0.5);
            let size = min(next, wide) - x;
            if (a > 0 && size > 0) {
                if (mask != 0) { fillBytes(mask + at + x, a, size); }
                else { paintRow(peek(c + PIXELS) + (at + x) * 4, size, if (a == 255) color else shade(color, a)); }
            }
            x = next;
        }
    }
}

private method coverEdge(e: int, left: int, top: int, wide: int, tall: int, stride: int) {
    var ax = realOf(peek(e)); var ay = realOf(peek(e + 8)); var bx = realOf(peek(e + 16)); var by = realOf(peek(e + 24));
    let sign = if (ay < by) 1.0 else -1.0;
    if (ay > by) {
        let x = ax; ax = bx; bx = x;
        let y = ay; ay = by; by = y;
    }
    ay -= double(top);
    var ya = max(ay, 0.0);
    let yb = min(by - double(top), double(tall));
    if (!(ya < yb)) { return; }
    let slope = (bx - ax) / (by - double(top) - ay);
    ax -= double(left);
    var y = int(ya);
    while (ya < yb) {
        let end = min(double(y + 1), yb);
        coverRow(Drawing.cover + y * stride, Drawing.rows + y * 16, wide, ax + (ya - ay) * slope, ax + (end - ay) * slope, (end - ya) * sign);
        ya = end;
        y++;
    }
}

private method paintShape(c: int, color: int) {
    imageTouch(c);
    fillShape(c, mixColor(color), 0, peek(c + WIDE), peek(c + TALL));
}

// --- Formes. Les coordonnées sont celles du programme. ---

// Un rectangle droit, en pixels de l'écran. Un côté qui tombe au milieu d'un pixel ne le colore qu'en partie.
private method fillBox(c: int, ax: double, ay: double, bx: double, by: double, color: int) {
    if (!(bx > ax && by > ay) || !isUsable(ax + bx + ay + by)) { return; }
    let x0 = max(ax, 0.0);
    let y0 = max(ay, 0.0);
    let x1 = min(bx, double(peek(c + WIDE)));
    let y1 = min(by, double(peek(c + TALL)));
    if (x1 <= x0 || y1 <= y0) { return; }
    let left = int(x0);
    let right = ceil(x1);
    let partOf = (color: int, part: double) => if (part > 0.998) color else shade(color, int(part * 255.0 + 0.5));
    for (let y in int(y0)..<ceil(y1)) {
        let row = rowOf(c, y);
        let full = partOf(color, min(y1, double(y + 1)) - max(y0, double(y)));
        putPixel(row + left * 4, partOf(full, min(x1, double(left + 1)) - x0));
        if (right - left == 1) { continue; }
        putPixel(row + (right - 1) * 4, partOf(full, x1 - double(right - 1)));
        paintRow(row + (left + 1) * 4, right - left - 2, full);
    }
}

private method drawBox(c: int, x: double, y: double, w: double, h: double, color: int) {
    imageTouch(c);
    let s = densityOf(c);
    fillBox(c, min(x, x + w) * s, min(y, y + h) * s, max(x, x + w) * s, max(y, y + h) * s, mixColor(color));
}

// Relie ce point au précédent.
private method lineTo(x: double, y: double) {
    if (Drawing.hasLast) { addEdge(Drawing.lastX, Drawing.lastY, x, y); }
    Drawing.lastX = x;
    Drawing.lastY = y;
    Drawing.hasLast = true;
}

// Un tour d'ellipse, ou un quart, par petits segments.
private method addArc(x: double, y: double, rx: double, ry: double, from: double, to: double) {
    let r = max(abs(rx), abs(ry));
    let step = if (r > 0.2) acos(1.0 - 0.1 / r) * 2.0 else 1.0;
    let wanted = abs(to - from) / min(step, 0.5);
    let count = if (wanted < 2000.0) ceil(wanted) else 2000;
    for (let i in 0..count) {
        let a = from + (to - from) * double(i) / double(count);
        lineTo(x + rx * cos(a), y + ry * sin(a));
    }
}

// `turn` : 1, ou -1 pour creuser un trou.
private method addEllipse(x: double, y: double, rx: double, ry: double, turn: double) {
    Drawing.hasLast = false;
    if (rx > 0.0 && ry > 0.0) { addArc(x, y, rx, ry, 0.0, 2.0 * PI * turn); }
}

// `thickness` 0 : pleine ; sinon, un trait à l'intérieur du bord.
private method drawEllipse(c: int, x: double, y: double, rx: double, ry: double, thickness: double, color: int) {
    let s = densityOf(c);
    addEllipse(x * s, y * s, rx * s, ry * s, 1.0);
    if (thickness > 0.0) { addEllipse(x * s, y * s, (rx - thickness) * s, (ry - thickness) * s, -1.0); }
    paintShape(c, color);
}

private method addBox(x: double, y: double, w: double, h: double, radius: double, isHole: bool) {
    if (!(w > 0.0 && h > 0.0)) { return; }
    let r = max(min(radius, min(w, h) / 2.0), 0.0);
    Drawing.hasLast = false;
    let first = Drawing.edgeCount;
    for (let i in 0..3) {
        let k = if (isHole) 3 - i else i;
        let start = double(k) * PI / 2.0;
        let end = start + PI / 2.0;
        addArc(if (k == 0 || k == 3) x + w - r else x + r, if (k < 2) y + h - r else y + r, r, r, if (isHole) end else start, if (isHole) start else end);
    }
    let e = Drawing.edges + first * EDGE_SIZE;
    lineTo(realOf(peek(e)), realOf(peek(e + 8)));
}

// Un rectangle aux coins ronds, ou droits si `radius` vaut 0 ; plein, ou un trait à l'intérieur du bord.
private method drawRoundBox(c: int, x: double, y: double, w: double, h: double, radius: double, thickness: double, color: int) {
    let s = densityOf(c);
    let t = thickness * s;
    let left = min(x, x + w) * s;
    let top = min(y, y + h) * s;
    let wide = abs(w) * s;
    let tall = abs(h) * s;
    addBox(left, top, wide, tall, radius * s, false);
    if (t > 0.0) { addBox(left + t, top + t, wide - 2.0 * t, tall - 2.0 * t, radius * s - t, true); }
    paintShape(c, color);
}

// Un trait aux bouts ronds.
private method addLine(x0: double, y0: double, x1: double, y1: double, thickness: double) {
    let a = atan2(y1 - y0, x1 - x0);
    let r = thickness / 2.0;
    Drawing.hasLast = false;
    let first = Drawing.edgeCount;
    addArc(x1, y1, r, r, a - PI / 2.0, a + PI / 2.0);
    addArc(x0, y0, r, r, a + PI / 2.0, a + 3.0 * PI / 2.0);
    let e = Drawing.edges + first * EDGE_SIZE;
    lineTo(realOf(peek(e)), realOf(peek(e + 8)));
}

private method drawLine(c: int, ax: double, ay: double, bx: double, by: double, thickness: double, color: int) {
    let s = densityOf(c);
    let t = max(thickness * s, 1.0);
    if (!isUsable((ax + ay + bx + by) * s)) { return; }
    let near = (v: double) => max(min(v * s, 1e9), -1e9);
    let x0 = near(ax); let y0 = near(ay); let x1 = near(bx); let y1 = near(by);
    if (t <= 2.5 && (x0 == x1 || y0 == y1)) {
        // Un trait fin et droit tombe juste sur les pixels, au lieu d'en griser deux à moitié.
        let wide = round(t);
        let left = floor(min(x0, x1));
        let top = floor(min(y0, y1));
        let x = if (y0 == y1) left else left - wide / 2;
        let y = if (y0 == y1) top - wide / 2 else top;
        let right = if (y0 == y1) max(floor(max(x0, x1)), left + 1) else x + wide;
        let bottom = if (y0 == y1) y + wide else max(floor(max(y0, y1)), top + 1);
        imageTouch(c);
        fillBox(c, double(x), double(y), double(right), double(bottom), mixColor(color));
        return;
    }
    addLine(x0, y0, x1, y1, t);
    paintShape(c, color);
}

// Des points x, y, x, y... `thickness` 0 : remplit la forme qu'ils entourent ; sinon, en trace le tour.
private method drawPolygon(c: int, list: int, length: int, thickness: double, color: int) {
    let s = densityOf(c);
    let points = peek(list + 32);
    let count = length / 2;
    for (let i in 0..<count) {
        let a = points + i * 16;
        let b = points + (i + 1) % count * 16;
        let x0 = realOf(peek(a)) * s; let y0 = realOf(peek(a + 8)) * s; let x1 = realOf(peek(b)) * s; let y1 = realOf(peek(b + 8)) * s;
        if (thickness > 0.0) { addLine(x0, y0, x1, y1, max(thickness * s, 1.0)); } else { addEdge(x0, y0, x1, y1); }
    }
    paintShape(c, color);
}

private method drawPoint(c: int, x: int, y: int, color: int) {
    if (x < 0 || y < 0 || x >= peek(c + SEEN_WIDE) || y >= peek(c + SEEN_TALL)) { return; }
    if (densityOf(c) != 1.0) { drawBox(c, double(x), double(y), 1.0, 1.0, color); return; }
    if (peek(c + HALF) != 0 || peek(c + SIZED) != 0) { imageTouch(c); }
    putPixel(rowOf(c, y) + x * 4, mixColor(color));
}
