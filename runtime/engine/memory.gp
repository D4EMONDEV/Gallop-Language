// --- Mémoire ----------------------------------------------------------------------------------
// Chaque objet prend une place dont la taille est l'une de celles-ci : de 16 en 16 octets jusqu'à 256, puis quatre tailles par
// doublement. Rendue, une place attend le prochain objet de cette taille. Au-delà d'un mégaoctet, chaque place vient de Linux, et lui est
// rendue.

private let LAST_KEPT = 64;                 // la dernière sorte de place que l'on garde : un mégaoctet
private let LAST_CHUNK = 4_194_304;

private method(int) kindOf(size: int) {
    if (size <= 256) { return (size + 15) >> 4; }
    let bit = highestOne(size - 1);
    return 4 * bit + ((size - 1) >>> (bit - 2)) - 19;
}

private method(int) sizeOfKind(kind: int) {
    if (kind <= 16) { return kind << 4; }
    return ((kind - 17 & 3) + 5) << (((kind - 17) >> 2) + 6);
}

private method(int) mapPages(size: int) {
    let at = systemLong(9, 0, size, 3, 0x22, -1, 0);            // mmap
    if (at < 0 && at > -4096) { panic(TOO_BIG, null); }
    return at;
}

private method(int) take(size: int) {
    if (size > 1 << 47 || size < 0) { panic(TOO_BIG, null); }
    return takeKind(kindOf(size));
}

private method(int) takeKind(kind: int) {
    if (isCounting()) {
        let at = findPlace(kind);
        fillBytes(at, 0xDB, sizeOfKind(kind));
        return at;
    }
    return findPlace(kind);
}

private method(int) findPlace(kind: int) {
    if (kind > LAST_KEPT) { return mapPages(sizeOfKind(kind)); }
    let at = peek(room() + kind * 8);
    if (at == 0) { return openRoom(kind); }
    poke(room() + kind * 8, peek(at));
    return at;
}

// Une place qui n'a encore servi à personne.
private method(int) openRoom(kind: int) {
    let size = sizeOfKind(kind);
    var left = Engine.chunkEnd - Engine.chunk;
    if (left < size) {
        while (left >= 16) {        // ce qui reste servira à des objets plus petits
            var smaller = kindOf(left);
            if (sizeOfKind(smaller) > left) { smaller--; }
            giveKind(Engine.chunk, smaller);
            Engine.chunk += sizeOfKind(smaller);
            left -= sizeOfKind(smaller);
        }
        if (size > Engine.chunkSize / 4) { return mapPages(size); }
        Engine.chunk = mapPages(Engine.chunkSize);
        Engine.chunkEnd = Engine.chunk + Engine.chunkSize;
        if (Engine.chunkSize < LAST_CHUNK) { Engine.chunkSize *= 2; }
    }
    let at = Engine.chunk;
    Engine.chunk += size;
    return at;
}

private method giveKind(at: int, kind: int) {
    if (isCounting()) { fillBytes(at, 0xDB, sizeOfKind(kind)); }        // --leak-check : s'en servir encore se verra
    if (kind > LAST_KEPT) { system(11, at, sizeOfKind(kind), 0); return; }      // munmap
    poke(at, peek(room() + kind * 8));
    poke(room() + kind * 8, at);
}

private method give(at: int, size: int) { giveKind(at, kindOf(size)); }

// Une place plus grande, avec le même contenu. `used` : ce qu'il y a à garder.
private method(int) widen(at: int, old: int, used: int, wanted: int) {
    if (wanted > 1 << 47 || wanted < 0) { panic(TOO_BIG, null); }
    let from = kindOf(old);
    let to = kindOf(wanted);
    if (from == to) { return at; }
    if (from > LAST_KEPT && to > LAST_KEPT) {
        let moved = systemLong(25, at, sizeOfKind(from), sizeOfKind(to), 1, 0, 0);     // mremap
        if (moved < 0 && moved > -4096) { panic(TOO_BIG, null); }
        return moved;
    }
    let place = takeKind(to);
    copyWords(place, at, used);
    giveKind(at, from);
    return place;
}

// Recopie ces octets ailleurs. Les deux endroits ne se recouvrent pas.
private method copyWords(to: int, from: int, count: int) {
    if (count >= 200) { copyBytes(to, from, count); return; }
    if (count >= 8) {
        var i = 0;
        while (i < count - 8) {
            poke(to + i, peek(from + i));
            i += 8;
        }
        poke(to + (count - 8), peek(from + (count - 8)));
        return;
    }
    if (count >= 4) {
        let last = peek4(from + (count - 4));
        poke4(to, peek4(from));
        poke4(to + (count - 4), last);
        return;
    }
    if (count > 0) {
        let middle = peek1(from + (count >> 1));
        let last = peek1(from + (count - 1));
        poke1(to, peek1(from));
        poke1(to + (count >> 1), middle);
        poke1(to + (count - 1), last);
    }
}

