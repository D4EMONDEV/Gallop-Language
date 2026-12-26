// --- Polices : les fichiers .ttf, lus ici même ----------------------------------------------------------------

private let FONT_DATA = 0;                  // le fichier entier, et sa taille
private let FONT_BYTES = 8;
private let FONT_PATH = 16;                 // un texte
private let CHARS = 24;                     // où commencent ses différentes parties
private let OUTLINES = 32;
private let PLACES = 40;
private let ADVANCES = 48;
private let HAS_LONG = 56;                  // PLACES et CHARS ont deux formes
private let HAS_ALL = 64;
private let GLYPHS = 72;                    // combien de signes, et combien ont leur propre largeur
private let WIDTHS = 80;
private let EM = 88;                        // les mesures du dessin de ses signes : des doubles
private let ASCENT = 96;
private let DESCENT = 104;
private let GAP = 112;
private let FONT_SIZE = 120;

private let MOST_FONTS = 32;
private let USUAL = 256;                    // dans Drawing.fonts, après les polices lues
private let FONTS_SIZE = 320;

// Le contour déjà rempli d'un signe, pour ne pas le refaire à chaque fois.
private let GLYPH_KEY = 0;                  // de quoi il s'agit ; 0 : place libre
private let GLYPH_WIDE = 8;
private let GLYPH_TALL = 16;
private let GLYPH_LEFT = 24;
private let GLYPH_TOP = 32;
private let MASK = 40;
private let GLYPH_SIZE = 48;
private let GLYPH_PLACES = 4096;

private method dropFonts() {
    for (let i in 0..<Drawing.fontCount) { dropFont(peek(Drawing.fonts + i * 8)); }
    give(Drawing.fonts, FONTS_SIZE);
    if (Drawing.glyphs == 0) { return; }
    dropMasks();
    give(Drawing.glyphs, GLYPH_PLACES * GLYPH_SIZE);
}
private method dropFont(f: int) {
    if (peek(f + FONT_BYTES) > 0) { give(peek(f), peek(f + FONT_BYTES)); }
    release(peek(f + FONT_PATH));
    give(f, FONT_SIZE);
}
private method dropMasks() {
    for (let i in 0..<GLYPH_PLACES) {
        let g = Drawing.glyphs + i * GLYPH_SIZE;
        if (peek(g + MASK) != 0) { give(peek(g + MASK), peek(g + GLYPH_WIDE) * peek(g + GLYPH_TALL)); }
    }
}

// Ce que contient ce fichier : son adresse et sa taille, rangées à `to`. Renvoie 0, ou une erreur.
private method(int) loadFile(path: int, to: int) {
    let file = system(2, pathOf(path), 0x80000, 0);
    if (file < 0) { return file; }
    let isKnown = system(5, file, room() + STATE, 0) == 0;
    let size = if (isKnown) peek(room() + STATE + 48) else 0;
    var error = if (!isKnown || peek4(room() + STATE + 24) & KIND_MASK != 0x8000) (if (isKnown && isFolderState(peek4(room() + STATE + 24))) -21 else -22)
        else if (size > 1 << 30) -27 else 0;
    if (error == 0 && size > 0) {
        let at = take(size);
        var done = 0;
        while (done < size) {
            let count = system(0, file, at + done, size - done);
            if (count == -4) { continue; }
            if (count <= 0) { break; }
            done += count;
        }
        fillBytes(at + done, 0, size - done);       // il a raccourci entre-temps
        poke(to, at);
    }
    poke(to + 8, if (error == 0) size else 0);
    system(3, file, 0, 0);
    return error;
}

// Une police peut être abîmée : lire en dehors donne 0.
private method(int) font1(f: int, at: int) { return if (at >= 0 && at < peek(f + FONT_BYTES)) peek1(peek(f) + at) else 0; }
private method(int) font2(f: int, at: int) {
    if (at < 0 || at + 2 > peek(f + FONT_BYTES)) { return 0; }
    let p = peek(f) + at;
    return peek1(p) << 8 | peek1(p + 1);
}
private method(int) signed2(f: int, at: int) { return font2(f, at) << 48 >> 48; }
private method(int) font4(f: int, at: int) { return font2(f, at) << 16 | font2(f, at + 2); }

