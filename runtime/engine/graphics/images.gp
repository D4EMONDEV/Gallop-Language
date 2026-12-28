// --- Les dessins ----------------------------------------------------------------------------------------------
// Les fichiers de ce dossier ne s'ajoutent au moteur que si le programme dessine. runtime/graphics.gp annonce leurs méthodes sous un autre
// nom : gp_image_new y est imageNew.

// Une image : ses mesures, puis l'adresse de ses pixels. Chacun occupe 4 octets, 0xAARRGGBB, où les couleurs sont déjà multipliées par l'opacité.
private let WIDE = 0;                       // en pixels de l'écran
private let TALL = 8;
private let SEEN_WIDE = 16;                 // la taille que voit le programme
private let SEEN_TALL = 24;
private let DENSITY = 32;                   // pixels de l'écran pour un pixel du programme : 2 sur un écran très fin
private let PIXELS = 40;
private let HALF = 48;                      // la même deux fois plus petite, et à la dernière taille montrée ; oubliées si elle change
private let SIZED = 56;
private let IS_ROUGH = 64;                  // elle est tirée d'une autre sans adoucir les pixels
private let IMAGE_SIZE = 72;

private let LARGEST = 16384;                // le plus grand côté d'une image

// Ce qui sert aux dessins, et que chaque tâche a pour elle seule.
private class Drawing {
    static var problem: int = 0;            // la raison du dernier échec : un texte, ou 0
    static var edges: int = 0;              // la forme en cours : voir shapes.gp
    static var edgeCount: int = 0;
    static var edgeRoom: int = 0;
    static var cover: int = 0;
    static var coverRoom: int = 0;
    static var rows: int = 0;
    static var rowRoom: int = 0;
    static var lastX: double = 0.0;
    static var lastY: double = 0.0;
    static var hasLast: bool = false;
    static var fonts: int = 0;              // les polices lues, puis les habituelles : voir fonts.gp
    static var fontCount: int = 0;
    static var usualCount: int = 0;
    static var tried: int = 0;              // combien de polices habituelles on a cherchées
    static var glyphs: int = 0;
    static var glyphCount: int = 0;
    static var windows: int = 0;            // toutes les fenêtres, et les choix de fichiers sans réponse : voir windows.gp
    static var requests: int = 0;
}

// Un fil qui disparaît rend ce qu'il gardait pour ses dessins.
private method cleanDrawing() {
    release(Drawing.problem);
    if (Drawing.edgeRoom > 0) { give(Drawing.edges, Drawing.edgeRoom * EDGE_SIZE); }
    if (Drawing.coverRoom > 0) { give(Drawing.cover, Drawing.coverRoom); }
    if (Drawing.rowRoom > 0) { give(Drawing.rows, Drawing.rowRoom); }
    if (Drawing.fonts != 0) { dropFonts(); }
}

private method(int) drawFail(why: string) {
    release(Drawing.problem);
    Drawing.problem = again(addressOf(why));
    Engine.lastly = codeOf("cleanDrawing");
    return 0;
}
private method(int) drawProblem() { return if (Drawing.problem == 0) textOf(0, 0) else again(Drawing.problem); }

private method(double) densityOf(i: int) { return realOf(peek(i + DENSITY)); }
private method(int) pixelCount(i: int) { return peek(i + WIDE) * peek(i + TALL); }
private method(int) rowOf(i: int, y: int) { return peek(i + PIXELS) + y * peek(i + WIDE) * 4; }

// Une image dont les pixels peuvent contenir n'importe quoi.
private method(int) newSheet(width: int, height: int) {
    let i = newBlock(IMAGE_SIZE);
    poke(i + WIDE, width);
    poke(i + TALL, height);
    poke(i + SEEN_WIDE, width);
    poke(i + SEEN_TALL, height);
    poke(i + DENSITY, bitsOf(1.0));
    poke(i + PIXELS, take(max(width * height * 4, 8)));
    return i;
}
private method givePixels(i: int) { give(peek(i + PIXELS), max(pixelCount(i) * 4, 8)); }

private method imageFree(i: int) {
    if (i == 0) { return; }
    imageTouch(i);
    givePixels(i);
    give(i, IMAGE_SIZE);
}

