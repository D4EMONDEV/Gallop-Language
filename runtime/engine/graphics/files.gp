// --- Fichiers d'images ----------------------------------------------------------------------------------------
// libpng pour .png, gdk-pixbuf pour les autres : des bibliothèques déjà installées, qui ne se chargent que si elles servent.

// Charge une bibliothèque, et range dans un tableau l'adresse de ses fonctions, puis la sienne. Renvoie 0 et note pourquoi si elle ne convient pas.
private method(int) openFunctions(files: string[], names: string[], missing: string, title: string) {
    needLibc();
    var library = 0;
    for (let file in files) { if (library == 0) { library = callLibc(C_DLOPEN, addressOf(file) + 40, 2, 0, 0); } }
    if (library == 0) { return drawFail(missing); }
    let table = take(names.length * 8);
    for (let i, name in names) {
        let code = callLibc(C_DLSYM, library, addressOf(name) + 40, 0, 0);
        if (code == 0) {
            give(table, names.length * 8);
            return drawFail(if (title == "") "cette version de gdk-pixbuf ne convient pas" else "cette version de ${title} ne convient pas : ${name} y manque");
        }
        poke(table + i * 8, code);
    }
    return table;
}

// Le début d'un texte du C, qui peut contenir n'importe quoi.
private method(string) startOfText(at: int, most: int) {
    var count = 0;
    while (count < most && peek1(at + count) != 0) { count++; }
    return textAt(textFromBytes(at, count));
}

// png_image, dans png.h.
private let PNG_VERSION = 8;
private let PNG_WIDTH = 12;
private let PNG_HEIGHT = 16;
private let PNG_FORMAT = 20;
private let PNG_MESSAGE = 36;
private let PNG_SIZE = 104;

private let PNG_START = 0;                  // la place des fonctions
private let PNG_READ = 8;
private let PNG_WRITE = 16;
private let PNG_FREE = 24;

private method(int) loadPng() {
    lock(SECRETS);
    if (Shared.png == 0) {
        Shared.png = openFunctions(["libpng16.so.16", "libpng16.so"], ["png_image_begin_read_from_file", "png_image_finish_read", "png_image_write_to_file",
            "png_image_free"], "les images .png demandent libpng, qui n'est pas installée (sudo apt install libpng16-16)", "libpng");
    }
    unlock(SECRETS);
    return Shared.png;
}

private method(int) newPng() {
    let png = newBlock(PNG_SIZE);
    poke4(png + PNG_VERSION, 1);
    return png;
}

private method(int) failPng(png: int, verb: string, path: int) {
    drawFail("impossible ${verb} l'image « ${sharedText(path)} » : ${startOfText(png + PNG_MESSAGE, 64)}");
    give(png, PNG_SIZE);
    return 0;
}

private method(int) readPng(path: int) {
    let table = loadPng();
    if (table == 0) { return 0; }
    let png = newPng();
    if (callC(peek(table + PNG_START), png, path + 40, 0, 0) << 32 == 0) { return failPng(png, "de lire", path); }
    let i = imageNew(peek4(png + PNG_WIDTH), peek4(png + PNG_HEIGHT));
    if (i == 0) {
        callC(peek(table + PNG_FREE), png, 0, 0, 0);
        give(png, PNG_SIZE);
        return 0;
    }
    poke4(png + PNG_FORMAT, 0x13);          // bleu, vert, rouge, opacité
    if (callFar(peek(table + PNG_READ), png, 0, peek(i + PIXELS), 0, 0, 0, 0) << 32 == 0) {
        imageFree(i);
        return failPng(png, "de lire", path);
    }
    give(png, PNG_SIZE);
    let at = peek(i + PIXELS);
    for (let p in 0..<pixelCount(i)) {
        let c = peek4(at + p * 4);
        if (c >>> 24 != 255) { poke4(at + p * 4, shade(c | 0xFF000000, c >>> 24)); }
    }
    return i;
}

private method(bool) imageSave(i: int, path: int) {
    let table = loadPng();
    if (table == 0) { return false; }
    let count = pixelCount(i);
    let from = peek(i + PIXELS);
    let plain = take(max(count * 4, 8));
    var isFull = true;
    for (let p in 0..<count) {
        let c = peek4(from + p * 4);
        if (c >>> 24 < 255) { isFull = false; }
        poke4(plain + p * 4, plainColor(c));
    }
    if (isFull) {                           // sans opacité, le fichier est plus petit
        var to = plain;
        for (let p in 0..<count) {
            let c = peek4(plain + p * 4);
            poke1(to, c >>> 16);
            poke1(to + 1, c >>> 8);
            poke1(to + 2, c);
            to += 3;
        }
    }
    let png = newPng();
    poke4(png + PNG_WIDTH, peek(i + WIDE));
    poke4(png + PNG_HEIGHT, peek(i + TALL));
    poke4(png + PNG_FORMAT, if (isFull) 0x02 else 0x13);
    let isWritten = callFar(peek(table + PNG_WRITE), png, path + 40, 0, plain, 0, 0, 0) << 32 != 0;
    give(plain, max(count * 4, 8));
    if (isWritten) { give(png, PNG_SIZE); } else { failPng(png, "d'écrire", path); }
    return isWritten;
}

