// --- Les objets jamais libérés -------------------------------------------------------------------------
// Avec --leak-check, chaque objet est précédé de quelques notes, et tous ceux qui existent se suivent. À la fin du programme, ceux qui restent
// sont perdus : presque toujours, ils se retiennent en rond. On cherche ces ronds, et l'on dit par quels champs ils passent.
//
// Pour cela, la description de chaque type donne une fonction, écrite par compiler/m_leaks.gp, qui appelle « noteHeld » pour chaque objet que
// retient celui qu'on lui donne. Rien n'est récursif : une longue liste chaînée ne remplit pas la pile.

private let OBJECT_NOTES = 64;
// Où sont ces notes, avant l'objet.
private let PREVIOUS = 8;                     // celui qui le précède, et celui qui le suit
private let FOLLOWING = 16;
private let HOLDER_COUNT = 24;                   // combien de références vers lui viennent d'objets perdus
private let HELD_BY = 32;                    // l'un de ceux qui le retiennent, par où, et si cela pourrait être « weak »
private let HELD_THROUGH = 40;
private let CAN_WEAKEN = 48;
private let VISITED = 56;                     // le dernier parcours qui soit passé par lui

private let KINDS_KNOWN = 64;               // combien de ronds différents on compte, et combien on en montre
private let KINDS_SHOWN = 6;
private let STEPS_SHOWN = 8;                // et combien d'étapes de chacun

private enum LeakVisit { Count, Forget, Note, Search }

private class Lost {
    static var visit: LeakVisit = LeakVisit.Count;
    static var holder: int = 0;             // celui dont on parcourt les références
    static var waiting: int = 0;            // des objets à parcourir ; il y a de la place pour trois mots par objet perdu
    static var length: int = 0;
    static var round: int = 0;
    static var target: int = 0;             // celui dont part la recherche, et l'on y revient par :
    static var last: int = 0;
    static var lastThrough: int = 0;
    static var lastCanWeaken: int = 0;
}

private method(int) newNoted(kind: int) {
    let at = takeKind(kindOf(sizeOfKind(kind) + OBJECT_NOTES)) + OBJECT_NOTES;
    fillBytes(at - OBJECT_NOTES, 0, OBJECT_NOTES);
    if (hasTasks()) { lock(MEMORY); }
    let next = Shared.objects;
    poke(at - FOLLOWING, next);
    if (next != 0) { poke(next - PREVIOUS, at); }
    Shared.objects = at;
    if (hasTasks()) { unlock(MEMORY); }
    return at;
}

private method giveNoted(o: int, kind: int) {
    if (hasTasks()) { lock(MEMORY); }
    let before = peek(o - PREVIOUS);
    let after = peek(o - FOLLOWING);
    if (before != 0) { poke(before - FOLLOWING, after); } else { Shared.objects = after; }
    if (after != 0) { poke(after - PREVIOUS, before); }
    if (hasTasks()) { unlock(MEMORY); }
    giveKind(o - OBJECT_NOTES, kindOf(sizeOfKind(kind) + OBJECT_NOTES));
}

// Un objet disparu garde sa place tant qu'une référence faible le désigne.
private method(bool) isAlive(o: int) {
    let count = peek4(o);
    return count != 0 && count >>> 28 != 7;
}

private method explore(o: int) {
    let code = peek(peek(o + 8) + 120);
    Lost.holder = o;
    if (code != 0) { callWith(code, o); }
}
private method exploreAll(visit: LeakVisit) {
    Lost.visit = visit;
    var o = Shared.objects;
    while (o != 0) {
        if (isAlive(o) && (visit is Count or Forget || peek(o - HOLDER_COUNT) > 0)) { explore(o); }
        o = peek(o - FOLLOWING);
    }
}

