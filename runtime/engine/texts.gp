// --- Textes -------------------------------------------------------------------------------------
// Toujours valides en UTF-8. Longueurs et indices sont en caractères pour le programme, en octets ici : 16, les octets ; 24, les
// caractères, ou -1 s'ils n'ont pas été comptés ; 32, la dernière position lue, le caractère puis l'octet sur 32 bits chacun ; 40, le
// texte, suivi d'un octet nul.

private let ONES = 0x0101010101010101;
private let HIGHS = ONES << 7;

private method(int) newText(length: int) {
    let at = newObject(length + 41, textType());
    poke(at + 16, length);
    poke(at + 24, -1);
    poke(at + 32, 0);
    poke1(at + 40 + length, 0);
    return at;
}

private method(int) textOf(from: int, count: int) {
    let at = newText(count);
    copyWords(at + 40, from, count);
    return at;
}

// Un morceau de ce texte. Si celui-ci n'a que des caractères d'un octet, le morceau aussi : inutile de les compter un jour.
private method(int) partOf(s: int, from: int, count: int) {
    let part = textOf(s + 40 + from, count);
    if (peek(s + 24) == peek(s + 16)) { poke(part + 24, count); }
    return part;
}

private method(int) countOnes(n: int) {
    let pairs = n - (n >>> 1 & 0x5555555555555555);
    let fours = (pairs & 0x3333333333333333) + (pairs >>> 2 & 0x3333333333333333);
    return ((fours + (fours >>> 4) & 0x0F0F0F0F0F0F0F0F) * ONES) >>> 56;
}

private method(int?) firstOne(n: int) { return if (n == 0) null else lowestOne(n); }

// Compte les caractères d'un texte : tous les octets, sauf ceux qui en continuent un.
private method(int) countChars(s: int) {
    let length = peek(s + 16);
    var n = length;
    var i = 0;
    while (i + 8 <= length) {
        let block = peek(s + 40 + i);
        let inside = block >>> 7 & ~block >>> 6 & ONES;
        if (inside != 0) { n -= (inside * ONES) >>> 56; }
        i += 8;
    }
    while (i < length) {
        if (peek1(s + 40 + i) & 0xC0 == 0x80) { n--; }
        i++;
    }
    poke(s + 24, n);
    return n;
}

private method(int) lengthOf(s: int) { return if (peek(s + 24) >= 0) peek(s + 24) else countChars(s); }

private method(int) charSize(first: int) { return if (first < 0x80) 1 else if (first < 0xE0) 2 else if (first < 0xF0) 3 else 4; }

// Le caractère qui commence ici.
private method(int) readChar(at: int) {
    let c = peek1(at);
    if (c < 0x80) { return c; }
    if (c < 0xE0) { return (c & 0x1F) << 6 | peek1(at + 1) & 0x3F; }
    if (c < 0xF0) { return (c & 0x0F) << 12 | (peek1(at + 1) & 0x3F) << 6 | peek1(at + 2) & 0x3F; }
    return (c & 0x07) << 18 | (peek1(at + 1) & 0x3F) << 12 | (peek1(at + 2) & 0x3F) << 6 | peek1(at + 3) & 0x3F;
}

private method(int) sizeOfChar(c: int) { return if (c < 0x80) 1 else if (c < 0x800) 2 else if (c < 0x10000) 3 else 4; }

// Écrit ce caractère ici, et renvoie sa taille.
private method(int) writeChar(at: int, c: int) {
    if (c < 0x80) { poke1(at, c); return 1; }
    if (c < 0x800) {
        poke1(at, 0xC0 | c >> 6);
        poke1(at + 1, 0x80 | c & 63);
        return 2;
    }
    if (c < 0x10000) {
        poke1(at, 0xE0 | c >> 12);
        poke1(at + 1, 0x80 | c >> 6 & 63);
        poke1(at + 2, 0x80 | c & 63);
        return 3;
    }
    poke1(at, 0xF0 | c >> 18);
    poke1(at + 1, 0x80 | c >> 12 & 63);
    poke1(at + 2, 0x80 | c >> 6 & 63);
    poke1(at + 3, 0x80 | c & 63);
    return 4;
}

