// --- Trier ---------------------------------------------------------------------------------------------
// On trie des paires (critère, place d'origine), puis on range les éléments : le critère n'est calculé qu'une fois par élément. À critère
// égal, l'ordre d'origine est conservé. C'est un tri fusion, ou un tri par chiffres pour beaucoup de nombres : chaque passage les range
// selon un octet, du plus faible au plus fort, et seuls comptent ceux qui ne sont pas les mêmes partout.
// `size` est la taille d'une paire : 8 pour des nombres seuls, 16 avec leur place, 24 pour un texte, dont le début est lu d'avance.

private let RUN = 12;
private let MANY = 512;                     // à partir de là, le tri par chiffres est plus rapide

private method(int) newRanks(count: int) {
    let bytes = timesSize(max(count, 1), 16);
    let ranks = take(bytes);
    fillBytes(ranks, 0, bytes);
    return ranks;
}

// Une erreur peut interrompre le calcul des critères : `done` sont déjà rangés.
private method dropRanks(ranks: int, count: int, done: int, hasTexts: bool) {
    if (hasTexts) { for (let i in 0..<done) { release(peek(ranks + i * 16)); } }
    give(ranks, max(count, 1) * 16);
}

// L'ordre des octets en UTF-8 est aussi celui des codes Unicode.
private method(bool) isTextBefore(a: int, b: int) {
    let length = min(textSize(a), textSize(b));
    var i = 0;
    while (i + 8 <= length && peek(a + TEXT + i) == peek(b + TEXT + i)) { i += 8; }
    while (i < length) {
        let x = peek1(a + TEXT + i);
        let y = peek1(b + TEXT + i);
        if (x != y) { return x < y; }
        i++;
    }
    return textSize(a) < textSize(b);
}

private method copyRank(to: int, from: int, size: int) {
    poke(to, peek(from));
    if (size > 8) { poke(to + 8, peek(from + 8)); }
    if (size > 16) { poke(to + 16, peek(from + 16)); }
}

private method mergeRanks(a: int, count: int, size: int) {
    let kept = room() + SCRATCH;
    let end = a + count * size;
    var low = a;
    while (low < end) {                     // de petites suites d'abord, triées sur place
        let high = min(low + RUN * size, end);
        var i = low + size;
        while (i < high) {
            let first = peek(i);
            var j = i;
            while (j > low && (first < peek(j - size) || size == 24 && first == peek(j - size) && isTextBefore(peek(i + 8), peek(j - 16)))) { j -= size; }
            if (j < i) {
                copyRank(kept, i, size);
                moveBytes(j + size, j, i - j);
                copyRank(j, kept, size);
            }
            i += size;
        }
        low = high;
    }
    if (count <= RUN) { return; }
    let bytes = count * size;
    let other = take(bytes);
    var from = a;
    var to = other;
    var width = RUN * size;
    while (width < bytes) {
        var start = 0;
        while (start < bytes) {
            let middle = min(start + width, bytes);
            let stop = min(middle + width, bytes);
            mergeTwo(from, to, start, middle, stop, size);
            start = stop;
        }
        let next = from;
        from = to;
        to = next;
        width *= 2;
    }
    if (from != a) { copyWords(a, from, bytes); }
    give(other, bytes);
}

private method(bool) isRankBefore(a: int, b: int, size: int) {
    let x = peek(a);
    let y = peek(b);
    return x < y || size == 24 && x == y && isTextBefore(peek(a + 8), peek(b + 8));
}

private method mergeTwo(from: int, to: int, start: int, middle: int, stop: int, size: int) {
    var i = from + start;
    var j = from + middle;
    var k = to + start;
    let left = from + middle;
    let right = from + stop;
    if (j < right && isRankBefore(j, j - size, size)) {
        if (size == 24) {
            while (i < left && j < right) {
                if (isRankBefore(j, i, size)) { copyRank(k, j, size); j += size; } else { copyRank(k, i, size); i += size; }
                k += size;
            }
        } else {
            while (i < left && j < right) {
                let x = peek(i);
                let y = peek(j);
                if (y < x) {
                    poke(k, y);
                    if (size > 8) { poke(k + 8, peek(j + 8)); }
                    j += size;
                } else {
                    poke(k, x);
                    if (size > 8) { poke(k + 8, peek(i + 8)); }
                    i += size;
                }
                k += size;
            }
        }
    }
    copyWords(k, i, left - i);
    copyWords(k + (left - i), j, right - j);
}

// Des nombres, seuls ou avec leur place.
private method sortNumbers(a: int, count: int, size: int) {
    if (count < MANY) { mergeRanks(a, count, size); return; }
    let sign = 1 << 63;
    let end = a + count * size;
    var all = -1;
    var any = 0;
    var last = sign;
    var isSorted = true;
    var at = a;
    while (at < end) {
        let x = peek(at);
        all = all & x;
        any = any | x;
        if (x < last) { isSorted = false; }
        last = x;
        at += size;
    }
    if (isSorted) { return; }
    let other = take(count * size);
    let places = take(2048);
    var from = a;
    var to = other;
    for (let shift in 0..56 by 8) {
        if (((all ^ any) >>> shift & 255) == 0) { continue; }
        let flip = if (shift == 56) 128 else 0;             // les négatifs passent avant
        let stop = from + count * size;
        fillBytes(places, 0, 2048);
        at = from;
        while (at < stop) {
            let place = places + (peek(at) >>> shift & 255 ^ flip) * 8;
            poke(place, peek(place) + size);
            at += size;
        }
        var start = to;
        for (let d in 0..255) {
            let bytes = peek(places + d * 8);
            poke(places + d * 8, start);
            start += bytes;
        }
        at = from;
        while (at < stop) {
            let x = peek(at);
            let place = places + (x >>> shift & 255 ^ flip) * 8;
            let next = peek(place);
            poke(next, x);
            if (size > 8) { poke(next + 8, peek(at + 8)); }
            poke(place, next + size);
            at += size;
        }
        let next = from;
        from = to;
        to = next;
    }
    if (from != a) { copyWords(a, from, count * size); }
    give(other, count * size);
    give(places, 2048);
}