// De même s'ils peuvent se recouvrir.
private method moveBytes(to: int, from: int, count: int) {
    if (to <= from || to >= from + count) { copyBytes(to, from, count); return; }
    var i = count;
    while (i >= 8) {
        i -= 8;
        poke(to + i, peek(from + i));
    }
    while (i > 0) {
        i--;
        poke1(to + i, peek1(from + i));
    }
}

private method(int) timesSize(count: int, size: int) {
    if (count < 0 || highPart(count, size) != 0 || count * size < 0) { panic(TOO_BIG, null); }
    return count * size;
}

// --- Objets -----------------------------------------------------------------------------------
// Un objet commence par deux compteurs : les références, puis, de 256 en 256, les références faibles, plus une tant que l'objet est
// vivant. Les huit bits du bas du second disent quelle sorte de place il occupe. Dès qu'il commence son destructeur, un objet part de
// DYING : les références prises et rendues se comptent, sans jamais le relancer.

private let ONE_WEAK = 256;
private let MANY_WEAK = 0xFFFFFE00;         // au-delà, l'objet garde sa place pour toujours
private let DYING = 0x70000000;
private let MAX_DEPTH = 256;
private let MAX_DESTRUCTORS = 32;

private method(int) newObject(size: int, type: int) {
    if (isCounting()) { poke(type + 16, peek(type + 16) + 1); }
    let kind = kindOf(size);
    let at = takeKind(kind);
    poke(at, 1 | (ONE_WEAK + kind) << 32);
    poke(at + 8, type);
    return at;
}

private method weakRetain(o: int) {
    if (o != 0 && peek4(o + 4) < MANY_WEAK) { poke4(o + 4, peek4(o + 4) + ONE_WEAK); }
}

private method weakRelease(o: int) {
    if (o == 0) { return; }
    let count = peek4(o + 4);
    if (count >= MANY_WEAK) { return; }
    if (count < 2 * ONE_WEAK) { giveKind(o, count - ONE_WEAK); return; }
    poke4(o + 4, count - ONE_WEAK);
}

// Lit une référence faible : une référence forte, ou null si l'objet a disparu ou est en train de disparaître.
private method(int) weakLoad(o: int) {
    if (o == 0) { return 0; }
    let count = peek4(o);
    if (count == 0 || count >>> 28 == 7) { return 0; }
    poke4(o, count + 1);
    return o;
}

private method release(o: int) {
    if (o == 0) { return; }
    let count = peek4(o) - 1;
    poke4(o, count);
    if (count == 0) { destroy(o); }
}

// Libérer la tête d'une longue liste chaînée libère toute la liste. Pour ne pas épuiser la pile, au-delà d'une certaine profondeur les
// objets attendent leur tour.
private method destroy(o: int) {
    let type = peek(o + 8);
    if (isCounting()) { poke(type + 16, peek(type + 16) - 1); }
    if (peek(type + 8) == 0 && peek(type + 32) == 0) { weakRelease(o); return; }
    if (Engine.depth >= MAX_DEPTH) { wait(o, Engine.waitingLength); return; }
    dropNow(o);
    if (Engine.depth == 0 && Engine.waitingLength > Engine.waitingBase) {
        while (Engine.waitingLength > Engine.waitingBase) {
            Engine.waitingLength--;
            dropNow(peek(Engine.waiting + Engine.waitingLength * 8));
        }
    }
}

private method wait(o: int, place: int) {
    if (Engine.waitingLength == Engine.waitingRoom) {
        let more = max(2 * Engine.waitingRoom, 64);
        Engine.waiting = if (Engine.waiting == 0) take(more * 8)
            else widen(Engine.waiting, Engine.waitingRoom * 8, Engine.waitingLength * 8, more * 8);
        Engine.waitingRoom = more;
    }
    let at = Engine.waiting + place * 8;
    moveBytes(at + 8, at, (Engine.waitingLength - place) * 8);
    poke(at, o);
    Engine.waitingLength++;
}

private method dropNow(o: int) {
    let type = peek(o + 8);
    Engine.depth++;
    let isDone = peek(type + 32) == 0 || runDestructor(o);
    let drop = peek(peek(o + 8) + 8);
    if (isDone && drop != 0) { callWith(drop, o); }
    Engine.depth--;
    if (isDone && peek(o + 8) != 0) { weakRelease(o); }
}

private method(string) nameOfType(type: int) { return sharedText(peek(type)); }

