// --- Tableaux ---------------------------------------------------------------------------------------
// 16, la longueur ; 24, la place ; 32, l'adresse du premier élément ; 40, combien de places sont libres avant lui. `size` est toujours la
// taille d'un élément.
//
// Retirer le premier élément ne déplace pas les autres : le tableau commence une place plus loin. En remettre un devant la reprend.

private method(int) newList(type: int, count: int, size: int) {
    let list = newObject(48, type);
    poke(list + 16, count);
    poke(list + 24, count);
    poke(list + 32, if (count != 0) take(timesSize(count, size)) else 0);
    poke(list + 40, 0);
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
    if (peek(list + 32) != 0) { give(peek(list + 32) - peek(list + 40) * size, (peek(list + 24) + peek(list + 40)) * size); }
}

// De la place pour `more` éléments de plus. Double au moins ce qu'il y en a : ajouter les éléments un par un reste rapide.
private method widenList(list: int, more: int, size: int) {
    let place = peek(list + 24);
    let wanted = max(peek(list + 16) + more, max(2 * place, 4));
    if (peek(list + 40) != 0) { moveList(list, wanted, more, size); return; }
    let bytes = timesSize(wanted, size);
    poke(list + 32, if (peek(list + 32) == 0) take(bytes) else widen(peek(list + 32), place * size, peek(list + 16) * size, bytes));
    poke(list + 24, wanted);
}
// Rend la place inutile, si plus de la moitié ne sert pas.
private method trimList(list: int, size: int) {
    let length = peek(list + 16);
    if (length > peek(list + 24) >> 1) { return; }
    if (length > 0) { replaceList(list, 0, length, size); return; }
    freeList(list, size);
    poke(list + 24, 0);
    poke(list + 32, 0);
}
private method moveList(list: int, wanted: int, more: int, size: int) {
    let front = peek(list + 40);
    let length = peek(list + 16);
    if (front < length + more) { replaceList(list, front, wanted, size); return; }
    // Une file d'attente, où l'on ajoute derrière et retire devant, revient au début de sa place au lieu de grandir.
    let data = peek(list + 32) - front * size;
    copyWords(data, peek(list + 32), length * size);
    shiftList(list, data, -front);
}
// Range les éléments ailleurs, avec `front` places libres devant le premier et `room` à partir de lui.
private method replaceList(list: int, front: int, room: int, size: int) {
    let data = take(timesSize(front + room, size)) + front * size;
    copyWords(data, peek(list + 32), peek(list + 16) * size);
    freeList(list, size);
    poke(list + 24, room);
    poke(list + 32, data);
    poke(list + 40, front);
}
// Le premier élément est maintenant là, `count` places plus loin.
private method shiftList(list: int, data: int, count: int) {
    poke(list + 32, data);
    poke(list + 24, peek(list + 24) - count);
    poke(list + 40, peek(list + 40) + count);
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
    if (0 <= to && to < from && from <= peek(list + 16)) { panicBackwards("slice", from, to, peek(list + 16), "élément", where); }
    if (from < 0 || to < from || to > peek(list + 16)) { panic("« slice(${from}, ${to}) » sort du tableau, qui ${sizeText(peek(list + 16), "élément")}.", where); }
    let part = newList(type, to - from, size);
    copyWords(peek(part + 32), peek(list + 32) + from * size, (to - from) * size);
    return part;
}

private method panicInsert(at: int, length: int, where: string) {
    panic("Rien ne peut s'ajouter à la place ${at} : le tableau ${sizeText(length, "élément")}${if (length == 0) "" else ", et la dernière place libre est ${length}"}.", where);
}