// Le numéro du signe qui dessine ce caractère ; 0 s'il n'y en a pas.
private method(int) glyphOf(f: int, c: int) {
    let t = peek(f + CHARS);
    var found = 0;
    var low = 0;
    if (peek(f + HAS_ALL) != 0) {
        var high = font4(f, t + 12);
        while (low < high) {
            let middle = (low + high) / 2;
            let group = t + 16 + middle * 12;
            if (c > font4(f, group + 4)) { low = middle + 1; continue; }
            if (c >= font4(f, group)) { found = font4(f, group + 8) + c - font4(f, group); break; }
            high = middle;
        }
    } else if (c < 0xFFFF) {
        let count = font2(f, t + 6) / 2;
        var high = count;
        while (low < high) {                // le premier groupe qui finit à c ou après
            let middle = (low + high) / 2;
            if (font2(f, t + 14 + middle * 2) < c) { low = middle + 1; } else { high = middle; }
        }
        let start = t + 16 + (count + low) * 2;
        let range = start + count * 4;
        if (low < count && c >= font2(f, start)) {
            let shift = font2(f, range);
            found = if (shift == 0) c else font2(f, range + shift + (c - font2(f, start)) * 2);
            if (found != 0) { found = found + font2(f, start + count * 2) & 0xFFFF; }
        }
    }
    return if (found < peek(f + GLYPHS)) found else 0;
}

private method(double) advanceOf(f: int, glyph: int) { return double(font2(f, peek(f + ADVANCES) + min(glyph, peek(f + WIDTHS) - 1) * 4)); }

// Où va un point du dessin : x' = a x + c y + x, y' = b x + d y + y.
private struct Move {
    a: double; b: double; c: double; d: double; x: double; y: double;

    method(double) goX(px: double, py: double) { return a * px + c * py + x; }
    method(double) goY(px: double, py: double) { return b * px + d * py + y; }
}

// Une courbe, du dernier point à celui-ci, tirée par un autre.
private method curveTo(qx: double, qy: double, px: double, py: double) {
    let x = Drawing.lastX;
    let y = Drawing.lastY;
    let bx = x - 2.0 * qx + px;
    let by = y - 2.0 * qy + py;
    let count = ceil(min(sqrt(sqrt(bx * bx + by * by) * 2.5), 40.0));
    for (let i in 1..<count) {
        let t = double(i) / double(count);
        let u = 1.0 - t;
        lineTo(u * u * x + 2.0 * u * t * qx + t * t * px, u * u * y + 2.0 * u * t * qy + t * t * py);
    }
    lineTo(px, py);
}

// Ajoute à la forme le contour de ce signe. Un signe comme « é » se compose de deux autres.
private method addOutline(f: int, glyph: int, m: Move, depth: int) {
    let places = peek(f + PLACES);
    let isLong = peek(f + HAS_LONG) != 0;
    let from = if (isLong) font4(f, places + glyph * 4) else 2 * font2(f, places + glyph * 2);
    let to = if (isLong) font4(f, places + glyph * 4 + 4) else 2 * font2(f, places + glyph * 2 + 2);
    if (to <= from || depth > 5) { return; }
    let start = peek(f + OUTLINES) + from;
    let count = signed2(f, start);
    if (count < 0) { addParts(f, start + 10, m, depth); } else if (count > 0) { addContours(f, start + 10, count, m); }
}