private let PHOTO_FUNCTIONS = ["gdk_pixbuf_new_from_file", "gdk_pixbuf_new_from_file_at_size", "gdk_pixbuf_get_file_info",
    "gdk_pixbuf_apply_embedded_orientation", "g_object_unref", "g_error_free", "gdk_pixbuf_get_width", "gdk_pixbuf_get_height", "gdk_pixbuf_get_rowstride",
    "gdk_pixbuf_get_n_channels", "gdk_pixbuf_read_pixels"];
private let PHOTO_READ = 0;                 // leur place dans cette liste
private let PHOTO_READ_SMALL = 1;
private let PHOTO_MEASURE = 2;
private let PHOTO_TURN = 3;                 // une photo prise debout
private let PHOTO_FREE = 4;
private let PHOTO_FREE_ERROR = 5;
private let PHOTO_WIDTH = 6;
private let PHOTO_HEIGHT = 7;
private let PHOTO_ROW = 8;
private let PHOTO_PARTS = 9;
private let PHOTO_DATA = 10;

// `side` : le côté de l'image, au plus ; 0 pour la lire à sa taille.
private method(int) readPhoto(path: int, side: int) {
    lock(SECRETS);
    if (Shared.photos == 0) {
        Shared.photos = openFunctions(["libgdk_pixbuf-2.0.so.0"], PHOTO_FUNCTIONS.copy(),
            "« ${sharedText(path)} » : seules les images .png se lisent sans gdk-pixbuf (sudo apt install libgdk-pixbuf-2.0-0)", "");
    }
    unlock(SECRETS);
    let table = Shared.photos;
    if (table == 0) { return 0; }
    let ask = (which: int, a: int, b: int, c: int, d: int) => callC(peek(table + which * 8), a, b, c, d);
    let small = (which: int, photo: int) => ask(which, photo, 0, 0, 0) << 32 >> 32;
    let at = room() + SCRATCH;
    poke(at, 0);
    var isLarge = false;
    if (side > 0 && ask(PHOTO_MEASURE, path + 40, at + 8, at + 16, 0) != 0) { isLarge = peek4(at + 8) > side || peek4(at + 16) > side; }
    let raw = if (isLarge) ask(PHOTO_READ_SMALL, path + 40, side, side, at) else ask(PHOTO_READ, path + 40, at, 0, 0);
    if (raw == 0) {
        let error = peek(at);
        drawFail("impossible de lire l'image « ${sharedText(path)} » : ${if (error == 0) "raison inconnue" else startOfText(peek(error + 8), 150)}");
        if (error != 0) { ask(PHOTO_FREE_ERROR, error, 0, 0, 0); }
        return 0;
    }
    let photo = ask(PHOTO_TURN, raw, 0, 0, 0);
    ask(PHOTO_FREE, raw, 0, 0, 0);
    if (photo == 0) { return drawFail(TOO_BIG); }
    let i = imageNew(small(PHOTO_WIDTH, photo), small(PHOTO_HEIGHT, photo));
    if (i != 0) {
        let parts = small(PHOTO_PARTS, photo);
        let row = small(PHOTO_ROW, photo);
        let data = ask(PHOTO_DATA, photo, 0, 0, 0);
        for (let y in 0..<peek(i + TALL)) {
            var from = data + y * row;
            let to = rowOf(i, y);
            for (let x in 0..<peek(i + WIDE)) {
                let c = 0xFF000000 | peek1(from) << 16 | peek1(from + 1) << 8 | peek1(from + 2);
                poke4(to + x * 4, if (parts > 3) shade(c, peek1(from + 3)) else c);
                from += parts;
            }
        }
    }
    ask(PHOTO_FREE, photo, 0, 0, 0);
    return i;
}

private method(int) openImage(path: int, side: int) {
    let file = system(2, path + 40, 0x80000, 0);
    if (file < 0) { return drawFail("impossible de lire l'image « ${sharedText(path)} » : ${whyUnread(file)}"); }
    poke(room() + SCRATCH, 0);
    system(0, file, room() + SCRATCH, 8);
    system(3, file, 0, 0);
    return if (peek(room() + SCRATCH) == 0x0A1A0A0D474E5089) readPng(path) else readPhoto(path, side);
}

private method(int) imageRead(path: int) { return openImage(path, 0); }

// L'image de ce fichier, réduite si elle ne tient pas dans cette place.
private method(int) imageReadWithin(path: int, width: int, height: int) {
    if (width < 1 || height < 1) { return drawFail("taille impossible : ${width} x ${height} ; chaque côté va de 1 à ${LARGEST}"); }
    let i = openImage(path, min(max(width, height), LARGEST));      // une photo prise debout ne se tourne qu'ensuite
    if (i == 0 || peek(i + WIDE) <= width && peek(i + TALL) <= height) { return i; }
    let wide = double(peek(i + WIDE));
    let tall = double(peek(i + TALL));
    let ratio = min(double(width) / wide, double(height) / tall);
    let sized = imageSized(i, max(round(wide * ratio), 1), max(round(tall * ratio), 1), true);
    if (sized == i) { return i; }
    poke(i + SIZED, 0);                     // elle ne lui appartient plus
    imageFree(i);
    return sized;
}
