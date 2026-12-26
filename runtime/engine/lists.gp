// --- Tableaux ---------------------------------------------------------------------------------------
// 16, la longueur ; 24, la place ; 32, l'adresse du premier élément. `size` est toujours la taille d'un élément.

private method(int) newList(type: int, count: int, size: int) {
    let list = newObject(40, type);
    poke(list + 16, count);
    poke(list + 24, count);
    poke(list + 32, if (count != 0) take(timesSize(count, size)) else 0);
    return list;
}

// Un tableau vide, avec de la place pour `count` éléments.
private method(int) newRoomyList(type: int, count: int, size: int) {
    let list = newList(type, count, size);
    poke(list + 16, 0);
    return list;
}

private method clearList(list: int, size: int) { fillBytes(peek(list + 32), 0, peek(list + 16) * size); }

private method freeList(list: int, size: int) {
    if (peek(list + 32) != 0) { give(peek(list + 32), peek(list + 24) * size); }
}

// De la place pour `more` éléments de plus. Double au moins ce qu'il y en a : ajouter les éléments un par un reste rapide.
private method widenList(list: int, more: int, size: int) {
    let place = peek(list + 24);
    let wanted = max(peek(list + 16) + more, max(2 * place, 4));
    let bytes = timesSize(wanted, size);
    poke(list + 32, if (peek(list + 32) == 0) take(bytes) else widen(peek(list + 32), place * size, peek(list + 16) * size, bytes));
    poke(list + 24, wanted);
}
private method growList(list: int, size: int) { widenList(list, 1, size); }

private method pushWord(list: int, value: int) {
    let length = peek(list + 16);
    if (length == peek(list + 24)) { growList(list, 8); }
    poke(peek(list + 32) + length * 8, value);
    poke(list + 16, length + 1);
}

// Recopie tous les éléments de ce tableau, et renvoie l'adresse qui suit le dernier.
private method(int) copyItems(to: int, list: int, size: int) {
    let count = peek(list + 16) * size;
    copyWords(to, peek(list + 32), count);
    return to + count;
}

private method(int) copyList(type: int, list: int, size: int) {
    let copy = newList(type, peek(list + 16), size);
    copyItems(peek(copy + 32), list, size);
    return copy;
}

private method(int) sliceList(type: int, list: int, from: int, to: int, size: int, where: string) {
    if (from < 0 || to < from || to > peek(list + 16)) { panic("slice(${from}, ${to}) hors limites (longueur ${peek(list + 16)})", where); }
    let part = newList(type, to - from, size);
    copyWords(peek(part + 32), peek(list + 32) + from * size, (to - from) * size);
    return part;
}

// Glisse à la place `at` une copie des éléments de l'autre tableau, qui peut être le même, et renvoie leur nombre.
private method(int) insertItems(list: int, at: int, other: int, size: int, where: string) {
    let length = peek(list + 16);
    if (at < 0 || at > length) { panicIndex(at, length, where); }
    let count = peek(other + 16);
    if (count == 0) { return 0; }
    if (length + count > peek(list + 24)) { widenList(list, count, size); }
    let place = peek(list + 32) + at * size;
    moveBytes(place + count * size, place, (length - at) * size);
    moveBytes(place, peek(other + 32), count * size);      // si c'est le même, ses premiers éléments sont encore là
    poke(list + 16, length + count);
    return count;
}

// Ouvre une place pour un élément, que l'appelant remplit.
private method openList(list: int, i: int, size: int, where: string) {
    let length = peek(list + 16);
    if (i < 0 || i > length) { panicIndex(i, length, where); }
    if (length == peek(list + 24)) { growList(list, size); }
    let at = peek(list + 32) + i * size;
    moveBytes(at + size, at, (length - i) * size);
    poke(list + 16, length + 1);
}

// Referme une place, dont l'appelant a pris la valeur.
private method closeList(list: int, i: int, size: int) {
    let at = peek(list + 32) + i * size;
    let length = peek(list + 16) - 1;
    copyBytes(at, at + size, (length - i) * size);
    poke(list + 16, length);
}

private method(int) flattenLists(type: int, lists: int, size: int) {
    var total = 0;
    for (let i in 0..<peek(lists + 16)) { total += peek(peek(peek(lists + 32) + i * 8) + 16); }
    let all = newList(type, total, size);
    var to = peek(all + 32);
    for (let i in 0..<peek(lists + 16)) { to = copyItems(to, peek(peek(lists + 32) + i * 8), size); }
    return all;
}

// De même pour des tableaux de `count` éléments, rangés sur place.
private method(int) flattenRows(type: int, lists: int, count: int, size: int) {
    let all = newList(type, peek(lists + 16) * count, size);
    copyWords(peek(all + 32), peek(lists + 32), peek(all + 16) * size);
    return all;
}