private method addParts(f: int, start: int, m: Move, depth: int) {
    var at = start;
    for (let part in 0..<64) {
        let flags = font2(f, at);
        let other = font2(f, at + 2);
        let isWord = flags & 1 != 0;
        var dx = 0.0;
        var dy = 0.0;
        if (flags & 2 != 0) {
            dx = double(if (isWord) signed2(f, at + 4) else font1(f, at + 4) << 56 >> 56);
            dy = double(if (isWord) signed2(f, at + 6) else font1(f, at + 5) << 56 >> 56);
        }
        at += if (isWord) 8 else 6;
        let next = () => {
            at += 2;
            return double(signed2(f, at - 2)) / 16384.0;
        };
        var a = 1.0; var b = 0.0; var c = 0.0; var d = 1.0;
        if (flags & 8 != 0) { a = next(); d = a; }
        else if (flags & 0x40 != 0) { a = next(); d = next(); }
        else if (flags & 0x80 != 0) { a = next(); b = next(); c = next(); d = next(); }
        let inner = Move {
            a: m.a * a + m.c * b, b: m.b * a + m.d * b, c: m.a * c + m.c * d, d: m.b * c + m.d * d, x: m.goX(dx, dy), y: m.goY(dx, dy)
        };
        if (other < peek(f + GLYPHS)) { addOutline(f, other, inner, depth + 1); }
        if (flags & 0x20 == 0) { return; }
    }
}

private method addContours(f: int, ends: int, contours: int, m: Move) {
    let count = font2(f, ends + (contours - 1) * 2) + 1;
    var at = ends + contours * 2;
    at += 2 + font2(f, at);                 // les instructions pour les écrans à gros pixels
    if (at + count / 256 > peek(f + FONT_BYTES)) { return; }
    let points = take(count * 24);          // pour chacun : x, y, et ce que l'on en sait
    var i = 0;
    while (i < count) {
        let flags = font1(f, at);
        at++;
        var times = 1;
        if (flags & 8 != 0) { times += font1(f, at); at++; }
        while (times > 0 && i < count) {
            poke(points + i * 24 + 16, flags);
            i++;
            times--;
        }
    }
    for (let axis in 0..1) {
        var value = 0;
        for (let i in 0..<count) {
            let flags = peek(points + i * 24 + 16) >> axis;
            if (flags & 2 != 0) { value += if (flags & 16 != 0) font1(f, at) else -font1(f, at); at++; }
            else if (flags & 16 == 0) { value += signed2(f, at); at += 2; }
            poke(points + i * 24 + axis * 8, bitsOf(double(value)));
        }
    }
    var first = 0;
    for (let k in 0..<contours) {
        let end = font2(f, ends + k * 2);
        if (end >= count) { break; }
        if (end > first) { addContour(points + first * 24, end - first + 1, m); }
        first = end + 1;
    }
    give(points, count * 24);
}

// Un point « hors courbe » tire la ligne vers lui. Entre deux points de cette sorte, la courbe passe au milieu.
private method addContour(points: int, count: int, m: Move) {
    let isOn = (i: int) => peek(points + i % count * 24 + 16) & 1 != 0;
    let xOf = (i: int) => realOf(peek(points + i % count * 24));
    let yOf = (i: int) => realOf(peek(points + i % count * 24 + 8));
    let on = if (isOn(0)) 0 else if (isOn(count - 1)) count - 1 else -1;
    let sx = if (on >= 0) xOf(on) else (xOf(0) + xOf(count - 1)) / 2.0;
    let sy = if (on >= 0) yOf(on) else (yOf(0) + yOf(count - 1)) / 2.0;
    let left = if (on >= 0) count - 1 else count;
    Drawing.hasLast = false;
    lineTo(m.goX(sx, sy), m.goY(sx, sy));
    var i = 0;
    while (i < left) {
        let k = on + 1 + i;
        let x = xOf(k);
        let y = yOf(k);
        i++;
        if (isOn(k)) { lineTo(m.goX(x, y), m.goY(x, y)); continue; }
        var nx = sx;
        var ny = sy;
        if (i < left) {
            nx = xOf(k + 1);
            ny = yOf(k + 1);
            if (isOn(k + 1)) { i++; } else { nx = (x + nx) / 2.0; ny = (y + ny) / 2.0; }
        }
        curveTo(m.goX(x, y), m.goY(x, y), m.goX(nx, ny), m.goY(nx, ny));
    }
    lineTo(m.goX(sx, sy), m.goY(sx, sy));
}

