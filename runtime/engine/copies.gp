// --- Recopier pour une autre tâche ---------------------------------------------------------------------
// Une tâche ne partage rien avec les autres : ce qu'elle reçoit est recopié, avec tout ce que cela contient. Deux références vers un même
// objet mènent ensuite à une même copie, même si cet objet se contient. Les originaux ne changent jamais, pas même leurs compteurs :
// plusieurs tâches peuvent recopier le même en même temps, si son propriétaire attend.
//
// Un objet est d'abord recopié tel quel. La fonction que donne la description de son type, écrite par compiler/m_copies.gp, remplace ensuite
// ce qu'il contient par d'autres copies. Elle attend finishCopies : une longue liste chaînée ne remplit donc pas la pile.

// Ce que dit la description d'un tableau de ses éléments : 0 s'il suffit de les recopier tels quels, ONE_OBJECT si chacun est l'adresse d'un objet, ou 0.
private let ONE_OBJECT = 2;

private method(int) copyObject(o: int) {
    if (o == 0 || isUntouched(o)) { return o; }
    let type = peek(o + 8);
    let isShared = peek4(o) != 1 || peek4(o + 4) >= 2 * ONE_WEAK;       // sinon, on ne le retrouvera pas
    var place = 0;
    if (isShared) {
        if (Engine.copyCount * 2 >= Engine.copyRoom) { widenCopies(); }
        place = placeOfCopy(o);
        if (peek(place) != 0) {
            let known = peek(place + 8);
            poke4(known, peek4(known) + 1);
            return known;
        }
    }
    // La description d'un enum donne la taille de son plus grand cas : celui-ci peut occuper une place plus petite.
    let size = if (type == textType()) peek(o + 16) + 41 else min(peek(type + 88), sizeOfKind(peek4(o + 4) & 255));
    let copy = newObject(size, type);
    copyWords(copy + 16, o + 16, size - 16);
    if (isShared) {
        poke(place, o);
        poke(place + 8, copy);
        Engine.copyCount++;
    }
    if (peek(type + 96) != 0) {
        if (Engine.unfinishedCount == Engine.unfinishedRoom) {
            Engine.unfinished = moreWords(Engine.unfinished, Engine.unfinishedRoom);
            Engine.unfinishedRoom = max(2 * Engine.unfinishedRoom, 64);
        }
        poke(Engine.unfinished + Engine.unfinishedCount * 8, copy);
        Engine.unfinishedCount++;
    }
    return copy;
}

// Une référence faible, rangée ici dans une copie : elle mène à la copie de son objet, s'il y en a une, et sinon à rien.
private method copyWeak(at: int) {
    if (Engine.weakCount == Engine.weakRoom) {
        Engine.weaks = moreWords(Engine.weaks, Engine.weakRoom);
        Engine.weakRoom = max(2 * Engine.weakRoom, 64);
    }
    poke(Engine.weaks + Engine.weakCount * 8, at);
    Engine.weakCount++;
}

// Une adresse du C : cet objet reste à la tâche qui l'a créé.
private method(int) copyNothing(address: int) {
    if (address != 0) { Engine.isLost = 1; }
    return 0;
}

private method(int) moreWords(at: int, count: int) {
    return if (count == 0) take(64 * 8) else widen(at, count * 8, count * 8, 2 * count * 8);
}

// La place de cet objet parmi ceux que l'on pourrait retrouver, ou celle où le mettre ; sa copie est rangée 8 octets après.
private method(int) placeOfCopy(o: int) {
    var i = o * SCATTER >>> 32 & Engine.copyRoom - 1;
    while (true) {
        let at = Engine.copies + i * 16;
        if (peek(at) == 0 || peek(at) == o) { return at; }
        i = i + 1 & Engine.copyRoom - 1;
    }
}

private method widenCopies() {
    let old = Engine.copies;
    let count = Engine.copyRoom;
    Engine.copyRoom = if (count == 0) 64 else 4 * count;
    Engine.copies = take(Engine.copyRoom * 16);
    fillBytes(Engine.copies, 0, Engine.copyRoom * 16);
    for (let i in 0..<count) {
        let at = old + i * 16;
        if (peek(at) == 0) { continue; }
        let place = placeOfCopy(peek(at));
        poke(place, peek(at));
        poke(place + 8, peek(at + 8));
    }
    if (count > 0) { give(old, count * 16); }
}

// Termine toutes les copies commencées.
private method finishCopies() {
    while (Engine.unfinishedCount > 0) {
        Engine.unfinishedCount--;
        let o = peek(Engine.unfinished + Engine.unfinishedCount * 8);
        callWith(peek(peek(o + 8) + 96), o);
    }
    for (let i in 0..<Engine.weakCount) {
        let at = peek(Engine.weaks + i * 8);
        let copy = if (peek(at) == 0 || Engine.copyRoom == 0) 0 else peek(placeOfCopy(peek(at)) + 8);
        poke(at, copy);
        weakRetain(copy);
    }
    if (Engine.copyRoom > 0) { give(Engine.copies, Engine.copyRoom * 16); }
    if (Engine.unfinishedRoom > 0) { give(Engine.unfinished, Engine.unfinishedRoom * 8); }
    if (Engine.weakRoom > 0) { give(Engine.weaks, Engine.weakRoom * 8); }
    Engine.copyRoom = 0;
    Engine.copyCount = 0;
    Engine.unfinishedRoom = 0;
    Engine.weakRoom = 0;
    Engine.weakCount = 0;
}

private method(int) twin(o: int) {
    let copy = copyObject(o);
    finishCopies();
    return copy;
}

// --- Le contenu d'un tableau ou d'un dictionnaire que l'on vient de recopier : c'est encore celui de l'original ---

private method(int) copyData(at: int, used: int, size: int) {
    if (size == 0) { return 0; }
    let copy = take(size);
    copyWords(copy, at, used);
    return copy;
}

private method detachList(list: int) {
    let size = peek(list + 16) * peek(peek(list + 8) + 104);
    poke(list + 32, copyData(peek(list + 32), size, size));
    poke(list + 24, peek(list + 16));
    poke(list + 40, 0);
}

private method detachMap(map: int) {
    let place = peek(map + 32);
    let used = peek(map + 24);
    poke4(map + 88, 0);                     // les « for » en cours sont ceux de l'original
    for (let part in [48, 56]) {
        let size = peek(map + part + 48);
        poke(map + part, copyData(peek(map + part), used * size, place * size));
    }
    poke(map + 64, copyData(peek(map + 64), used * 4, place * 4));
    poke(map + 72, copyData(peek(map + 72), place * 16, place * 16));
}

// Une clé que l'on retrouve d'après l'adresse d'un objet : sa copie en a une autre.
private method renewHash(map: int, i: int, hash: int) { poke4(peek(map + 64) + i * 4, summary(hash)); }