// La taille du caractère qui commence ici, 0 s'il n'est pas valide. `left` : les octets qui restent.
private method(int) checkChar(at: int, left: int) {
    let c = peek1(at);
    let n = if (c < 0x80) 1 else if (c >= 0xC2 && c < 0xE0) 2 else if (c >= 0xE0 && c < 0xF0) 3 else if (c >= 0xF0 && c < 0xF5) 4 else 0;
    if (n == 0 || n > left) { return 0; }
    for (let i in 1..<n) { if (peek1(at + i) & 0xC0 != 0x80) { return 0; } }
    let next = if (n > 1) peek1(at + 1) else 0;
    if (c == 0xE0 && next < 0xA0 || c == 0xED && next >= 0xA0 || c == 0xF0 && next < 0x90 || c == 0xF4 && next >= 0x90) { return 0; }
    return n;
}

private method(int) toChar(code: int, where: string) {
    if (code < 0 || code > 0x10FFFF || code >= 0xD800 && code < 0xE000) { panic("${code} n'est pas le numéro d'un caractère Unicode.", where); }
    return code;
}

// Le nombre de caractères que forment ces octets ; -1 si ce n'est pas de l'UTF-8.
private method(int) charsIn(from: int, count: int) {
    var chars = 0;
    var i = 0;
    while (i < count) {
        while (count - i >= 8 && peek(from + i) & 0x80 * ONES == 0) { i += 8; chars += 8; }
        if (i == count) { break; }
        let n = checkChar(from + i, count - i);
        if (n == 0) { return -1; }
        i += n;
        chars++;
    }
    return chars;
}

// N'y a-t-il ici que des caractères d'un octet, comme les lettres sans accent ?
private method(bool) isPlain(from: int, count: int) {
    if (count < 8) {
        var all = 0;
        for (let i in 0..<count) { all |= peek1(from + i); }
        return all < 0x80;
    }
    let last = count - 8;
    var i = 0;
    while (i < last) {
        if (peek(from + i) & HIGHS != 0) { return false; }
        i += 8;
    }
    return peek(from + last) & HIGHS == 0;
}

// Un texte venu de l'extérieur : un octet qui n'est pas de l'UTF-8 valide est remplacé par U+FFFD.
private method(int) textFromBytes(from: int, count: int) {
    if (!isPlain(from, count)) { return textFromAny(from, count); }
    let s = textOf(from, count);
    poke(s + 24, count);
    return s;
}
private method(int) textFromAny(from: int, count: int) {
    var size = 0;
    var chars = 0;
    var i = 0;
    while (i < count) {
        while (count - i >= 8 && peek(from + i) & 0x80 * ONES == 0) { i += 8; size += 8; chars += 8; }     // huit lettres simples
        if (i == count) { break; }
        let n = checkChar(from + i, count - i);
        size += if (n > 0) n else 3;
        i += max(n, 1);
        chars++;
    }
    let s = newText(size);
    poke(s + 24, chars);
    if (size == count) { copyWords(s + 40, from, count); return s; }       // tout est valide : chaque remplacement aurait allongé le texte
    var to = s + 40;
    i = 0;
    while (i < count) {
        let n = checkChar(from + i, count - i);
        if (n > 0) { copyWords(to, from + i, n); to += n; i += n; }
        else { to += writeChar(to, 0xFFFD); i++; }
    }
    return s;
}

private method(bool) sameBytes(a: int, b: int, count: int) {
    var i = 0;
    while (i + 8 <= count) {
        if (peek(a + i) != peek(b + i)) { return false; }
        i += 8;
    }
    while (i < count) {
        if (peek1(a + i) != peek1(b + i)) { return false; }
        i++;
    }
    return true;
}

// La place d'un texte est faite de 16 octets, une ou plusieurs fois : on peut y lire huit octets à la fois, même s'il finit avant.
private method(bool) sameText(a: int, b: int) {
    if (a == b) { return true; }
    let length = peek(a + 16);
    if (peek(b + 16) != length) { return false; }
    var i = 0;
    while (i + 8 <= length) {
        if (peek(a + 40 + i) != peek(b + 40 + i)) { return false; }
        i += 8;
    }
    return i == length || (peek(a + 40 + i) ^ peek(b + 40 + i)) << 8 * (i + 8 - length) == 0;
}

// Où commence le caractère i, avec 0 <= i <= longueur.
private method(int) placeOfChar(s: int, i: int) {
    let chars = lengthOf(s);
    if (chars == peek(s + 16)) { return i; }
    if (i == chars) { return peek(s + 16); }
    let last = peek(s + 32);
    var c = last >>> 32;
    var at = last & 0xFFFFFFFF;
    if (i < c / 2) { c = 0; at = 0; }
    while (c < i) { at += charSize(peek1(s + 40 + at)); c++; }
    while (c > i) {
        at--;
        while (peek1(s + 40 + at) & 0xC0 == 0x80) { at--; }
        c--;
    }
    if (at <= 0xFFFFFFFF) { poke(s + 32, c << 32 | at); }
    return at;
}