// L'objet que l'on parcourt retient celui-ci. Ce qui fait partie de l'exécutable n'est pas compté.
private method noteHeld(o: int, through: int, canWeaken: int) {
    if (o == 0 || (peek4(o + 4) & 255) == 0) { return; }
    match (Lost.visit) {
        Count => poke(o - HOLDER_COUNT, peek(o - HOLDER_COUNT) + 1);
        Forget => {
            poke(o - HOLDER_COUNT, peek(o - HOLDER_COUNT) - 1);
            if (peek(o - HOLDER_COUNT) == 0) { visitLater(o); }
        }
        Note => noteHolder(o, through, canWeaken);
        Search => {
            if (o == Lost.target && Lost.last == 0) {
                Lost.last = Lost.holder;
                Lost.lastThrough = through;
                Lost.lastCanWeaken = canWeaken;
            }
            if (peek(o - VISITED) == Lost.round) { return; }
            poke(o - VISITED, Lost.round);
            noteHolder(o, through, canWeaken);
            visitLater(o);
        }
    }
}
private method noteHolder(o: int, through: int, canWeaken: int) {
    poke(o - HELD_BY, Lost.holder);
    poke(o - HELD_THROUGH, through);
    poke(o - CAN_WEAKEN, canWeaken);
}
private method visitLater(o: int) {
    poke(Lost.waiting + Lost.length * 8, o);
    Lost.length++;
}

private method explainLeaks() {
    var count = 0;
    var o = Shared.objects;
    while (o != 0) { count++; o = peek(o - FOLLOWING); }
    if (count == 0) { return; }
    let room = count * 24;
    Lost.waiting = take(room);
    exploreAll(LeakVisit.Count);
    // On oublie ceux que rien ne retient, puis ceux qu'ils étaient seuls à retenir, et ainsi de suite. Chacun de ceux qui restent est retenu
    // par un autre qui reste : en remontant de l'un à l'autre, on finit donc par tourner en rond.
    o = Shared.objects;
    while (o != 0) {
        if (isAlive(o) && peek(o - HOLDER_COUNT) == 0) { visitLater(o); }
        o = peek(o - FOLLOWING);
    }
    let alone = Lost.length;
    Lost.visit = LeakVisit.Forget;
    while (Lost.length > 0) {
        Lost.length--;
        explore(peek(Lost.waiting + Lost.length * 8));
    }
    exploreAll(LeakVisit.Note);
    if (alone > 0) { showError("  aucun autre objet perdu ne retient ${alone} d'entre eux : un canal ou une bibliothèque les garde peut-être\n"); }
    showCircles();
    give(Lost.waiting, room);
}

private class Circle { let text: string; let advice: string; var times: int; }

private method showCircles() {
    let starts = [0; KINDS_KNOWN];          // un objet de chaque rond différent, ce qui le distingue des autres, et combien se ressemblent
    let marks = [0; KINDS_KNOWN];
    let times = [0; KINDS_KNOWN];
    var kinds = 0;
    var others = 0;
    var o = Shared.objects;
    while (o != 0) {
        if (isAlive(o) && peek(o - VISITED) == 0 && peek(o - HELD_BY) != 0) {
            Lost.round++;
            var at = o;
            while (peek(at - VISITED) == 0) { poke(at - VISITED, Lost.round); at = peek(at - HELD_BY); }
            if (peek(at - VISITED) == Lost.round) {
                let mark = markOf(at);
                var i = 0;
                while (i < kinds && marks[i] != mark) { i++; }
                if (i < kinds) { times[i]++; }
                else if (kinds < KINDS_KNOWN) { starts[i] = at; marks[i] = mark; times[i] = 1; kinds++; }
                else { others++; }
            }
        }
        o = peek(o - FOLLOWING);
    }
    if (kinds == 0) { return; }
    let circles: Circle[] = [];
    for (let i in 0..<kinds) {
        searchCircle(starts[i]);
        let found = writeCircle(times[i]);
        let same = circles.find(c => c.text == found.text);
        if (same != null) { same.times += found.times; } else { circles.push(found); }
    }
    circles.sortDownBy(c => c.times);
    while (circles.length > KINDS_SHOWN) { others += circles.pop().times; }
    showError("  ils se retiennent en rond :\n");
    for (let c in circles) { showError("    ${c.text}${if (c.times > 1) " (${c.times} fois)" else ""}\n      ${c.advice}\n"); }
    if (others > 0) { showError("    et ${others} fois autrement\n"); }
}

// Un nombre qui dépend des champs par où passe ce rond, mais ni de l'objet dont on part, ni du nombre de tours.
private method(int) markOf(start: int) {
    var least = LOW_BITS;
    var most = ~LOW_BITS;
    var o = start;
    while (true) {
        let from = peek(o - HELD_BY);
        let step = (peek(from + 8) * SCATTER ^ peek(o - HELD_THROUGH)) * SCATTER;
        least = min(least, step);
        most = max(most, step);
        o = from;
        if (o == start) { break; }
    }
    return least * SCATTER ^ most;
}