// Elle va changer : ce qui en a été tiré ne lui ressemblera plus.
private method imageTouch(i: int) {
    if (peek(i + HALF) != 0) { imageFree(peek(i + HALF)); poke(i + HALF, 0); }
    if (peek(i + SIZED) != 0) { imageFree(peek(i + SIZED)); poke(i + SIZED, 0); }
}

private method(int) imageNew(width: int, height: int) {
    if (!isPossible(width, height)) { return 0; }
    let i = newSheet(width, height);
    fillBytes(peek(i + PIXELS), 0, width * height * 4);
    return i;
}

// Une autre tâche reçoit une copie de l'image.
private method(int) holdImage(i: int) {
    if (i == 0) { return 0; }
    let copy = take(IMAGE_SIZE);
    copyWords(copy, i, IMAGE_SIZE);
    let size = max(pixelCount(i) * 4, 8);
    let pixels = take(size);
    copyWords(pixels, peek(i + PIXELS), size);
    poke(copy + PIXELS, pixels);
    poke(copy + HALF, 0);
    poke(copy + SIZED, 0);
    return copy;
}

private method(int) imageWidth(i: int) { return peek(i + SEEN_WIDE); }
private method(int) imageHeight(i: int) { return peek(i + SEEN_TALL); }
private method(int) imageRealWidth(i: int) { return peek(i + WIDE); }
private method(int) imageRealHeight(i: int) { return peek(i + TALL); }

// --- Couleurs ---

// c * a / 255, pour les quatre parties d'une couleur à la fois, chacune sur 16 bits.
private method(int) shade(c: int, a: int) {
    let t = (c & 0x00FF00FF | (c & 0xFF00FF00) << 24) * a + 0x0080008000800080;
    let v = t + (t >>> 8 & 0x00FF00FF00FF00FF) >>> 8 & 0x00FF00FF00FF00FF;
    return v & 0xFFFFFFFF | v >>> 24;
}

// Pose cette couleur sur ce pixel.
private method putPixel(at: int, c: int) { poke4(at, if (c >>> 24 == 255) c else c + shade(peek4(at), 255 - (c >>> 24))); }

// 0xRRGGBBAA, comme dans Gallop.
private method(int) mixColor(c: int) { return shade(0xFF000000 | c >>> 8 & 0xFFFFFF, c & 255); }

// L'inverse : la couleur sans son opacité, 0xAARRGGBB.
private method(int) plainColor(c: int) {
    let a = c >>> 24;
    if (a is 0 or 255) { return if (a == 0) 0 else c; }
    let part = (shift: int) => ((c >>> shift & 255) * 255 + a / 2) / a << shift;
    return a << 24 | part(16) | part(8) | part(0);
}

private method(int) imageColor(i: int, x: int, y: int) {
    let width = peek(i + SEEN_WIDE);
    let height = peek(i + SEEN_TALL);
    if (x < 0 || y < 0 || x >= width || y >= height) { return 0; }
    let at = int((double(x) + 0.5) * double(peek(i + WIDE)) / double(width));
    let c = plainColor(peek4(rowOf(i, int((double(y) + 0.5) * double(peek(i + TALL)) / double(height))) + at * 4));
    return (c & 0xFFFFFF) << 8 | c >>> 24;
}

// Tous ses pixels, ligne après ligne : 0xAARRGGBB, sans la multiplication par l'opacité. `list` est vide.
private method imagePixels(i: int, list: int) {
    let width = peek(i + SEEN_WIDE);
    let height = peek(i + SEEN_TALL);
    let isPlain = width == peek(i + WIDE) && height == peek(i + TALL);
    widenList(list, width * height, 8);
    var to = peek(list + 32);
    for (let y in 0..<height) {
        let row = if (isPlain) rowOf(i, y) else 0;
        for (let x in 0..<width) {
            if (isPlain) {
                let c = peek4(row + x * 4);
                poke(to, if (c >>> 24 == 255) c else plainColor(c));
            } else {
                let c = imageColor(i, x, y);
                poke(to, c >>> 8 | (c & 255) << 24);
            }
            to += 8;
        }
    }
    poke(list + 16, width * height);
}