// Glisse à la place `at` une copie des éléments de l'autre tableau, qui peut être le même, et renvoie leur nombre.
private method(int) insertItems(list: int, at: int, other: int, size: int, where: string) {
    let length = peek(list + 16);
    if (at < 0 || at > length) { panicInsert(at, length, where); }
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
    if (i < 0 || i > length) { panicInsert(i, length, where); }
    if (i < length >> 1) {
        // Assez de places devant : y ajouter des éléments un par un reste rapide.
        if (peek(list + 40) == 0) { replaceList(list, max(length >> 1, 4), peek(list + 24), size); }
        let data = peek(list + 32) - size;
        moveBytes(data, data + size, i * size);
        shiftList(list, data, -1);
    } else {
        if (length == peek(list + 24)) { growList(list, size); }
        let at = peek(list + 32) + i * size;
        moveBytes(at + size, at, (length - i) * size);
    }
    poke(list + 16, length + 1);
}

// Referme une place, dont l'appelant a pris la valeur.
private method closeList(list: int, i: int, size: int) {
    let data = peek(list + 32);
    let length = peek(list + 16) - 1;
    if (i < length - i) {                   // il y en a moins devant que derrière
        moveBytes(data + size, data, i * size);
        shiftList(list, data + size, 1);
    } else { moveBytes(data + i * size, data + (i + 1) * size, (length - i) * size); }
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
    for (let i in [16, 24, 32, 40]) {
        poke(old + i, peek(list + i));
        poke(list + i, 0);
    }
    release(old);
}

// Le nombre de tours d'une suite ; 0 s'il n'y en a aucun. Sans signe : il peut dépasser le plus grand des int.
private method(int) countSteps(first: int, last: int, step: int, isExclusive: bool, where: string) {
    if (step == 0) { panic("Le pas d'une suite ne peut pas être 0.\nPourquoi : elle n'avancerait jamais.", where); }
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
        if (!isBelow(b, 256)) { panic("${b} n'est pas un octet, à la place ${i} : il faut un nombre de 0 à 255.", where); }
    }
}

private method checkWidth(size: int, where: string) {
    if (size < 1 || size > 8) { panic("Un nombre occupe de 1 à 8 octets, pas ${size}.", where); }
}
private method checkRealWidth(size: int, where: string) {
    if (size != 4 && size != 8) { panic("Un « double » occupe 4 ou 8 octets, pas ${size}.", where); }
}

private method(string) plural(n: int) { return if (n > 1) "s" else ""; }
private method(string) sizeText(n: int, item: string) { return if (n == 0) "est vide" else "a ${n} ${item}${plural(n)}"; }

private method checkSpan(list: int, at: int, size: int, where: string) {
    let length = peek(list + 16);
    if (at < 0 || at > length - size) {
        panic("Un nombre de ${size} octet${plural(size)} ne tient pas à la place ${at} : le tableau ${sizeText(length, "octet")}.", where);
    }
}
private method checkFits(n: int, size: int, where: string) {
    checkWidth(size, where);
    if (size < 8 && (if (n < 0) n < -(1 << 8 * size - 1) else n >> 8 * size != 0)) { panic("${n} ne tient pas sur ${size} octet${plural(size)}.", where); }
}

private method(int) readInt(list: int, at: int, size: int, isLittle: bool, where: string) {
    checkWidth(size, where);
    checkSpan(list, at, size, where);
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
    checkFits(n, size, where);
    for (let i in 0..<size) { pushWord(list, n >> 8 * (if (isLittle) i else size - 1 - i) & 0xFF); }
}

// Le texte que forment ces octets ; null s'ils ne sont pas de l'UTF-8.
private method(int) textOfBytes(list: int, where: string) {
    let count = peek(list + 16);
    checkBytes(list, 0, count, where);
    let s = newText(count);
    for (let i in 0..<count) { poke1(s + TEXT + i, peek(peek(list + 32) + i * 8)); }
    return checkedText(s);
}
private method(int) wholeText(from: int, count: int) {
    let s = newText(count);
    copyWords(s + TEXT, from, count);
    return checkedText(s);
}
private method(int) checkedText(s: int) {
    let count = textSize(s);
    var i = 0;
    while (i < count) {
        let n = checkChar(s + TEXT + i, count - i);
        if (n == 0) { release(s); return 0; }
        i += n;
    }
    return s;
}