private method(int) charAt(s: int, i: int, where: string) {
    let chars = lengthOf(s);
    if (!isBelow(i, chars)) { panic(noPlace(i, chars, "le texte", "caractère"), where); }
    return if (chars == peek(s + 16)) peek1(s + 40 + i) else readChar(s + 40 + placeOfChar(s, i));
}

private method(int) lastCharOf(s: int, where: string) {
    var at = peek(s + 16) - 1;
    if (at < 0) { panic("Un texte vide n'a pas de dernier caractère.", where); }
    while (peek1(s + 40 + at) & 0xC0 == 0x80) { at--; }
    return readChar(s + 40 + at);
}

private method(int) substring(s: int, start: int, end: int, where: string) {
    if (start < 0 || end < start || end > lengthOf(s)) { panic("« substring(${start}, ${end}) » sort du texte, qui ${sizeText(lengthOf(s), "caractère")}.", where); }
    let from = placeOfChar(s, start);
    return partOf(s, from, placeOfChar(s, end) - from);
}

// Le même texte, avec une référence de plus.
private method(int) again(s: int) {
    if (hasTasks() && isUntouched(s)) { return s; }
    poke4(s, peek4(s) + 1);
    return s;
}

// Où se trouve x dans s à partir de l'octet `from`, ou -1.
private method(int) findBytes(s: int, x: int, from: int) {
    let size = peek(x + 16);
    if (size == 0) { return from; }
    let start = s + 40;
    let last = peek(s + 16) - size;
    let first = peek1(x + 40);
    let end = peek1(x + 39 + size);
    let firsts = first * ONES;
    let ends = end * ONES;
    var i = from;
    // Huit places à la fois : celles où se trouvent à la fois le premier et le dernier octet de x donnent un octet nul.
    while (i + 7 <= last) {
        let block = peek(start + i) ^ firsts | peek(start + i + size - 1) ^ ends;
        let found = (block - ONES) & ~block & 0x80 * ONES;
        if (found == 0) { i += 8; continue; }
        i += lowestOne(found) >> 3;
        if (size < 3 || sameBytes(start + i, x + 40, size)) { return i; }
        i++;
    }
    while (i <= last) {
        if (peek1(start + i) == first && sameBytes(start + i, x + 40, size)) { return i; }
        i++;
    }
    return -1;
}

private method(int?) placeOfText(s: int, x: int) {
    let at = findBytes(s, x, 0);
    return if (at < 0) null else charsBefore(s, at);
}

private method(int?) lastPlaceOfText(s: int, x: int) {
    let size = peek(x + 16);
    if (size == 0) { return peek(s + 24); }
    let first = peek1(x + 40);
    for (let at in peek(s + 16) - size..0 by -1) {
        if (peek1(s + 40 + at) == first && sameBytes(s + 40 + at, x + 40, size)) { return charsBefore(s, at); }
    }
    return null;
}

// Combien de caractères avant cet octet du texte ?
private method(int) charsBefore(s: int, at: int) {
    if (peek(s + 24) == peek(s + 16)) { return at; }
    var n = 0;
    for (let i in 0..<at) { if (peek1(s + 40 + i) & 0xC0 != 0x80) { n++; } }
    return n;
}

private method(bool) containsText(s: int, x: int) { return findBytes(s, x, 0) >= 0; }
private method(bool) startsWithText(s: int, x: int) { return peek(x + 16) <= peek(s + 16) && sameBytes(s + 40, x + 40, peek(x + 16)); }
private method(bool) endsWithText(s: int, x: int) {
    let more = peek(s + 16) - peek(x + 16);
    return more >= 0 && sameBytes(s + 40 + more, x + 40, peek(x + 16));
}

private method(bool) isBlank(c: int) { return c is 32 or 9 or 10 or 13; }

private method(int) trimText(s: int) {
    var from = 0;
    var to = peek(s + 16);
    while (from < to && isBlank(peek1(s + 40 + from))) { from++; }
    while (to > from && isBlank(peek1(s + 39 + to))) { to--; }
    return if (to - from < peek(s + 16)) partOf(s, from, to - from) else again(s);
}

private method(int) splitText(s: int, separator: int, type: int, where: string) {
    let size = peek(separator + 16);
    if (size == 0) { panic("« split » ne sait pas couper avec un texte vide.\nSolution : pour voir les caractères un à un, écris « for (let c in texte) ».", where); }
    let list = newList(type, 0, 8);
    var from = 0;
    if (size == 1) { from = splitAtByte(s, peek1(separator + 40), list); }
    while (true) {
        let at = findBytes(s, separator, from);
        pushWord(list, partOf(s, from, (if (at < 0) peek(s + 16) else at) - from));
        if (at < 0) { return list; }
        from = at + size;
    }
}