private method(bool) isPossible(width: int, height: int) {
    if (width >= 1 && height >= 1 && width <= LARGEST && height <= LARGEST) { return true; }
    drawFail("taille impossible : ${width} x ${height} ; chaque côté va de 1 à ${LARGEST}");
    return false;
}

// L'inverse : elle devient ces pixels, étirés s'il le faut.
private method(bool) drawPixels(c: int, list: int, width: int, height: int) {
    if (!isPossible(width, height)) { return false; }
    let count = peek(list + 16);
    if (count != width * height) {
        drawFail("setPixels veut un nombre par pixel, ${width * height} pour ${width} x ${height}, et en reçoit ${count}");
        return false;
    }
    imageTouch(c);
    let isPlain = width == peek(c + WIDE) && height == peek(c + TALL);
    let sheet = if (isPlain) c else newSheet(width, height);
    let from = peek(list + 32);
    let to = peek(sheet + PIXELS);
    for (let i in 0..<count) {
        let color = peek(from + i * 8) & 0xFFFFFFFF;
        poke4(to + i * 4, if (color >>> 24 == 255) color else shade(0xFF000000 | color & 0xFFFFFF, color >>> 24));
    }
    if (isPlain) { return true; }
    fillBytes(peek(c + PIXELS), 0, pixelCount(c) * 4);
    drawImage(c, sheet, 0.0, 0.0, double(peek(c + SEEN_WIDE)), double(peek(c + SEEN_TALL)), 0.0, true);
    imageFree(sheet);
    return true;
}

// Un rectangle de cette image, dans une nouvelle. Ce qui dépasse est transparent.
private method(int) imagePart(i: int, x: int, y: int, width: int, height: int) {
    let part = imageNew(width, height);
    if (part == 0 || max(abs(x), abs(y)) > LARGEST) { return part; }
    let wide = double(peek(i + WIDE)) / double(peek(i + SEEN_WIDE));
    let tall = double(peek(i + TALL)) / double(peek(i + SEEN_TALL));
    let left = round(double(x) * wide);
    let top = round(double(y) * tall);
    let w = max(round(double(width) * wide), 1);
    let h = max(round(double(height) * tall), 1);
    if (w != width || h != height) {
        givePixels(part);
        poke(part + WIDE, w);
        poke(part + TALL, h);
        poke(part + PIXELS, take(max(w * h * 4, 8)));
        fillBytes(peek(part + PIXELS), 0, w * h * 4);
    }
    poke(part + DENSITY, peek(i + DENSITY));
    let first = max(-left, 0);
    let count = min(peek(i + WIDE) - left, w) - first;
    if (count <= 0) { return part; }
    for (let row in max(-top, 0)..<min(peek(i + TALL) - top, h)) { copyWords(rowOf(part, row) + first * 4, rowOf(i, top + row) + (left + first) * 4, count * 4); }
    return part;
}

// Donne cette couleur à `count` pixels qui se suivent.
private method fillPixels(at: int, count: int, c: int) {
    let two = c << 32 | c;
    let end = at + count * 4;
    var to = at;
    while (to + 8 <= end) { poke(to, two); to += 8; }
    if (to < end) { poke4(to, c); }
}

// La pose sur eux.
private method paintRow(at: int, count: int, c: int) {
    if (count <= 0 || c == 0) { return; }
    if (c >>> 24 == 255) { fillPixels(at, count, c); return; }
    let rest = 255 - (c >>> 24);
    let end = at + count * 4;
    var to = at;
    var before = -1;                        // les pixels voisins ont souvent la même couleur
    var after = 0;
    while (to < end) {
        let old = peek4(to);
        if (old != before) { before = old; after = c + shade(old, rest); }
        poke4(to, after);
        to += 4;
    }
}

private method drawClear(c: int, color: int) {
    imageTouch(c);
    fillPixels(peek(c + PIXELS), pixelCount(c), mixColor(color));
}

// --- Montrer une image ---