// Échange deux éléments.
private method swapItems(a: int, b: int, size: int) {
    var i = 0;
    while (i + 8 <= size) {
        let kept = peek(a + i);
        poke(a + i, peek(b + i));
        poke(b + i, kept);
        i += 8;
    }
    while (i < size) {
        let kept = peek1(a + i);
        poke1(a + i, peek1(b + i));
        poke1(b + i, kept);
        i++;
    }
}

private method reverseList(list: int, size: int) {
    var a = peek(list + 32);
    var b = a + (peek(list + 16) - 1) * size;
    while (a < b) {
        swapItems(a, b, size);
        a += size;
        b -= size;
    }
}

// Vide le tableau d'un coup, puis relâche ce qu'il contenait : un destructeur qui le regarde le trouve déjà vide.
private method emptyList(list: int, size: int) {
    let old = newList(peek(list + 8), 0, size);
    for (let i in [16, 24, 32]) {
        poke(old + i, peek(list + i));
        poke(list + i, 0);
    }
    release(old);
}

// Le nombre de tours d'une suite ; 0 s'il n'y en a aucun. Sans signe : il peut dépasser le plus grand des int.
private method(int) countSteps(first: int, last: int, step: int, isExclusive: bool, where: string) {
    if (step == 0) { panic("le pas d'une suite ne peut pas être 0", where); }
    if (if (step > 0) first > last else first < last) { return 0; }
    var gap = if (step > 0) last - first else first - last;
    if (isExclusive) {
        if (gap == 0) { return 0; }
        gap--;
    }
    return divideWhole(gap, if (step > 0) step else -step) + 1;
}

private method(int) steps(type: int, first: int, last: int, step: int, isExclusive: bool, where: string) {
    let count = countSteps(first, last, step, isExclusive, where);
    let list = newList(type, count, 8);
    let to = peek(list + 32);
    for (let i in 0..<count) { poke(to + i * 8, first + step * i); }
    return list;
}

// De même entre deux caractères, sans les codes qui n'en sont pas.
private method(int) letterSteps(type: int, first: int, last: int, step: int, isExclusive: bool, where: string) {
    let count = countSteps(first, last, step, isExclusive, where);
    let list = newRoomyList(type, count, 4);
    var n = 0;
    for (let i in 0..<count) {
        let c = first + step * i;
        if (c >= 0xD800 && c < 0xE000) { continue; }
        poke4(peek(list + 32) + n * 4, c);
        n++;
    }
    poke(list + 16, n);
    return list;
}

// --- Octets ---
// Un octet est un int de 0 à 255, dans un tableau ordinaire.

private method checkBytes(list: int, from: int, to: int, where: string) {
    let data = peek(list + 32);
    for (let i in from..<to) {
        let b = peek(data + i * 8);
        if (!isBelow(b, 256)) { panic("${b} n'est pas un octet (place ${i}) : il faut un nombre de 0 à 255", where); }
    }
}

private method checkWidth(size: int, where: string) {
    if (size < 1 || size > 8) { panic("un nombre occupe de 1 à 8 octets, pas ${size}", where); }
}
private method checkRealWidth(size: int, where: string) {
    if (size != 4 && size != 8) { panic("un « double » occupe 4 ou 8 octets, pas ${size}", where); }
}

private method(string) plural(n: int) { return if (n > 1) "s" else ""; }

private method(int) readInt(list: int, at: int, size: int, isLittle: bool, where: string) {
    checkWidth(size, where);
    let length = peek(list + 16);
    if (at < 0 || at > length - size) {
        panic("pas de nombre de ${size} octet${plural(size)} à la place ${at} : le tableau en a ${length}", where);
    }
    let data = peek(list + 32) + at * 8;
    var n = 0;
    var all = 0;
    for (let i in 0..<size) {
        let b = peek(data + (if (isLittle) size - 1 - i else i) * 8);
        all = all | b;
        n = n << 8 | b;
    }
    if (!isBelow(all, 256)) { checkBytes(list, at, at + size, where); }
    return n;
}

private method addWhole(list: int, n: int, size: int, isLittle: bool, where: string) {
    checkWidth(size, where);
    if (size < 8 && (if (n < 0) n < -(1 << 8 * size - 1) else n >> 8 * size != 0)) { panic("${n} ne tient pas sur ${size} octet${plural(size)}", where); }
    for (let i in 0..<size) { pushWord(list, n >> 8 * (if (isLittle) i else size - 1 - i) & 0xFF); }
}

// Le texte que forment ces octets ; null s'ils ne sont pas de l'UTF-8.
private method(int) textOfBytes(list: int, where: string) {
    let count = peek(list + 16);
    checkBytes(list, 0, count, where);
    let s = newText(count);
    for (let i in 0..<count) { poke1(s + 40 + i, peek(peek(list + 32) + i * 8)); }
    var i = 0;
    while (i < count) {
        let n = checkChar(s + 40 + i, count - i);
        if (n == 0) { release(s); return 0; }
        i += n;
    }
    return s;
}