// Lit une police. Renvoie 0 si elle ne convient pas.
private method(int) readFont(path: string) {
    if (Drawing.fonts == 0) {
        Drawing.fonts = newBlock(FONTS_SIZE);
        Engine.lastly = codeOf("cleanDrawing");
    }
    for (let i in 0..<Drawing.fontCount) {
        let f = peek(Drawing.fonts + i * 8);
        if (sameText(peek(f + FONT_PATH), addressOf(path))) { return f; }
    }
    if (Drawing.fontCount == MOST_FONTS) { return drawFail("trop de polices différentes : ${MOST_FONTS} au plus"); }
    let f = newBlock(FONT_SIZE);
    let error = loadFile(addressOf(path), f);
    if (error != 0) {
        give(f, FONT_SIZE);
        return drawFail("impossible de lire la police « ${path} » : ${whyUnread(error)}");
    }
    poke(f + FONT_PATH, textOf(addressOf(path) + 40, peek(addressOf(path) + 16)));
    let start = if (font4(f, 0) == 0x74746366) font4(f, 12) else 0;     // « ttcf » : plusieurs polices dans un fichier
    var head = 0; var lines = 0; var counts = 0; var chars = 0;
    for (let i in 0..<font2(f, start + 4)) {
        let t = start + 12 + i * 16;
        let at = font4(f, t + 8);
        match (font4(f, t)) {
            0x68656164 => head = at;
            0x68686561 => lines = at;
            0x6D617870 => counts = at;
            0x636D6170 => chars = at;
            0x676C7966 => poke(f + OUTLINES, at);
            0x6C6F6361 => poke(f + PLACES, at);
            0x686D7478 => poke(f + ADVANCES, at);
            else => {}
        }
    }
    for (let i in 0..<(if (chars == 0) 0 else font2(f, chars + 2))) {
        let t = chars + font4(f, chars + 8 + i * 8);
        let platform = font2(f, chars + 4 + i * 8);
        let form = font2(f, t);
        if (platform != 0 && platform != 3 || form != 12 && form != 4) { continue; }
        poke(f + CHARS, t);
        if (form == 12) { poke(f + HAS_ALL, 1); break; }
    }
    poke(f + EM, bitsOf(double(font2(f, head + 18))));
    poke(f + HAS_LONG, font2(f, head + 50));
    poke(f + ASCENT, bitsOf(double(signed2(f, lines + 4))));
    poke(f + DESCENT, bitsOf(double(-signed2(f, lines + 6))));
    poke(f + GAP, bitsOf(double(signed2(f, lines + 8))));
    poke(f + WIDTHS, font2(f, lines + 34));
    poke(f + GLYPHS, font2(f, counts + 4));
    let isWhole = head != 0 && lines != 0 && counts != 0 && font2(f, head + 18) >= 16
        && [CHARS, OUTLINES, PLACES, ADVANCES, WIDTHS, GLYPHS].all(part => peek(f + part) != 0);
    if (!isWhole) {
        dropFont(f);
        return drawFail("« ${path} » n'est pas une police .ttf");
    }
    poke(Drawing.fonts + Drawing.fontCount * 8, f);
    Drawing.fontCount++;
    return f;
}

private method(string) whyUnread(error: int) {
    return match (error) {
        -2 => "ce fichier n'existe pas";
        -13 => "accès refusé";
        -21 => "c'est un dossier";
        -23, -24 => "trop de fichiers ouverts";
        -27 => "ce fichier est trop gros";
        else => "ce n'est pas un fichier";
    };
}

// Cherche dans ce dossier une police de ce nom, ou à défaut n'importe laquelle.
private method(string?) searchFont(folder: string, name: string?, depth: int) {
    if (depth > 5) { return null; }
    for (let one in listFolder(folder) ?? []) {
        let path = "${folder}/${one}";
        if (one.startsWith(".")) { continue; }
        if (if (name == null) one.endsWith(".ttf") else one == name) { if (fileExists(path)) { return path; } }
        if (!one.contains(".") && folderExists(path)) {
            let found = searchFont(path, name, depth + 1);
            if (found != null) { return found; }
        }
    }
    return null;
}

private let USUAL_FONTS = ["DejaVuSans.ttf", "NotoSans-Regular.ttf", "LiberationSans-Regular.ttf", "Arial.ttf", "NotoSansSymbols2-Regular.ttf",
    "NotoSansSymbols-Regular.ttf"];