// Coupe à chacun de ces octets, en en regardant huit à la fois. Renvoie où commence ce qui reste à couper, à la fin du texte.
private method(int) splitAtByte(s: int, byte: int, list: int) {
    let all = byte * ONES;
    var from = 0;
    var i = 0;
    while (i + 8 <= peek(s + 16)) {
        let block = peek(s + 40 + i) ^ all;
        var found = ~((block & ~HIGHS) + ~HIGHS | block | ~HIGHS);          // un bit pour chaque octet nul, et pour aucun autre
        while (found != 0) {
            let at = i + (lowestOne(found) >> 3);
            pushWord(list, partOf(s, from, at - from));
            from = at + 1;
            found &= found - 1;
        }
        i += 8;
    }
    return from;
}

private method(int) replaceText(s: int, x: int, by: int, isFirst: bool, where: string) {
    let size = peek(x + 16);
    if (size == 0) { panic("« ${if (isFirst) "replaceFirst" else "replace"} » ne peut pas remplacer un texte vide.", where); }
    var at = findBytes(s, x, 0);
    if (at < 0) { return again(s); }
    let start = Engine.textTop;
    let more = lengthOf(by) - lengthOf(x);
    var from = 0;
    var chars = peek(s + 24);
    while (at >= 0) {
        addBytes(s + 40 + from, at - from);
        addBytes(by + 40, peek(by + 16));
        if (chars >= 0) { chars += more; }
        from = at + size;
        at = if (isFirst) -1 else findBytes(s, x, from);
    }
    addBytes(s + 40 + from, peek(s + 16) - from);
    let made = endText(start);
    poke(made + 24, chars);                 // inutile de les compter à nouveau
    return made;
}

// Complète s avec le caractère `fill` pour atteindre `width` caractères. `side` : 0, texte à gauche ; 1, au centre ; 2, à droite. Un texte
// déjà assez long reste entier.
private method(int) alignText(s: int, width: int, fill: int, side: int) {
    let extra = width - lengthOf(s);
    if (extra <= 0) { return again(s); }
    let size = sizeOfChar(fill);
    if (extra > 1 << 44) { panic(TOO_BIG, null); }
    let to = newText(peek(s + 16) + extra * size);
    let before = if (side == 0) 0 else if (side == 1) extra / 2 else extra;
    var at = to + 40;
    for (let i in 0..<before) { at += writeChar(at, fill); }
    copyWords(at, s + 40, peek(s + 16));
    at += peek(s + 16);
    for (let i in before..<extra) { at += writeChar(at, fill); }
    poke(to + 24, width);
    return to;
}

// Ajoute un texte à la fin d'un autre, dont l'appelant cède la référence. Si personne d'autre ne partage celui-ci, il est agrandi sur
// place : on ne recopie pas tout à chaque ajout. Ici, il faut une place plus grande, ou ce texte est partagé.
private method(int) appendSlowly(s: int, from: int, count: int, chars: int, isFree: bool) {
    let old = peek(s + 16);
    let total = if (peek(s + 24) >= 0 && chars >= 0) peek(s + 24) + chars else -1;
    var to = s;
    let kind = peek1(s + 4);
    let wanted = kindOf(old + count + 41);
    if (isFree && peek4(s) == 1 && (kind == wanted || !isCounting())) {
        if (kind != wanted) {
            to = widen(s, sizeOfKind(kind), old + 40, old + count + 41);
            poke4(to + 4, peek4(to + 4) - kind + wanted);
        }
        copyWords(to + 40 + old, from, count);
        poke(to + 16, old + count);
        poke1(to + 40 + old + count, 0);
    } else {
        to = newText(old + count);
        copyWords(to + 40, s + 40, old);
        copyWords(to + 40 + old, from, count);
        release(s);
    }
    poke(to + 24, total);
    return to;
}
private method(int) appendText(s: int, more: int) {
    let old = peek(s + 16);
    let count = peek(more + 16);
    if (peek4(s) != 1 || s == more || old + count + 41 > sizeOfKind(peek1(s + 4))) {
        return appendSlowly(s, more + 40, count, peek(more + 24), s != more);
    }
    copyWords(s + 40 + old, more + 40, count);
    poke(s + 16, old + count);
    poke(s + 24, if (peek(s + 24) >= 0 && peek(more + 24) >= 0) peek(s + 24) + peek(more + 24) else -1);
    poke1(s + 40 + old + count, 0);
    return s;
}
// Un texte court, connu d'avance : au plus 7 octets, tous dans `word`, qui finit donc par un zéro.
private method(int) appendShort(s: int, word: int, count: int) {
    let old = peek(s + 16);
    if (peek4(s) != 1 || old + 48 > sizeOfKind(peek1(s + 4))) {
        poke(room() + 1024, word);
        return appendSlowly(s, room() + 1024, count, count, true);
    }
    poke(s + 40 + old, word);
    poke(s + 16, old + count);
    if (peek(s + 24) >= 0) { poke(s + 24, peek(s + 24) + count); }
    return s;
}
private method(int) appendChar(s: int, c: int) {
    let old = peek(s + 16);
    // Une place est faite de 16 octets, une ou plusieurs fois : si la dernière est entamée, il y reste au moins un octet.
    if (c >= 128 || peek4(s) != 1 || (old + 41 & 15) == 0) { return appendSlowly(s, room() + 1024, writeChar(room() + 1024, c), 1, true); }
    poke1(s + 40 + old, c);
    poke1(s + 41 + old, 0);
    poke(s + 16, old + 1);
    if (peek(s + 24) >= 0) { poke(s + 24, peek(s + 24) + 1); }
    return s;
}

