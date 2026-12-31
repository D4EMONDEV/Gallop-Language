// --- Ce qu'un programme échange avec une bibliothèque du C -------------------------------------------------------
// Chaque système charge les siennes à sa façon : voir linux/libraries.gp et windows/libraries.gp.

// extern find { ... } : « find » a renvoyé 0. `where` : l'appel de la fonction cherchée.
private method panicNotFound(finder: string, name: string, where: string) {
    panic("« ${finder} » ne trouve pas « ${name} ».\nPourquoi : elle a renvoyé 0, au lieu de l'adresse de cette fonction.", where);
}

private method(int) textFromC(at: int) { return textFromBytes(at, lengthOfC(at)); }

// `size` : le nombre d'octets, négatif s'il a un signe.
private method panicFit(v: int, size: int, what: string, where: string) {
    panic("Pour ${what}, ${v} n'entre pas dans un « ${if (size < 0) "int" else "uint"}${abs(size) * 8} ».", where);
}

// Une copie de ce tableau de nombres, chacun sur moins de 8 octets.
private method(int) narrowItems(list: int, size: int, what: string, where: string) {
    let count = peek(list + 16);
    let from = peek(list + 32);
    let bytes = abs(size);
    let to = takeItems(count, bytes);
    let top = 1 << bytes * 8 - (if (size < 0) 1 else 0);
    let low = if (size < 0) -top else 0;
    for (let i in 0..<count) {
        let v = peek(from + i * 8);
        if (v < low || v >= top) { panicFit(v, size, what, where); }
        if (bytes == 4) { poke4(to + i * 4, v); } else if (bytes == 2) { poke2(to + i * 2, v); } else { poke1(to + i, v); }
    }
    return to;
}

// Ce que la bibliothèque en a fait revient dans le tableau, qui a pu changer de taille pendant l'appel.
private method widenItems(list: int, from: int, given: int, size: int) {
    let count = min(given, peek(list + 16));
    let to = peek(list + 32);
    let bytes = abs(size);
    let rest = 64 - bytes * 8;
    for (let i in 0..<count) {
        let v = if (bytes == 4) peek4(from + i * 4) else if (bytes == 2) peek2(from + i * 2) else peek1(from + i);
        poke(to + i * 8, if (size < 0) v << rest >> rest else v);
    }
}

// Ce qui vient du C ne se recopie pas : la tâche a reçu null à la place.
private method panicLost(name: string) {
    panic("Cette tâche n'a pas reçu ce « ${name} ».\nPourquoi : ce qui vient du C reste à la tâche qui l'a créé.", siteText());
}

// De la place pour `count` valeurs, à zéro ; il y en a toujours un peu, comme le veut le C.
private method(int) takeItems(count: int, size: int) {
    let room = max(timesSize(count, size), 8);
    let at = take(room);
    fillBytes(at, 0, room);
    return at;
}
private method giveItems(at: int, count: int, size: int) { give(at, max(timesSize(count, size), 8)); }

// Une erreur ne peut pas traverser le C, qui ne saurait rien en faire.
private method stopInC() {
    reportUncaught("une fonction appelée par le C");
    exitWith(101);
}
