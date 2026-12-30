// --- Mémoire ----------------------------------------------------------------------------------
// Chaque objet prend une place dont la taille est l'une de celles-ci : de 16 en 16 octets jusqu'à 256, puis quatre tailles par
// doublement. Rendue, une place attend le prochain objet de cette taille. Au-delà d'un mégaoctet, chaque place vient du système. La lui rendre
// aussitôt coûterait cher à un programme qui en reprend une semblable peu après, car il remplit de zéros chacune de ses pages : on en garde
// quelques-unes.
//
// Avec des tâches, chaque fil a ses propres places libres, et n'attend donc personne. Mais celles que l'un rend sont parfois celles qu'un
// autre a prises, comme les messages d'un canal : dès qu'il en a une poignée d'avance, il la passe à tous, et celui qui en manque la prend.

private let LAST_KEPT = 64;                 // la dernière sorte de place que l'on garde toujours : un mégaoctet
private let LAST_LARGE = 84;                // et celle que l'on garde parfois : 32
private let FIRST_CHUNK = 65536;
private let LAST_CHUNK = 4_194_304;
// Dans room() : combien de places libres a la poignée en cours, pour chaque taille, puis celle qu'il garde d'avance.
private let COUNTS = 2048;
private let SPARES = 2600;
private let LARGE = 3200;                   // et ses grandes places libres : seules celles après LAST_KEPT s'en servent

private method(int) kindOf(size: int) { return if (size <= 256) (size + 15) >> 4 else largeKind(size); }
private method(int) largeKind(size: int) {
    let bit = highestOne(size - 1);
    return 4 * bit + ((size - 1) >>> (bit - 2)) - 19;
}

private method(int) sizeOfKind(kind: int) {
    if (kind <= 16) { return kind << 4; }
    return ((kind - 17 & 3) + 5) << (((kind - 17) >> 2) + 6);
}

private method(int) mapPages(size: int) {
    var at = askPages(size);
    if (at == 0 && Engine.largeKept > 0) {
        returnLarge();
        at = askPages(size);
    }
    if (at == 0) { panic(TOO_BIG, null); }
    return at;
}

// Où est la première des grandes places libres de cette sorte.
private method(int) largeOf(kind: int) { return room() + LARGE + (kind - LAST_KEPT) * 8; }
private method(bool) hasLarge(kind: int) { return kind <= LAST_LARGE && peek(largeOf(kind)) != 0; }

private method(int) takeLarge(kind: int) {
    if (!hasLarge(kind)) { return mapPages(sizeOfKind(kind)); }
    let at = peek(largeOf(kind));
    poke(largeOf(kind), peek(at));
    Engine.largeKept -= sizeOfKind(kind);
    return at;
}

// --leak-check la rend toujours au système : s'en servir encore arrête alors le programme.
private method giveLarge(at: int, kind: int) {
    let size = sizeOfKind(kind);
    let most = if (hasTasks()) 16 << 20 else 32 << 20;          // pour chaque fil
    if (kind > LAST_LARGE || size > most || isCounting()) { returnPages(at, size); return; }
    if (Engine.largeKept + size > most) { returnLarge(); }      // elles ne servent peut-être plus
    poke(at, peek(largeOf(kind)));
    poke(largeOf(kind), at);
    Engine.largeKept += size;
}

private method returnLarge() {
    for (let kind in LAST_KEPT + 1..LAST_LARGE) {
        while (hasLarge(kind)) { returnPages(takeLarge(kind), sizeOfKind(kind)); }
    }
}

private method(int) take(size: int) {
    if (size > 1 << 47 || size < 0) { panic(TOO_BIG, null); }
    return takeKind(kindOf(size));
}

// Il y a presque toujours une place libre de cette sorte : la prendre ne demande que deux lectures et une écriture.
private method(int) takeKind(kind: int) {
    let at = if (kind > LAST_KEPT || isCounting()) 0 else peek(room() + kind * 8);
    if (at == 0) { return takeSlowly(kind); }
    poke(room() + kind * 8, peek(at));
    if (hasTasks()) { poke(room() + COUNTS + kind * 8, peek(room() + COUNTS + kind * 8) - 1); }
    return at;
}

private method(int) takeSlowly(kind: int) {
    if (isCounting()) {
        let at = findPlace(kind);
        fillBytes(at, 0xDB, sizeOfKind(kind));
        return at;
    }
    return findPlace(kind);
}