// Le plus court des ronds qui passent par cet objet. Ses étapes sont rangées dans « waiting », de la dernière à la première : qui retient, par
// où, et si cela pourrait être « weak ».
private method searchCircle(start: int) {
    Lost.visit = LeakVisit.Search;
    Lost.round++;
    Lost.target = start;
    Lost.last = 0;
    Lost.length = 0;
    visitLater(start);
    var next = 0;
    while (Lost.last == 0) {
        explore(peek(Lost.waiting + next * 8));
        next++;
    }
    Lost.length = 0;
    addStep(Lost.last, Lost.lastThrough, Lost.lastCanWeaken);
    var o = Lost.last;
    while (o != start) {
        let from = peek(o - HELD_BY);
        addStep(from, peek(o - HELD_THROUGH), peek(o - CAN_WEAKEN));
        o = from;
    }
}
private method addStep(o: int, through: int, canWeaken: int) {
    visitLater(o);
    visitLater(through);
    visitLater(canWeaken);
}

private method(int) stepAt(i: int) { return Lost.waiting + Lost.length * 8 - 24 * (i + 1); }
private method(bool) isSameStep(a: int, b: int) { return peek(peek(a) + 8) == peek(peek(b) + 8) && peek(a + 8) == peek(b + 8); }
private method(string) nameOfStep(i: int) { return nameOfType(peek(peek(stepAt(i)) + 8)) + sharedText(peek(stepAt(i) + 8)); }
// Un tableau ou un dictionnaire se lit dans le nom du champ où il est rangé : Dossier.enfants[...]
private method(bool) isContent(i: int) { return peek1(peek(stepAt(i) + 8) + TEXT) == 91; }
// Un champ d'une classe : ni une donnée d'enum, ni ce que garde une fonction.
private method(bool) isField(i: int) { return peek1(peek(stepAt(i) + 8) + TEXT) == 46 && peek(peek(peek(stepAt(i)) + 8) + 24) != 0; }

// L'ordre lui-même ne compte pas, pourvu que le même rond commence toujours au même endroit.
private method(bool) isBefore(a: string, b: string) {
    var i = TEXT;       // un texte finit par un octet nul
    while (peek1(addressOf(a) + i) == peek1(addressOf(b) + i) && peek1(addressOf(a) + i) != 0) { i++; }
    return peek1(addressOf(a) + i) < peek1(addressOf(b) + i);
}

private method(bool) isTurn(turn: int, count: int) {
    for (let i in turn..<count) { if (!isSameStep(stepAt(i), stepAt(i - turn))) { return false; } }
    return true;
}

private method(Circle) writeCircle(times: int) {
    let count = Lost.length / 3;
    // Des objets semblables se suivent souvent : un tour suffit.
    var turn = 1;
    while (count % turn != 0 || !isTurn(turn, count)) { turn++; }
    var first = 0;
    for (let i in 0..<turn) {
        if (isField(i) && (!isField(first) || isBefore(nameOfStep(i), nameOfStep(first)))) { first = i; }
        else if (isContent(first) && !isContent(i)) { first = i; }
    }
    var text = "";
    var path = "";
    let weaker: string[] = [];
    var hasFunction = false;
    var shown = 0;
    for (let i in 0..<turn) {
        let at = (first + i) % turn;
        let name = nameOfStep(at);
        let how = peek(stepAt(at) + 16);
        path = if (isContent(at)) path + sharedText(peek(stepAt(at) + 8)) else name;
        if (how == 1 && !weaker.contains(path)) { weaker.push(path); }
        if (how == 2) { hasFunction = true; }
        if (shown == STEPS_SHOWN) { text += " → …"; }
        shown++;
        if (shown > STEPS_SHOWN) { continue; }
        text += if (isContent(at) && i > 0) sharedText(peek(stepAt(at) + 8)) else if (i == 0) name else " → " + name;
    }
    var size = 0;
    for (let i in 0..<count) { if (!isContent(i)) { size++; } }
    text += if (size == 1) " → lui-même" else " → " + nameOfType(peek(peek(stepAt(first)) + 8));
    if (count > turn) { text += ", et ainsi de suite"; }
    let advice = if (weaker.length > 0) "« weak var » pour ${weaker.slice(0, min(3, weaker.length)).join(" ou ")} l'éviterait"
        else if (hasFunction) "une variable « weak » dans la fonction l'éviterait"
        else "vider l'un d'eux avant la fin l'éviterait";
    return Circle { text: text, advice: advice, times: times };
}