private method(int) joinTexts(list: int, separator: int) {
    let start = Engine.textTop;
    let count = peek(list + 16);
    for (let i in 0..<count) {
        if (i > 0) { addText(separator); }
        addText(peek(peek(list + 32) + i * 8));
    }
    return endText(start);
}

private method(int) bytesOf(s: int, type: int) {
    let count = peek(s + 16);
    let list = newList(type, count, 8);
    let to = peek(list + 32);
    for (let i in 0..<count) { poke(to + i * 8, peek1(s + 40 + i)); }
    return list;
}

private method(int) lettersOf(s: int, type: int) {
    let list = newList(type, lengthOf(s), 4);
    var to = peek(list + 32);
    var i = 0;
    while (i < peek(s + 16)) {
        poke4(to, readChar(s + 40 + i));
        i += charSize(peek1(s + 40 + i));
        to += 4;
    }
    return list;
}

// Tout le texte doit former un entier : ni espace, ni autre caractère, ni débordement.
private method(int?) parseInt(s: int) { return parseIntIn(s, 10, ""); }

private method(int?) parseIntIn(s: int, base: int, where: string) {
    if (base < 2 || base > 36) { panic("« toInt » attend une base de 2 à 36, pas ${base}.", where); }
    let length = peek(s + 16);
    let sign = if (length > 0) peek1(s + 40) else 0;
    var i = if (sign is 45 or 43) 1 else 0;
    if (i == length) { return null; }
    var n = 0;
    if (base == 10 && length <= 18) {       // trop court pour déborder
        while (i < length) {
            let d = peek1(s + 40 + i) - 48;
            if (!isBelow(d, 10)) { return null; }
            n = n * 10 + d;
            i++;
        }
        return if (sign == 45) -n else n;
    }
    // En base 2 et 16, les 64 bits d'un nombre négatif se relisent aussi : c'est ainsi que toBinary et toHex l'écrivent.
    let last = if (i == 0 && base is 2 or 16) -1 else ~(1 << 63) + (if (sign == 45) 1 else 0);
    while (i < length) {
        let c = peek1(s + 40 + i);
        let d = if (c >= 48 && c <= 57) c - 48 else if (c >= 97 && c <= 122) c - 87 else if (c >= 65 && c <= 90) c - 55 else 99;
        if (d >= base || isBelow(divideWhole(last - d, base), n)) { return null; }
        n = n * base + d;
        i++;
    }
    return if (sign == 45) -n else n;
}

// Les 64 bits de cet entier, en base 2 (un bit par chiffre) ou 16 (quatre), complétés par des 0 jusqu'à `width` chiffres.
private method(int) writeDigits(n: int, bits: int, width: int) {
    let size = max(if (n != 0) (highestOne(n) + bits) / bits else 1, width);
    if (size > 1 << 47) { panic(TOO_BIG, null); }
    let s = newText(size);
    var left = n;
    for (let i in size - 1..0 by -1) {
        let d = left & (1 << bits) - 1;
        poke1(s + 40 + i, if (d < 10) 48 + d else 87 + d);
        left = left >>> bits;
    }
    poke(s + 24, size);
    return s;
}