// La police habituelle, puis celles qui la complètent ; 0 après la dernière.
private method(int) usualFont(rank: int) {
    while (rank >= Drawing.usualCount && Drawing.tried <= USUAL_FONTS.length) {
        let name = if (Drawing.tried < USUAL_FONTS.length) USUAL_FONTS[Drawing.tried] else null;
        Drawing.tried++;
        if (name == null && Drawing.usualCount > 0) { break; }      // n'importe laquelle, si aucune de celles-là n'est installée
        for (let folder in ["/usr/share/fonts", "/usr/local/share/fonts", (getEnv("HOME") ?? "") + "/.local/share/fonts"]) {
            let path = searchFont(folder, name, 0);
            if (path == null) { continue; }
            let f = readFont(path);
            if (f != 0) {
                poke(Drawing.fonts + USUAL + Drawing.usualCount * 8, f);
                Drawing.usualCount++;
            }
            break;
        }
    }
    return if (rank < Drawing.usualCount) peek(Drawing.fonts + USUAL + rank * 8) else 0;
}

// Le contour rempli de ce signe, en 255es d'opacité. `size` : en 64es de pixel ; `shift` : en quarts de pixel.
private method(int) filledGlyph(f: int, glyph: int, size: int, shift: int) {
    if (Drawing.glyphCount * 4 > GLYPH_PLACES * 3) {
        dropMasks();
        fillBytes(Drawing.glyphs, 0, GLYPH_PLACES * GLYPH_SIZE);
        Drawing.glyphCount = 0;
    }
    if (Drawing.glyphs == 0) { Drawing.glyphs = newBlock(GLYPH_PLACES * GLYPH_SIZE); }
    var rank = 0;
    while (peek(Drawing.fonts + rank * 8) != f) { rank++; }
    let key = 1 << 62 | rank << 48 | shift << 40 | size << 16 | glyph;
    var place = key * 0x9E3779B97F4A7C1 >>> 40 & GLYPH_PLACES - 1;
    while (peek(Drawing.glyphs + place * GLYPH_SIZE) != 0) {
        let g = Drawing.glyphs + place * GLYPH_SIZE;
        if (peek(g) == key) { return g; }
        place = place + 1 & GLYPH_PLACES - 1;
    }
    let g = Drawing.glyphs + place * GLYPH_SIZE;
    poke(g, key);
    Drawing.glyphCount++;
    let s = double(size) / 64.0 / realOf(peek(f + EM));
    Drawing.edgeCount = 0;
    addOutline(f, glyph, Move { a: s, b: 0.0, c: 0.0, d: -s, x: double(shift) / 4.0, y: 0.0 }, 0);
    var x0 = 1e300; var y0 = 1e300; var x1 = -1e300; var y1 = -1e300;
    for (let i in 0..<Drawing.edgeCount) {
        let e = Drawing.edges + i * EDGE_SIZE;
        x0 = min(x0, realOf(peek(e))); x1 = max(x1, realOf(peek(e)));
        y0 = min(y0, realOf(peek(e + 8))); y1 = max(y1, realOf(peek(e + 8)));
    }
    if (Drawing.edgeCount == 0 || x1 - x0 > 4096.0 || y1 - y0 > 4096.0) { Drawing.edgeCount = 0; return g; }
    let left = floor(x0);
    let top = floor(y0);
    let wide = ceil(x1) - left;
    let tall = ceil(y1) - top;
    if (wide < 1 || tall < 1) { Drawing.edgeCount = 0; return g; }
    poke(g + GLYPH_LEFT, left);
    poke(g + GLYPH_TOP, top);
    poke(g + GLYPH_WIDE, wide);
    poke(g + GLYPH_TALL, tall);
    poke(g + MASK, newBlock(wide * tall));
    for (let i in 0..<Drawing.edgeCount * 4) {
        let at = Drawing.edges + i * 8;
        poke(at, bitsOf(realOf(peek(at)) - double(if (i % 2 == 0) left else top)));
    }
    fillShape(0, 0, peek(g + MASK), wide, tall);
    return g;
}

private method(int) fontNamed(path: int) { return if (path == 0) usualFont(0) else readFont(sharedText(path)); }

