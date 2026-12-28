// --- Fichiers d'images, sous Windows --------------------------------------------------------------------------
// GDI+, qui fait partie de Windows, lit les .png, .jpg, .gif, .bmp et .tif.

private let FULL_COLORS = 0x26200A;         // opacité, rouge, vert et bleu, sur 4 octets : la couleur telle quelle
private let PLAIN_COLORS = 0x21808;         // sans opacité, sur 3 octets

private method startPictures() {
    lock(SECRETS);
    if (Shared.photos == 0) {
        let about = newBlock(32);           // 24 octets de réglages, puis un nombre que Windows y écrit avant d'avoir fini de les lire
        poke4(about, 1);
        askShort("gdiplus.GdiplusStartup", [about + 24, about, 0]);
        give(about, 32);
        Shared.photos = 1;
    }
    unlock(SECRETS);
}

// `side` ne sert qu'à Linux, où une grande photo peut se lire déjà réduite.
private method(int) readPicture(path: int, side: int, isPng: bool) {
    startPictures();
    let at = room() + SCRATCH;
    poke(at, 0);
    let name = widePath(pathOf(path));
    let error = askShort("gdiplus.GdipCreateBitmapFromFile", [name, at]);
    dropWide(name);
    let picture = peek(at);
    if (error != 0 || picture == 0) { return drawFail("impossible de lire l'image « ${sharedText(path)} » : Windows ne connaît pas ce format, ou elle est abîmée"); }
    if (!isPng) { turnPhoto(path, picture); }
    poke(at, 0);
    askShort("gdiplus.GdipGetImageWidth", [picture, at]);
    askShort("gdiplus.GdipGetImageHeight", [picture, at + 4]);
    var i = imageNew(peek4(at), peek4(at + 4));
    if (i != 0) {
        let about = newBlock(48);           // ce que l'on veut lire, puis où Windows l'a mis
        poke4(about + 8, peek(i + WIDE));
        poke4(about + 12, peek(i + TALL));
        if (askShort("gdiplus.GdipBitmapLockBits", [picture, about, 1, FULL_COLORS, about + 16]) == 0) {
            let row = peek4(about + 24) << 32 >> 32;
            for (let y in 0..<peek(i + TALL)) {
                let from = peek(about + 32) + y * row;
                let to = rowOf(i, y);
                for (let x in 0..<peek(i + WIDE)) {
                    let c = peek4(from + x * 4);
                    poke4(to + x * 4, if (c >>> 24 == 255) c else shade(c | 0xFF000000, c >>> 24));
                }
            }
            askShort("gdiplus.GdipBitmapUnlockBits", [picture, about + 16]);
        } else {
            imageFree(i);
            i = drawFail("impossible de lire l'image « ${sharedText(path)} » : elle est abîmée");
        }
        give(about, 48);
    }
    askShort("gdiplus.GdipDisposeImage", [picture]);
    return i;
}

// Une photo prise debout : l'appareil l'a noté dans le fichier, sans tourner l'image. Cette note est au début d'un .jpg, dans une partie
// « Exif » où chaque nombre s'écrit dans l'ordre de l'appareil.
private let NOTE_ROOM = 262144;
private method turnPhoto(path: int, picture: int) {
    let file = openToRead(path);
    if (file < 0) { return; }
    let room = take(NOTE_ROOM);
    let size = max(readPart(file, room, NOTE_ROOM), 0);
    closeFile(file);
    let turn = match (positionIn(room, size)) { 2 => 4; 3 => 2; 4 => 6; 5 => 5; 6 => 1; 7 => 7; 8 => 3; else => 0; };
    give(room, NOTE_ROOM);
    if (turn != 0) { askShort("gdiplus.GdipImageRotateFlip", [picture, turn]); }
}

// De 1 à 8 : comment l'appareil était tenu ; 0 si rien ne le dit.
private method(int) positionIn(at: int, size: int) {
    if (size < 4 || peek2(at) != 0xD8FF) { return 0; }
    var part = 2;
    while (part + 10 < size && peek1(at + part) == 0xFF) {
        let kind = peek1(at + part + 1);
        let length = numberIn(at + part + 2, 2, true);
        if (kind == 0xDA || length < 2) { return 0; }
        if (kind == 0xE1 && peek4(at + part + 4) == 0x66697845) { return positionNote(at + part + 10, min(length - 8, size - part - 10)); }
        part += 2 + length;
    }
    return 0;
}
private method(int) positionNote(at: int, size: int) {
    if (size < 14) { return 0; }
    let isBig = peek2(at) == 0x4D4D;
    let list = numberIn(at + 4, 4, isBig);
    if (list + 2 > size) { return 0; }
    for (let i in 0..<numberIn(at + list, 2, isBig)) {
        let place = list + 2 + i * 12;
        if (place + 12 > size) { return 0; }
        if (numberIn(at + place, 2, isBig) == 0x112) { return numberIn(at + place + 8, 2, isBig); }
    }
    return 0;
}
private method(int) numberIn(at: int, size: int, isBig: bool) {
    var n = 0;
    for (let i in 0..<size) { n = n << 8 | peek1(at + (if (isBig) i else size - 1 - i)); }
    return n;
}

private method(bool) imageSave(i: int, path: int) {
    let file = openToWrite(path, false);
    if (file < 0) { drawFail("impossible d'écrire l'image « ${sharedText(path)} » : ${whyUnread(file)}"); return false; }
    closeFile(file);
    startPictures();
    let count = pixelCount(i);
    let from = peek(i + PIXELS);
    let wide = peek(i + WIDE);
    var isFull = true;
    for (let p in 0..<count) { if (peek4(from + p * 4) >>> 24 < 255) { isFull = false; } }
    let row = if (isFull) (wide * 3 + 3) & ~3 else wide * 4;       // sans opacité, le fichier est plus petit
    let size = max(row * peek(i + TALL), 8);
    let plain = take(size);
    for (let y in 0..<peek(i + TALL)) {
        for (let x in 0..<wide) {
            let c = plainColor(peek4(rowOf(i, y) + x * 4));
            if (!isFull) { poke4(plain + y * row + x * 4, c); continue; }
            let to = plain + y * row + x * 3;
            poke2(to, c);
            poke1(to + 2, c >>> 16);
        }
    }
    let at = take(24);
    poke(at, 0);
    poke(at + 8, 0x11D31A04557CF406);       // le nom que Windows donne à ce format
    poke(at + 16, 0x2EF31EF80000739A);
    var error = askShort("gdiplus.GdipCreateBitmapFromScan0", [wide, peek(i + TALL), row, if (isFull) PLAIN_COLORS else FULL_COLORS, plain, at]);
    if (error == 0) {
        let name = widePath(pathOf(path));
        error = askShort("gdiplus.GdipSaveImageToFile", [peek(at), name, at + 8, 0]);
        dropWide(name);
        askShort("gdiplus.GdipDisposeImage", [peek(at)]);
    }
    give(at, 24);
    give(plain, size);
    if (error != 0) { drawFail("impossible d'écrire l'image « ${sharedText(path)} » : le disque est peut-être plein"); }
    return error == 0;
}
