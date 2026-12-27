// --- Dossiers -------------------------------------------------------------------------------------
// Les noms sont gardés dans le texte en construction, qui peut changer d'adresse : on se souvient de leur place, pas de leur adresse.

private method(int) nameAt(at: int) { return Engine.text + at; }
private method(int) after(at: int) { return at + lengthOfC(nameAt(at)) + 1; }

// Ajoute au texte en construction ce qui s'y trouve déjà.
private method addAgain(at: int, count: int) {
    let to = openText(count);
    copyBytes(to, nameAt(at), count);
    Engine.textTop += count;
}

// Les noms de ce que contient un dossier, dans l'ordre de sort().
private method(int) folderNames(path: int, type: int) {
    let file = openFolder(pathOf(path));
    if (file < 0) { return 0; }
    let list = newList(type, 0, 8);
    let start = Engine.textTop;
    let isRead = addNames(file);
    closeFolder(file);
    let end = Engine.textTop;
    var at = start;
    while (at < end) {
        let next = after(at);
        pushWord(list, textFromBytes(nameAt(at), next - at - 1));
        at = next;
    }
    Engine.textTop = start;
    if (!isRead) { release(list); return 0; }
    sortTexts(list, 8, false);
    return list;
}

// Les chemins de tous les fichiers de ce dossier et de ceux qu'il contient. Un dossier que l'on ne peut pas lire est sauté.
private method(int) allFiles(path: int, type: int) {
    let file = openFolder(pathOf(path));
    if (file < 0) { return 0; }
    let list = newList(type, 0, 8);
    let start = Engine.textTop;
    addText(path);
    if (peek1(nameAt(Engine.textTop - 1)) != 47) { addChar(47); }
    let isRead = addFiles(file, start, list);
    closeFolder(file);
    Engine.textTop = start;
    if (!isRead) { release(list); return 0; }
    sortTexts(list, 8, false);
    return list;
}

// --- Dossiers provisoires ---

// Se souvient de ce dossier, dont le chemin finit le texte en construction depuis `start` : il s'effacera à la fin du programme, quelle qu'elle
// soit. Chacun est rangé avec le suivant et la place qu'il occupe.
private method keepTemp(start: int) {
    let size = 16 + Engine.textTop - start;
    let at = take(size);
    poke(at + 8, size);
    copyBytes(at + 16, nameAt(start), size - 16);
    if (hasTasks()) { lock(SIGNALS); }
    poke(at, Shared.temps);
    Shared.temps = at;
    Shared.tidy = codeOf("removeTemps");
    if (hasTasks()) { unlock(SIGNALS); }
}

// Appelée une seule fois, juste avant la fin : un échec en chemin ne recommence rien.
private method(int) removeTemps(place: int) {
    var at = Shared.temps;
    Shared.temps = 0;
    Shared.tidy = 0;
    while (at != 0) {
        removeOwn(at + 16);                 // le programme a pu l'effacer lui-même, ou le déplacer
        let next = peek(at);
        give(at, peek(at + 8));
        at = next;
    }
    return 0;
}