// Écrit un texte dont le coin en haut à gauche est en (x, y), et donne sa largeur ; -1 s'il n'y a pas de police. Sans image, mesure seulement.
private method(double) drawText(c: int, x: double, y: double, text: int, size: double, font: int, scale: double, color: int) {
    let f = fontNamed(font);
    if (f == 0) {
        if (font == 0) { drawFail("aucune police trouvée pour écrire du texte (sudo apt install fonts-dejavu-core)"); }
        return -1.0;
    }
    if (!(size * scale >= 0.5) || !isUsable(x * scale + y * scale + size * scale)) { return 0.0; }
    let px = min(size * scale, 2000.0);
    let s = px / realOf(peek(f + EM));
    let step = roundFar((realOf(peek(f + ASCENT)) + realOf(peek(f + DESCENT)) + realOf(peek(f + GAP))) * s);
    var line = roundFar(y * scale + realOf(peek(f + ASCENT)) * s);
    var pen = 0.0;
    var widest = 0.0;
    let v = mixColor(color);
    let wide = if (c == 0) 0 else peek(c + WIDE);
    let tall = if (c == 0) 0 else peek(c + TALL);
    if (c != 0) { imageTouch(c); }
    var at = text + 40;
    let end = at + peek(text + 16);
    while (at < end) {
        let code = readChar(at);
        at += charSize(peek1(at));
        if (code == 10) {
            widest = max(widest, pen);
            pen = 0.0;
            line += step;
            continue;
        }
        if (code < 32 && code != 9) { continue; }
        var own = f;
        var glyph = glyphOf(f, if (code == 9 || code == 0xA0 || code == 0x202F) 32 else code);
        var rank = 0;
        while (glyph == 0) {                // une autre police le connaît peut-être
            let other = usualFont(rank);
            if (other == 0) { break; }
            glyph = glyphOf(other, code);
            if (glyph != 0) { own = other; }
            rank++;
        }
        let left = x * scale + pen;
        pen += advanceOf(own, glyph) * px / realOf(peek(own + EM)) * (if (code == 9) 4.0 else 1.0);
        if (c == 0 || left <= -px * 4.0 || left >= double(wide) + px || line <= -px * 4.0 || line >= double(tall) + px * 4.0) { continue; }
        let column = floor(left);
        let g = filledGlyph(own, glyph, round(px * 64.0), int((left - double(column)) * 4.0));
        paintMask(c, v, column + peek(g + GLYPH_LEFT), int(line) + peek(g + GLYPH_TOP), peek(g + MASK), peek(g + GLYPH_WIDE), peek(g + GLYPH_TALL));
    }
    return max(widest, pen) / scale;
}

// Le même nombre sans virgule, qu'un entier ne pourrait pas toujours contenir.
private method(double) roundFar(x: double) { return if (abs(x) < 1e15) double(round(x)) else x; }

// Pose cette couleur selon l'opacité que donne `mask` à chaque pixel.
private method paintMask(c: int, color: int, left: int, top: int, mask: int, wide: int, tall: int) {
    let last = min(wide, peek(c + WIDE) - left);
    for (let y in max(-top, 0)..<min(tall, peek(c + TALL) - top)) {
        let row = rowOf(c, top + y) + left * 4;
        let from = mask + y * wide;
        for (let x in max(-left, 0)..<last) {
            let a = peek1(from + x);
            if (a > 0) { putPixel(row + x * 4, if (a == 255) color else shade(color, a)); }
        }
    }
}

private method(double) textWidth(text: int, size: double, font: int) { return drawText(0, 0.0, 0.0, text, size, font, 1.0, 0); }
private method(bool) canvasText(c: int, x: double, y: double, text: int, size: double, font: int, color: int) {
    return drawText(c, x, y, text, size, font, densityOf(c), color) >= 0.0;
}

// La hauteur d'une ligne de cette taille.
private method(double) textHeight(size: double, font: int) {
    let f = fontNamed(font);
    return if (f == 0) size * 1.2 else (realOf(peek(f + ASCENT)) + realOf(peek(f + DESCENT)) + realOf(peek(f + GAP))) * size / realOf(peek(f + EM));
}