// Un texte que quelqu'un d'autre garde.
private method(string) sharedText(text: int) {
    poke4(text, peek4(text) + 1);
    return textAt(text);
}

// Un destructeur est du code comme un autre : ce qu'il relâche doit disparaître aussitôt, même si l'on est déjà loin dans une liste
// chaînée. La profondeur repart donc de 0, sauf si trop de destructeurs se lancent l'un l'autre ; ce qu'il met alors en attente est
// détruit après lui. Renvoie false si l'objet doit attendre avant de disparaître.
private method(bool) runDestructor(o: int) {
    let type = peek(o + 8);
    if (peek4(o) == 0) {
        let depth = Engine.depth;
        let base = Engine.waitingBase;
        let start = Engine.waitingLength;
        poke4(o, DYING);
        Engine.destroyed++;
        Engine.waitingBase = start;
        Engine.destructors++;
        if (Engine.destructors <= MAX_DESTRUCTORS) { Engine.depth = 0; }
        let thrown = Engine.thrown;     // cet objet disparaît peut-être à cause d'une erreur, que son destructeur ignore
        Engine.thrown = 0;
        callWith(peek(type + 32), o);
        if (Engine.thrown != 0) {       // rien ne pourrait l'attraper
            reportUncaught("le destructeur de « ${sharedText(peek(type))} »");
            exitWith(101);
        }
        Engine.thrown = thrown;
        Engine.destructors--;
        Engine.depth = depth;
        Engine.waitingBase = base;
        // Ce qui le retient encore est peut-être seulement en attente : il passera après.
        if (peek4(o) != DYING && Engine.waitingLength > start) {
            wait(o, start);
            return false;
        }
    }
    if (peek4(o) != DYING) { panic("un objet « ${nameOfType(type)} » est encore utilisé après son destructeur", sharedText(peek(type + 40))); }
    return true;
}

// Un constructeur lance une erreur : l'objet n'a jamais été terminé, et son destructeur ne se lance pas. Ses champs sont relâchés, sauf
// si l'objet s'est déjà rangé ailleurs : il est alors complet.
private method abandon(o: int) {
    let count = peek4(o) - 1;
    poke4(o, count);
    if (count != 0) { return; }
    let type = peek(o + 8);
    if (isCounting()) { poke(type + 16, peek(type + 16) - 1); }
    if (peek(type + 8) != 0) { callWith(peek(type + 8), o); }
    weakRelease(o);
}

// --- Héritage ---
// La part de chaque classe, de la plus précise à la plus générale.

private method dropParts(o: int) {
    var type = peek(o + 8);
    while (type != 0) {
        if (peek(type + 56) != 0) { callWith(peek(type + 56), o); }
        type = peek(type + 48);
    }
}

private method finishParts(o: int) {
    var type = peek(o + 8);
    while (type != 0 && Engine.thrown == 0) {
        if (peek(type + 64) != 0) { callWith(peek(type + 64), o); }
        type = peek(type + 48);
    }
}

// Pendant la construction d'un Chien, l'objet est un Animal dès que le constructeur d'Animal a rempli sa part, et ne devient un Chien
// qu'une fois complet : aucune méthode de Chien ne voit donc un champ qui n'a pas encore sa valeur.
private method become(o: int, type: int) {
    if (isCounting()) {
        let old = peek(o + 8);
        poke(old + 16, peek(old + 16) - 1);
        poke(type + 16, peek(type + 16) + 1);
    }
    poke(o + 8, type);
}

// Une erreur a interrompu la construction d'un objet de type `full`. `done` : la classe la plus précise dont le constructeur est terminé,
// ou 0. Si quelqu'un garde l'objet, il reste ce qu'il était devenu ; sinon, il disparaît comme un objet de type `done`, dont le
// destructeur se lance.
private method undo(o: int, full: int, done: int) {
    let kept = if (peek4(o) > 1) peek(o + 8) else done;
    var type = full;
    while (type != 0 && type != kept) {
        if (peek(type + 56) != 0) { callWith(peek(type + 56), o); }
        type = peek(type + 48);
    }
    if (kept != 0) {
        become(o, kept);
        release(o);
        return;
    }
    let last = peek(o + 8);
    if (isCounting()) { poke(last + 16, peek(last + 16) - 1); }
    weakRelease(o);
}

private method reportLeaks(types: int) {
    flushOutput();
    var at = types;
    while (peek(at) != 0) {
        let type = peek(at);
        let count = peek(type + 16);
        if (count != 0) { showError("fuite mémoire : ${count} objet(s) « ${nameOfType(type)} » jamais libéré(s)\n"); }
        at += 8;
    }
}