private method(int) findPlace(kind: int) {
    if (kind > LAST_KEPT) { return takeLarge(kind); }
    let at = peek(room() + kind * 8);
    if (at == 0) {
        if (hasTasks()) { return takeHandful(kind); }
        return openRoom(kind);
    }
    poke(room() + kind * 8, peek(at));
    if (hasTasks()) { poke(room() + COUNTS + kind * 8, peek(room() + COUNTS + kind * 8) - 1); }
    return at;
}

private method(int) handful(kind: int) { return if (kind <= 16) 128 else 8; }

private method(int) takeHandful(kind: int) {
    var at = peek(room() + SPARES + kind * 8);
    var count = handful(kind);
    if (at != 0) { poke(room() + SPARES + kind * 8, 0); }
    else if (peek(common() + POOLS + kind * 8) != 0) {
        lock(MEMORY);
        at = peek(common() + POOLS + kind * 8);
        if (at != 0) {
            let next = peek(at + 8);
            poke(common() + POOLS + kind * 8, next & 0xFFFFFFFFFFFF);
            count = next >>> 48;
        }
        unlock(MEMORY);
    }
    if (at == 0) { return openRoom(kind); }
    poke(room() + kind * 8, peek(at));
    poke(room() + COUNTS + kind * 8, count - 1);
    return at;
}

// La première place d'une poignée dit où est la poignée suivante, et combien elle-même en a.
private method shareHandful(kind: int, at: int, count: int) {
    lock(MEMORY);
    poke(at + 8, count << 48 | peek(common() + POOLS + kind * 8));
    poke(common() + POOLS + kind * 8, at);
    unlock(MEMORY);
}

private method noteGiven(kind: int) {
    let count = peek(room() + COUNTS + kind * 8) + 1;
    poke(room() + COUNTS + kind * 8, count);
    if (count >= handful(kind)) { passHandful(kind, count); }
}
private method passHandful(kind: int, count: int) {
    let spare = peek(room() + SPARES + kind * 8);
    if (spare != 0) { shareHandful(kind, spare, count); }
    poke(room() + SPARES + kind * 8, peek(room() + kind * 8));
    poke(room() + kind * 8, 0);
    poke(room() + COUNTS + kind * 8, 0);
}

// Rend ce que ce fil gardait pour aller plus vite, comme les polices déjà lues.
private method endCaches() {
    if (Engine.lastly != 0) { callWith(Engine.lastly, 0); }
    Engine.lastly = 0;
}

// Ce fil disparaît : tout ce qu'il gardait sert aux autres.
private method leaveMemory() {
    endCaches();
    if (Engine.textRoom != 0) { give(Engine.text, Engine.textRoom); }
    if (Engine.waitingRoom != 0) { give(Engine.waiting, Engine.waitingRoom * 8); }
    if (Engine.shownRoom != 0) { give(Engine.shown, Engine.shownRoom * 8); }
    if (Engine.numbers != 0) { give(Engine.numbers, 3 * BIG_ROOM); }
    if (Engine.powers != 0) { give(Engine.powers, POWERS_ROOM); }
    for (let kind in 1..LAST_KEPT) {
        let count = peek(room() + COUNTS + kind * 8);
        if (count > 0) { shareHandful(kind, peek(room() + kind * 8), count); }
        let spare = peek(room() + SPARES + kind * 8);
        if (spare != 0) { shareHandful(kind, spare, handful(kind)); }
    }
    returnLarge();
    if (Engine.chunkEnd - Engine.chunk < 16) { return; }
    lock(MEMORY);
    poke(Engine.chunk, Shared.chunks);
    poke(Engine.chunk + 8, Engine.chunkEnd);
    Shared.chunks = Engine.chunk;
    unlock(MEMORY);
}

// Une place qui n'a encore servi à personne.
private method(int) openRoom(kind: int) {
    let size = sizeOfKind(kind);
    var left = Engine.chunkEnd - Engine.chunk;
    while (left < size) {
        while (left >= 16) {        // ce qui reste servira à des objets plus petits
            var smaller = kindOf(left);
            if (sizeOfKind(smaller) > left) { smaller--; }
            giveKind(Engine.chunk, smaller);
            Engine.chunk += sizeOfKind(smaller);
            left -= sizeOfKind(smaller);
        }
        let wanted = max(2 * Engine.chunkSize, FIRST_CHUNK);
        if (size > wanted / 4) { return mapPages(size); }
        openChunk(min(wanted, LAST_CHUNK));
        left = Engine.chunkEnd - Engine.chunk;
    }
    let at = Engine.chunk;
    Engine.chunk += size;
    return at;
}