// `isDown` : du plus grand au plus petit. ~x range les nombres à l'envers, et ceux qui sont égaux gardent leur ordre d'origine.
private method sortInts(list: int, isDown: bool) {
    sortNumbers(peek(list + 32), peek(list + 16), 8);
    if (isDown) { reverseList(list, 8); }
}
private method sortByWhole(ranks: int, count: int, isDown: bool) {
    if (isDown) { for (let i in 0..<count) { poke(ranks + i * 16, ~peek(ranks + i * 16)); } }
    sortNumbers(ranks, count, 16);
}
private method sortByChars(ranks: int, count: int, isDown: bool) { sortByWhole(ranks, count, isDown); }

// Un nombre à virgule garde sa place parmi les autres si l'on compare ses bits, une fois ceux des négatifs retournés. nan passe toujours en
// dernier.
private method(int) orderOf(x: double, isDown: bool) {
    if (x != x) { return ~(1 << 63); }
    let bits = bitsOf(x);
    let order = if (bits < 0) (1 << 63) - bits else bits;       // -0.0 devient 0, comme 0.0
    return if (isDown) ~order else order;
}
private method sortByDoubles(ranks: int, count: int, isDown: bool) {
    for (let i in 0..<count) { poke(ranks + i * 16, orderOf(realOf(peek(ranks + i * 16)), isDown)); }
    sortNumbers(ranks, count, 16);
}
private method sortByFloats(ranks: int, count: int, isDown: bool) {
    for (let i in 0..<count) { poke(ranks + i * 16, orderOf(shortRealOf(peek4(ranks + i * 16)), isDown)); }
    sortNumbers(ranks, count, 16);
}

// À l'envers, les textes sont pris du dernier au premier, triés, puis rendus de même : ceux qui sont égaux gardent leur ordre d'origine.
private method sortByTexts(ranks: int, count: int, isDown: bool) {
    if (count < 2) { return; }
    let first = if (isDown) ranks + (count - 1) * 16 else ranks;
    let step = if (isDown) -16 else 16;
    let triples = take(count * 24);
    for (let i in 0..<count) {
        let s = peek(first + i * step);
        var start = 0;
        for (let k in 0..7) { start = start << 8 | (if (k < textSize(s)) peek1(s + TEXT + k) else 0); }
        poke(triples + i * 24, start ^ 1 << 63);
        poke(triples + i * 24 + 8, s);
        poke(triples + i * 24 + 16, peek(first + i * step + 8));
    }
    mergeRanks(triples, count, 24);
    for (let i in 0..<count) {
        poke(first + i * step, peek(triples + i * 24 + 8));
        poke(first + i * step + 8, peek(triples + i * 24 + 16));
    }
    give(triples, count * 24);
}

private method(int) ranksOf(list: int, size: int) {
    let ranks = newRanks(peek(list + 16));
    for (let i in 0..<peek(list + 16)) {
        let at = peek(list + 32) + i * size;
        poke(ranks + i * 16, if (size == 8) peek(at) else peek4(at));
        poke(ranks + i * 16 + 8, i);
    }
    return ranks;
}
private method finishSort(list: int, ranks: int, size: int) {
    arrange(list, ranks, peek(list + 16), size, "");
    dropRanks(ranks, peek(list + 16), 0, false);
}
private method sortChars(list: int, size: int, isDown: bool) {
    let ranks = ranksOf(list, size);
    sortByChars(ranks, peek(list + 16), isDown);
    finishSort(list, ranks, size);
}
private method sortDoubles(list: int, size: int, isDown: bool) {
    let ranks = ranksOf(list, size);
    sortByDoubles(ranks, peek(list + 16), isDown);
    finishSort(list, ranks, size);
}
private method sortFloats(list: int, size: int, isDown: bool) {
    let ranks = ranksOf(list, size);
    sortByFloats(ranks, peek(list + 16), isDown);
    finishSort(list, ranks, size);
}
private method sortTexts(list: int, size: int, isDown: bool) {
    let ranks = ranksOf(list, size);
    sortByTexts(ranks, peek(list + 16), isDown);
    finishSort(list, ranks, size);
}

// Range les éléments selon les paires triées. Sur place : le tableau peut être de taille fixe.
private method arrange(list: int, ranks: int, count: int, size: int, where: string) {
    if (peek(list + 16) != count) { panic("Le critère de tri a modifié le tableau.\nPourquoi : ses éléments sont en train de changer de place.\nSolution : change-le avant ou après le tri.", where); }
    if (count < 2) { return; }
    let sorted = take(count * size);
    let data = peek(list + 32);
    for (let i in 0..<count) { copyWords(sorted + i * size, data + peek(ranks + i * 16 + 8) * size, size); }
    copyWords(data, sorted, count * size);
    give(sorted, count * size);
}