private method(int) meanOf(a: int, b: int, c: int, d: int) {
    let parts = (x: int) => x & 0x00FF00FF | (x & 0xFF00FF00) << 24;
    let v = parts(a) + parts(b) + parts(c) + parts(d) + 0x0002000200020002 >>> 2 & 0x00FF00FF00FF00FF;
    return v & 0xFFFFFFFF | v >>> 24;
}

// La même, deux fois plus petite : chaque pixel est la moyenne de quatre.
private method(int) imageHalf(i: int) {
    if (peek(i + HALF) != 0) { return peek(i + HALF); }
    let wide = peek(i + WIDE);
    let half = newSheet((wide + 1) / 2, (peek(i + TALL) + 1) / 2);
    for (let y in 0..<peek(half + TALL)) {
        let a = rowOf(i, 2 * y);
        let b = if (2 * y + 1 < peek(i + TALL)) a + wide * 4 else a;
        let to = rowOf(half, y);
        for (let x in 0..<peek(half + WIDE)) {
            let left = 8 * x;
            let right = if (2 * x + 1 < wide) left + 4 else left;
            poke4(to + x * 4, meanOf(peek4(a + left), peek4(a + right), peek4(b + left), peek4(b + right)));
        }
    }
    poke(i + HALF, half);
    return half;
}

// Entre a (f = 0) et b (f = 256).
private method(int) between(a: int, b: int, f: int) {
    let v = ((a & 0x00FF00FF | (a & 0xFF00FF00) << 24) * (256 - f) + (b & 0x00FF00FF | (b & 0xFF00FF00) << 24) * f) >>> 8 & 0x00FF00FF00FF00FF;
    return v & 0xFFFFFFFF | v >>> 24;
}

// La couleur en ce point, entre les quatre pixels les plus proches, ou celle du plus proche.
private method(int) colorNear(i: int, u: double, v: double, isSmooth: bool) {
    let wide = peek(i + WIDE);
    let tall = peek(i + TALL);
    if (!isSmooth) { return peek4(rowOf(i, max(min(int(v), tall - 1), 0)) + max(min(int(u), wide - 1), 0) * 4); }
    let left = min(max(u - 0.5, 0.0), double(wide - 1));
    let top = min(max(v - 0.5, 0.0), double(tall - 1));
    let x = int(left);
    let y = int(top);
    let fx = int((left - double(x)) * 256.0);
    let fy = int((top - double(y)) * 256.0);
    let p = rowOf(i, y) + x * 4;
    let next = if (x + 1 < wide) 4 else 0;
    let q = if (y + 1 < tall) p + wide * 4 else p;
    return between(between(peek4(p), peek4(p + next), fx), between(peek4(q), peek4(q + next), fx), fy);
}

// L'image, ou l'une de ses moitiés, qu'il vaut mieux lire pour la montrer à cette taille.
private method(int) nearSize(i: int, w: double, h: double, isSmooth: bool) {
    var from = i;
    while (isSmooth && double(peek(from + WIDE)) >= 2.0 * w && double(peek(from + TALL)) >= 2.0 * h && peek(from + WIDE) > 1 && peek(from + TALL) > 1) {
        from = imageHalf(from);
    }
    return from;
}

private method(int) imageSized(i: int, w: int, h: int, isSmooth: bool) {
    if (w == peek(i + WIDE) && h == peek(i + TALL)) { return i; }
    let known = peek(i + SIZED);
    if (known != 0 && peek(known + WIDE) == w && peek(known + TALL) == h && (peek(known + IS_ROUGH) == 0) == isSmooth) { return known; }
    let from = nearSize(i, double(w), double(h), isSmooth);
    let sized = newSheet(w, h);
    let sx = double(peek(from + WIDE)) / double(w);
    let sy = double(peek(from + TALL)) / double(h);
    for (let y in 0..<h) {
        let to = rowOf(sized, y);
        let v = (double(y) + 0.5) * sy;
        for (let x in 0..<w) { poke4(to + x * 4, colorNear(from, (double(x) + 0.5) * sx, v, isSmooth)); }
    }
    if (!isSmooth) { poke(sized + IS_ROUGH, 1); }
    imageFree(known);
    poke(i + SIZED, sized);
    return sized;
}

// Ce nombre peut-il servir dans un dessin ? Une division par zéro donne parfois autre chose.
private method(bool) isUsable(x: double) { return x - x == 0.0; }

