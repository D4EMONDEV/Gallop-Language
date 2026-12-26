// --- Fichiers d'images ----------------------------------------------------------------------------------------
// Le système sait déjà les lire et les écrire : voir linux/files.gp et windows/files.gp.

// Le début d'un texte du C, qui peut contenir n'importe quoi.
private method(string) startOfText(at: int, most: int) {
    var count = 0;
    while (count < most && peek1(at + count) != 0) { count++; }
    return textAt(textFromBytes(at, count));
}

private method(int) openImage(path: int, side: int) {
    let file = openToRead(path);
    if (file < 0) { return drawFail("impossible de lire l'image « ${sharedText(path)} » : ${whyUnread(file)}"); }
    let start = take(8);
    poke(start, 0);
    readPart(file, start, 8);
    closeFile(file);
    let isPng = peek(start) == 0x0A1A0A0D474E5089;
    give(start, 8);
    return readPicture(path, side, isPng);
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