private method openChunk(size: int) {
    if (hasTasks() && Shared.chunks != 0) {
        lock(MEMORY);
        let at = Shared.chunks;
        if (at != 0) {
            Shared.chunks = peek(at);
            Engine.chunk = at;
            Engine.chunkEnd = peek(at + 8);
        }
        unlock(MEMORY);
        if (at != 0) { return; }
    }
    Engine.chunk = mapPages(size);
    Engine.chunkEnd = Engine.chunk + size;
    Engine.chunkSize = size;
}

private method giveKind(at: int, kind: int) {
    if (kind > LAST_KEPT || isCounting()) { giveSlowly(at, kind); return; }
    keepPlace(at, kind);
}
private method giveSlowly(at: int, kind: int) {
    if (isCounting()) { fillBytes(at, 0xDB, sizeOfKind(kind)); }        // --leak-check : s'en servir encore se verra
    if (kind > LAST_KEPT) { giveLarge(at, kind); return; }
    keepPlace(at, kind);
}
private method keepPlace(at: int, kind: int) {
    poke(at, peek(room() + kind * 8));
    poke(room() + kind * 8, at);
    if (hasTasks()) { noteGiven(kind); }
}

private method give(at: int, size: int) { giveKind(at, kindOf(size)); }

// Une place plus grande, avec le même contenu. `used` : ce qu'il y a à garder.
private method(int) widen(at: int, old: int, used: int, wanted: int) {
    if (wanted > 1 << 47 || wanted < 0) { panic(TOO_BIG, null); }
    let from = kindOf(old);
    let to = kindOf(wanted);
    if (from == to) { return at; }
    if (from > LAST_KEPT && to > LAST_KEPT && !hasLarge(to)) {
        let moved = stretchPages(at, sizeOfKind(from), sizeOfKind(to));
        if (moved != 0) { return moved; }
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
    if (to >= from + count || from >= to + count) { copyWords(to, from, count); return; }
    if (to <= from) {
        if (from - to >= 64) { copyBytes(to, from, count); return; }            // il est très lent si les deux endroits sont plus proches
        var i = 0;
        while (i + 8 <= count) {
            poke(to + i, peek(from + i));
            i += 8;
        }
        while (i < count) {
            poke1(to + i, peek1(from + i));
            i++;
        }
        return;
    }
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

private method(int) newObject(size: int, type: int) { return newOfKind(kindOf(size), type); }

private method(int) newOfKind(kind: int, type: int) {
    if (isCounting()) { countObject(type, 1); }
    let at = if (isCounting()) newNoted(kind) else takeKind(kind);
    poke(at, 1 | (ONE_WEAK + kind) << 32);
    poke(at + 8, type);
    return at;
}

// Rend la place d'un objet que rien n'a encore rempli.
private method dropRoom(o: int) {
    if (isCounting()) { countObject(peek(o + 8), -1); }
    weakRelease(o);
}

// --leak-check : combien d'objets de ce type existent.
private method countObject(type: int, n: int) {
    if (hasTasks()) { addTogether(type + 16, n); return; }
    poke(type + 16, peek(type + 16) + n);
}

// Avec des tâches, le compteur de ce qui fait partie de l'exécutable, comme un texte écrit dans le programme, est négatif et ne change pas.
private method(bool) isUntouched(o: int) { return peek4(o) >>> 31 != 0; }

private method weakRetain(o: int) {
    if (o != 0 && peek4(o + 4) < MANY_WEAK) { poke4(o + 4, peek4(o + 4) + ONE_WEAK); }
}

private method weakRelease(o: int) {
    if (o == 0) { return; }
    let count = peek4(o + 4);
    if (count >= MANY_WEAK) { return; }
    if (count < 2 * ONE_WEAK) {
        if (isCounting()) { giveNoted(o, count - ONE_WEAK); } else { giveKind(o, count - ONE_WEAK); }
        return;
    }
    poke4(o + 4, count - ONE_WEAK);
    if (peek(o + 8) == textType()) { giveMarked(o); }
}
// Ce texte n'a plus aucune référence, sauf une marque : voir placeMark, dans texts.gp.
private method giveMarked(o: int) {
    moveMark(o, 0);
    weakRelease(o);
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
    if (hasTasks() && isUntouched(o)) { return; }
    let count = peek4(o) - 1;
    poke4(o, count);
    if (count == 0) { destroy(o); }
}

// Libérer un objet libère ce qu'il était seul à garder, et ainsi de suite. Pour ne pas épuiser la pile, au-delà d'une certaine profondeur les
// objets attendent leur tour.
private method destroy(o: int) {
    let type = peek(o + 8);
    if (isCounting()) { countObject(type, -1); }
    if (peek(type + 8) == 0 && peek(type + 32) == 0) { weakRelease(o); return; }
    if (Engine.depth >= MAX_DEPTH) { wait(o, Engine.waitingLength); return; }
    dropFrom(o);
    if (Engine.depth == 0 && Engine.waitingLength > Engine.waitingBase) {
        while (Engine.waitingLength > Engine.waitingBase) {
            Engine.waitingLength--;
            dropFrom(peek(Engine.waiting + Engine.waitingLength * 8));
        }
    }
}

// Un texte ne garde rien d'autre en vie, et n'a pas de destructeur : sa place se rend tout de suite.
private method destroyText(o: int) {
    let kind = peek4(o + 4) - ONE_WEAK;
    if (kind <= LAST_KEPT && !isCounting()) { keepPlace(o, kind); } else { destroy(o); }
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

// La fonction d'un type relâche ce que contient un objet, sauf le dernier de ses champs, qu'elle renvoie : c'est ici que l'on s'en occupe. Une
// longue liste chaînée se libère ainsi un objet après l'autre, et non l'un dans l'autre.
private method dropFrom(first: int) {
    var o = first;
    Engine.depth++;
    while (o != 0) {
        if (peek(peek(o + 8) + 32) != 0 && !runDestructor(o)) { break; }
        let drop = peek(peek(o + 8) + 8);
        let next = if (drop != 0) callWith(drop, o) else 0;
        if (peek(o + 8) != 0) { weakRelease(o); }
        o = if (next != 0 && isLast(next)) next else 0;
    }
    Engine.depth--;
}

// Rend une référence à cet objet : était-ce la dernière ?
private method(bool) isLast(o: int) {
    if (hasTasks() && isUntouched(o)) { return false; }
    let count = peek4(o) - 1;
    poke4(o, count);
    if (count == 0 && isCounting()) { countObject(peek(o + 8), -1); }
    return count == 0;
}

private method(string) nameOfType(type: int) { return sharedText(peek(type)); }

// Un texte que quelqu'un d'autre garde.
private method(string) sharedText(text: int) { return textAt(again(text)); }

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
    if (peek4(o) != DYING) { panic("Un objet « ${nameOfType(type)} » sert encore après son destructeur.\nSolution : dans « destructor », ne range « this » nulle part.", sharedText(peek(type + 40))); }
    return true;
}

// Un constructeur lance une erreur : l'objet n'a jamais été terminé, et son destructeur ne se lance pas. Ses champs sont relâchés, sauf
// si l'objet s'est déjà rangé ailleurs : il est alors complet.
private method abandon(o: int) {
    let count = peek4(o) - 1;
    poke4(o, count);
    if (count != 0) { return; }
    let type = peek(o + 8);
    if (isCounting()) { countObject(type, -1); }
    if (peek(type + 8) != 0) { release(callWith(peek(type + 8), o)); }
    weakRelease(o);
}

// --- Héritage ---
// La part de chaque classe, de la plus précise à la plus générale.

private method(int) dropParts(o: int) {
    var type = peek(o + 8);
    var last = 0;
    while (type != 0) {
        if (peek(type + 56) != 0) {
            release(last);
            last = callWith(peek(type + 56), o);
        }
        type = peek(type + 48);
    }
    return last;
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
        countObject(peek(o + 8), -1);
        countObject(type, 1);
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
        if (peek(type + 56) != 0) { release(callWith(peek(type + 56), o)); }
        type = peek(type + 48);
    }
    if (kept != 0) {
        become(o, kept);
        release(o);
        return;
    }
    if (isCounting()) { countObject(peek(o + 8), -1); }
    weakRelease(o);
}

private method reportLeaks(types: int) {
    flushOutput();
    var at = types;
    var isLost = false;
    while (peek(at) != 0) {
        let type = peek(at);
        let count = peek(type + 16);
        if (count != 0) { isLost = true; }
        if (count != 0) { showError("fuite mémoire : ${count} objet(s) « ${nameOfType(type)} » jamais libéré(s)\n"); }
        at += 8;
    }
    if (isLost) { explainLeaks(); }
}