private method drawImage(c: int, image: int, x: double, y: double, width: double, height: double, angle: double, isSmooth: bool) {
    let s = densityOf(c);
    let w = width * s;
    let h = height * s;
    if (!(w > 0.0 && h > 0.0) || !isUsable(x + y + w + h + angle)) { return; }
    let wide = double(peek(c + WIDE));
    let tall = double(peek(c + TALL));
    let a = (angle - double(int(angle / 360.0)) * 360.0) * PI / 180.0;
    let cosa = cos(a);
    let sina = sin(a);
    let mx = (x + width / 2.0) * s;
    let my = (y + height / 2.0) * s;
    let rx = abs(w / 2.0 * cosa) + abs(h / 2.0 * sina) + 1.0;
    let ry = abs(w / 2.0 * sina) + abs(h / 2.0 * cosa) + 1.0;
    if (mx - rx >= wide || mx + rx <= 0.0 || my - ry >= tall || my + ry <= 0.0) { return; }        // dehors
    let copy = if (image == c) imagePart(c, 0, 0, peek(c + SEEN_WIDE), peek(c + SEEN_TALL)) else 0;
    let i = if (copy != 0) copy else image;
    imageTouch(c);
    let isStraight = angle == 0.0 && max(abs(x * s), abs(y * s)) < 1e15 && max(w, h) < 1e9;
    let left = if (isStraight) round(x * s) else 0;
    let top = if (isStraight) round(y * s) else 0;
    let right = if (isStraight) round((x + width) * s) else 0;
    let bottom = if (isStraight) round((y + height) * s) else 0;
    if (right > left && bottom > top && double(right - left) * double(bottom - top) <= 4.0 * wide * tall + 65536.0) {     // droite : sur des pixels entiers
        let from = imageSized(i, right - left, bottom - top, isSmooth);
        let first = max(left, 0);
        for (let py in max(top, 0)..<min(bottom, peek(c + TALL))) {
            let a = rowOf(from, py - top) - left * 4;
            let b = rowOf(c, py);
            for (let px in first..<min(right, peek(c + WIDE))) {
                let color = peek4(a + px * 4);
                if (color != 0) { putPixel(b + px * 4, color); }
            }
        }
    } else {
        let from = nearSize(i, w, h, isSmooth);
        let su = double(peek(from + WIDE)) / w;
        let sv = double(peek(from + TALL)) / h;
        for (let py in int(max(my - ry, 0.0))..<ceil(min(my + ry, tall))) {
            for (let px in int(max(mx - rx, 0.0))..<ceil(min(mx + rx, wide))) {
                let dx = double(px) + 0.5 - mx;
                let dy = double(py) + 0.5 - my;
                let u = dx * cosa + dy * sina + w / 2.0;
                let v = dy * cosa - dx * sina + h / 2.0;
                let eu = min(u, w - u);     // la distance au bord : il est adouci sur un pixel
                let ev = min(v, h - v);
                if (eu <= -0.5 || ev <= -0.5) { continue; }
                var color = colorNear(from, u * su, v * sv, isSmooth);
                if (eu < 0.498 || ev < 0.498) { color = shade(color, int(min(eu + 0.5, 1.0) * min(ev + 0.5, 1.0) * 255.0 + 0.5)); }
                putPixel(rowOf(c, py) + px * 4, color);
            }
        }
    }
    imageFree(copy);
}

// Une autre taille pour un dessin, qui garde ce qu'il montre : la fenêtre a changé.
private method resizeImage(c: int, w: int, h: int) {
    if (w == peek(c + WIDE) && h == peek(c + TALL)) { return; }
    let sized = imageSized(c, w, h, true);
    let old = peek(c + PIXELS);
    poke(c + PIXELS, peek(sized + PIXELS));
    poke(sized + PIXELS, old);
    poke(sized + WIDE, peek(c + WIDE));
    poke(sized + TALL, peek(c + TALL));
    poke(c + WIDE, w);
    poke(c + TALL, h);
    poke(c + DENSITY, bitsOf(double(w) / double(peek(c + SEEN_WIDE))));
    imageTouch(c);
}
