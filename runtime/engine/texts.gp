// --- Textes -------------------------------------------------------------------------------------
// Toujours valides en UTF-8. Longueurs et indices sont en caractères pour le programme, en octets ici : 16, les octets ; 20, les
// caractères, ou 0 s'ils n'ont pas été comptés ; 24, le texte, suivi d'un octet nul. Chacun de ces deux nombres prend quatre octets : un programme
// a souvent beaucoup de petits textes, et rarement un seul de quatre milliards d'octets.

private let ONES = 0x0101010101010101;
private let HIGHS = ONES << 7;
private let TEXT = 24;
private let MOST_BYTES = 0xFFFFFF00;
private let ONE_PLAIN = 0x100000001;        // un octet, et un caractère

private method(int) newText(length: int) {
    if (length > MOST_BYTES) { panic("Un texte ne peut pas dépasser 4 Go.\nSolution : garde-le en plusieurs morceaux. Un fichier se lit ligne par ligne, avec « for (let ligne in readLines(chemin)!) ».", null); }
    let at = newObject(length + TEXT + 1, textType());
    poke(at + 16, length);
    poke1(at + TEXT + length, 0);
    return at;
}

private method(int) textSize(s: int) { return peek4(s + 16); }
private method(bool) isPlainText(s: int) { return peek4(s + 16) == peek4(s + 20); }     // on sait déjà qu'il n'a que des caractères d'un octet

private method(int) textOf(from: int, count: int) {
    let at = newText(count);
    copyWords(at + TEXT, from, count);
    return at;
}

// Un morceau de ce texte. Si celui-ci n'a que des caractères d'un octet, le morceau aussi : inutile de les compter un jour.
private method(int) partOf(s: int, from: int, count: int) {
    let part = textOf(s + TEXT + from, count);
    if (isPlainText(s)) { poke(part + 16, count * ONE_PLAIN); }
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
    let length = textSize(s);
    var n = length;
    var i = 0;
    while (i + 8 <= length) {
        let block = peek(s + TEXT + i);
        let inside = block >>> 7 & ~block >>> 6 & ONES;
        if (inside != 0) { n -= (inside * ONES) >>> 56; }
        i += 8;
    }
    while (i < length) {
        if (peek1(s + TEXT + i) & 0xC0 == 0x80) { n--; }
        i++;
    }
    poke4(s + 20, n);
    return n;
}

private method(int) lengthOf(s: int) { return if (peek4(s + 20) != 0) peek4(s + 20) else countChars(s); }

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
    poke(s + 16, count * ONE_PLAIN);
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
    poke(s + 16, chars << 32 | size);
    if (size == count) { copyWords(s + TEXT, from, count); return s; }       // tout est valide : chaque remplacement aurait allongé le texte
    var to = s + TEXT;
    i = 0;
    while (i < count) {
        let n = checkChar(from + i, count - i);
        if (n > 0) { copyWords(to, from + i, n); to += n; i += n; }
        else { to += writeChar(to, 0xFFFD); i++; }
    }
    return s;
}

// Il y a toujours au moins 8 octets que l'on peut lire avant `a` et `b`, comme le début d'un texte : les derniers se comparent donc d'un coup, avec
// quelques-uns de ceux qui les précèdent, que l'on écarte ensuite.
private method(bool) sameBytes(a: int, b: int, count: int) {
    var i = 0;
    while (i + 8 <= count) {
        if (peek(a + i) != peek(b + i)) { return false; }
        i += 8;
    }
    return i == count || (peek(a + count - 8) ^ peek(b + count - 8)) >>> 8 * (8 - (count - i)) == 0;
}

// La place d'un texte est faite de 16 octets, une ou plusieurs fois : on peut y lire huit octets à la fois, même s'il finit avant.
private method(bool) sameText(a: int, b: int) {
    if (a == b) { return true; }
    let length = textSize(a);
    if (textSize(b) != length) { return false; }
    var i = 0;
    while (i + 8 <= length) {
        if (peek(a + TEXT + i) != peek(b + TEXT + i)) { return false; }
        i += 8;
    }
    return i == length || (peek(a + TEXT + i) ^ peek(b + TEXT + i)) << 8 * (i + 8 - length) == 0;
}
private method(bool) startsWithText(s: int, x: int) {
    let length = textSize(x);
    if (textSize(s) < length) { return false; }
    var i = 0;
    while (i + 8 <= length) {
        if (peek(s + TEXT + i) != peek(x + TEXT + i)) { return false; }
        i += 8;
    }
    return i == length || (peek(s + TEXT + i) ^ peek(x + TEXT + i)) << 8 * (i + 8 - length) == 0;
}

// Où commence le caractère i, avec 0 <= i <= longueur. Dans un texte qui a des accents, il faut les compter depuis un endroit connu : le début, ou le
// dernier où l'on a cherché.
private method(int) placeOfChar(s: int, i: int) {
    let chars = lengthOf(s);
    if (chars == textSize(s)) { return i; }
    if (i == chars) { return textSize(s); }
    var c = 0;
    var at = 0;
    let mark = if (i < 8) 0 else placeMark(s);
    if (mark != 0 && i >= peek4(mark + 12) / 2) { c = peek4(mark + 12); at = peek4(mark + 8); }
    while (c < i) { at += charSize(peek1(s + TEXT + at)); c++; }
    while (c > i) {
        at--;
        while (peek1(s + TEXT + at) & 0xC0 == 0x80) { at--; }
        c--;
    }
    if (mark != 0) { poke(mark + 8, i << 32 | at); }
    return at;
}

// Chaque fil retient cet endroit pour les derniers textes où il a cherché : l'adresse du texte, l'octet et le caractère, puis l'ordre dans lequel ils
// ont servi. Un texte marqué a une référence faible de plus, ce qui n'arrive à aucun autre : il perd sa marque avant de disparaître ou de
// changer de fil.
private let MARKS = 3400;                   // dans room()
private let MARK_SIZE = 32;
private let LAST_MARK = 7 * MARK_SIZE;

private method(int) placeMark(s: int) {
    let first = room() + MARKS;
    var found = first + Engine.mark;
    if (peek(found) == s) { return found; }
    for (let at in first..first + LAST_MARK by MARK_SIZE) {
        if (peek(at) == s) { found = at; break; }
        if (peek(at + 16) < peek(found + 16)) { found = at; }           // celle qui n'a pas servi depuis le plus longtemps
    }
    if (peek(found) != s) {
        dropMark(found);
        poke(found, s);
        poke(found + 8, 0);
        if (!hasTasks() || !isUntouched(s)) { poke4(s + 4, peek4(s + 4) + ONE_WEAK); }
    }
    Engine.marks++;
    poke(found + 16, Engine.marks);
    Engine.mark = found - first;
    return found;
}

private method dropMark(at: int) {
    let s = peek(at);
    if (s != 0 && (!hasTasks() || !isUntouched(s))) { poke4(s + 4, peek4(s + 4) - ONE_WEAK); }
    poke(at, 0);
    poke(at + 16, 0);
}

private method dropMarks() {
    if (Engine.marks == 0) { return; }
    for (let i in 0..LAST_MARK by MARK_SIZE) { dropMark(room() + MARKS + i); }
}

// Ce texte est maintenant à cette adresse, ou nulle part si elle vaut 0.
private method moveMark(s: int, to: int) {
    for (let i in 0..LAST_MARK by MARK_SIZE) {
        let at = room() + MARKS + i;
        if (peek(at) == s) { poke(at, to); if (to == 0) { poke(at + 16, 0); } }
    }
}

private method(int) charAt(s: int, i: int, where: string) {
    let chars = lengthOf(s);
    if (!isBelow(i, chars)) { panic(noPlace(i, chars, "le texte", "caractère"), where); }
    return if (chars == textSize(s)) peek1(s + TEXT + i) else readChar(s + TEXT + placeOfChar(s, i));
}

private method(int) lastCharOf(s: int, where: string) {
    var at = textSize(s) - 1;
    if (at < 0) { panic("Un texte vide n'a pas de dernier caractère.", where); }
    while (peek1(s + TEXT + at) & 0xC0 == 0x80) { at--; }
    return readChar(s + TEXT + at);
}

// « slice(12, 5) » et « substring(12, 5) » : les deux nombres sont bons, mais pas dans ce sens. Souvent, 5 devait dire combien.
private method panicBackwards(name: string, from: int, to: int, length: int, one: string, where: string) {
    let advice = if (to > 0 && to <= length - from) "pour ${to} ${one}${plural(to)} à partir de ${from}, écris « ${name}(${from}, ${from + to}) »." else "donne le début, puis la fin.";
    panic("« ${name}(${from}, ${to}) » finit avant de commencer.\nPourquoi : le second nombre est la place où s'arrêter, et non combien de ${one}s prendre.\nSolution : ${advice}", where);
}

private method(int) substring(s: int, start: int, end: int, where: string) {
    if (0 <= end && end < start && start <= lengthOf(s)) { panicBackwards("substring", start, end, lengthOf(s), "caractère", where); }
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

// Où commencent les seize octets que l'on regarde, plus le rang du premier trouvé. Un processeur ARM64 donne quatre bits à chacun.
private method(int) foundAt(at: int, found: int) { return at + (lowestOne(found) >> (if (onArm()) 2 else 0)); }

// Où se trouve x dans s à partir de l'octet `from`, ou -1.
private method(int) findBytes(s: int, x: int, from: int) {
    let size = textSize(x);
    if (size == 0) { return from; }
    let start = s + TEXT; let tail = start + size - 1;
    let last = textSize(s) - size;
    let firsts = pairOf(peek1(x + TEXT) * ONES); let ends = pairOf(peek1(x + TEXT - 1 + size) * ONES);
    var i = from;
    // Seize places à la fois : celles où se trouvent à la fois le premier et le dernier octet de x. Et d'abord trente-deux, tant qu'il n'y en a aucune.
    while (i <= last) {
        while (i + 31 <= last && foundBits(pairOr(pairAnd(pairSame(pairAt(start + i), firsts), pairSame(pairAt(tail + i), ends)),
            pairAnd(pairSame(pairAt(start + i + 16), firsts), pairSame(pairAt(tail + i + 16), ends)))) == 0) { i += 32; }
        // Les dernières places se regardent avec quelques-unes de celles qui les précèdent, peut-être même avant le texte : on les écarte.
        let at = if (i + 15 <= last) i else last - 15;
        let less = i - at << (if (onArm()) 2 else 0);
        var found = foundBits(pairAnd(pairSame(pairAt(start + at), firsts), pairSame(pairAt(tail + at), ends))) >>> less << less;
        while (found != 0) {
            let here = foundAt(at, found);
            if (size < 3 || sameBytes(start + here, x + TEXT, size)) { return here; }
            found &= found - 1;
        }
        i = at + 16;
    }
    return -1;
}

private method(int?) placeOfText(s: int, x: int) {
    let at = findBytes(s, x, 0);
    return if (at < 0) null else charsBefore(s, at);
}

private method(int?) lastPlaceOfText(s: int, x: int) {
    let size = textSize(x);
    if (size == 0) { return lengthOf(s); }
    let first = peek1(x + TEXT);
    for (let at in textSize(s) - size..0 by -1) {
        if (peek1(s + TEXT + at) == first && sameBytes(s + TEXT + at, x + TEXT, size)) { return charsBefore(s, at); }
    }
    return null;
}

// Combien de caractères avant cet octet du texte ?
private method(int) charsBefore(s: int, at: int) {
    if (isPlainText(s)) { return at; }
    var n = 0;
    for (let i in 0..<at) { if (peek1(s + TEXT + i) & 0xC0 != 0x80) { n++; } }
    return n;
}

private method(bool) containsText(s: int, x: int) { return findBytes(s, x, 0) >= 0; }
private method(bool) endsWithText(s: int, x: int) {
    let more = textSize(s) - textSize(x);
    return more >= 0 && sameBytes(s + TEXT + more, x + TEXT, textSize(x));
}

private method(bool) isBlank(c: int) { return c is 32 or 9 or 10 or 13; }

private method(int) trimText(s: int) {
    var from = 0;
    var to = textSize(s);
    while (from < to && isBlank(peek1(s + TEXT + from))) { from++; }
    while (to > from && isBlank(peek1(s + TEXT - 1 + to))) { to--; }
    return if (to - from < textSize(s)) partOf(s, from, to - from) else again(s);
}

private method(int) splitText(s: int, separator: int, type: int, where: string) {
    let size = textSize(separator);
    if (size == 0) { panic("« split » ne sait pas couper avec un texte vide.\nSolution : pour voir les caractères un à un, écris « for (let c in texte) ».", where); }
    let list = newList(type, 0, 8);
    var from = 0;
    if (size == 1) { from = splitAtByte(s, peek1(separator + TEXT), list); }
    while (true) {
        let at = findBytes(s, separator, from);
        pushWord(list, partOf(s, from, (if (at < 0) textSize(s) else at) - from));
        if (at < 0) { return list; }
        from = at + size;
    }
}

// Coupe à chacun de ces octets, en en regardant seize à la fois. Renvoie où commence ce qui reste à couper, à la fin du texte.
private method(int) splitAtByte(s: int, byte: int, list: int) {
    let all = byte * ONES;
    var from = 0;
    var i = 0;
    while (i + 16 <= textSize(s)) {
        var found = foundBits(pairSame(pairAt(s + TEXT + i), pairOf(all)));
        while (found != 0) {
            let at = foundAt(i, found);
            pushWord(list, partOf(s, from, at - from));
            from = at + 1;
            found &= found - 1;
        }
        i += 16;
    }
    return from;
}

private method(int) replaceText(s: int, x: int, by: int, isFirst: bool, where: string) {
    let size = textSize(x);
    if (size == 0) { panic("« ${if (isFirst) "replaceFirst" else "replace"} » ne peut pas remplacer un texte vide.", where); }
    var at = findBytes(s, x, 0);
    if (at < 0) { return again(s); }
    let start = Engine.textTop;
    let more = lengthOf(by) - lengthOf(x);
    var from = 0;
    var chars = peek4(s + 20);
    let isCounted = chars != 0;
    while (at >= 0) {
        addBytes(s + TEXT + from, at - from);
        addBytes(by + TEXT, textSize(by));
        chars += more;
        from = at + size;
        at = if (isFirst) -1 else findBytes(s, x, from);
    }
    addBytes(s + TEXT + from, textSize(s) - from);
    let made = endText(start);
    if (isCounted) { poke4(made + 20, chars); }         // inutile de les compter à nouveau
    return made;
}

// Complète s avec le caractère `fill` pour atteindre `width` caractères. `side` : 0, texte à gauche ; 1, au centre ; 2, à droite. Un texte
// déjà assez long reste entier.
private method(int) alignText(s: int, width: int, fill: int, side: int) {
    let extra = width - lengthOf(s);
    if (extra <= 0) { return again(s); }
    let size = sizeOfChar(fill);
    if (extra > 1 << 44) { panic(TOO_BIG, null); }
    let to = newText(textSize(s) + extra * size);
    let before = if (side == 0) 0 else if (side == 1) extra / 2 else extra;
    var at = to + TEXT;
    for (let i in 0..<before) { at += writeChar(at, fill); }
    copyWords(at, s + TEXT, textSize(s));
    at += textSize(s);
    for (let i in before..<extra) { at += writeChar(at, fill); }
    poke4(to + 20, width);
    return to;
}

// Ajoute un texte à la fin d'un autre, dont l'appelant cède la référence. Si personne d'autre ne partage celui-ci, il est agrandi sur
// place : on ne recopie pas tout à chaque ajout. Ici, il faut une place plus grande, ou ce texte est partagé. `more` : le nombre d'octets, et celui
// de caractères 32 bits plus haut, comme dans un texte.
private method(int) appendSlowly(s: int, from: int, more: int, isFree: bool) {
    let old = textSize(s);
    let count = more & 0xFFFFFFFF;
    let sizes = bothSizes(peek(s + 16), more);
    var to = s;
    let kind = peek1(s + 4);
    let wanted = kindOf(old + count + TEXT + 1);
    if (isFree && peek4(s) == 1 && old + count <= MOST_BYTES && (kind == wanted || !isCounting())) {
        if (kind != wanted) {
            to = widen(s, sizeOfKind(kind), old + TEXT, old + count + TEXT + 1);
            poke4(to + 4, peek4(to + 4) - kind + wanted);
            if (peek4(to + 4) >= 2 * ONE_WEAK) { moveMark(s, to); }
        }
        copyWords(to + TEXT + old, from, count);
        poke1(to + TEXT + old + count, 0);
    } else {
        to = newText(old + count);
        copyWords(to + TEXT, s + TEXT, old);
        copyWords(to + TEXT + old, from, count);
        release(s);
    }
    poke(to + 16, sizes);
    return to;
}
// Les octets et les caractères de deux textes à la fois. Si ceux de l'un ne sont pas comptés, ceux des deux ne le sont pas.
private method(int) bothSizes(a: int, b: int) {
    if (a >>> 32 == 0 && a != 0 || b >>> 32 == 0 && b != 0) { return a + b & 0xFFFFFFFF; }
    return a + b;
}

private method(int) appendText(s: int, more: int) {
    let sizes = peek(s + 16); let old = sizes & 0xFFFFFFFF;
    let added = peek(more + 16); let count = added & 0xFFFFFFFF;
    if (peek4(s) != 1 || s == more || old + count + TEXT + 1 > sizeOfKind(peek1(s + 4))) { return appendSlowly(s, more + TEXT, added, s != more); }
    copyWords(s + TEXT + old, more + TEXT, count);
    poke(s + 16, bothSizes(sizes, added));
    poke1(s + TEXT + old + count, 0);
    return s;
}
// Un texte court, connu d'avance : au plus 7 octets, tous dans `word`, qui finit donc par un zéro.
private method(int) appendShort(s: int, word: int, count: int) {
    let sizes = peek(s + 16); let old = sizes & 0xFFFFFFFF;
    if (peek4(s) != 1 || old + TEXT + 8 > sizeOfKind(peek1(s + 4))) {
        poke(room() + 1024, word);
        return appendSlowly(s, room() + 1024, count * ONE_PLAIN, true);
    }
    poke(s + TEXT + old, word);
    poke(s + 16, bothSizes(sizes, count * ONE_PLAIN));
    return s;
}
private method(int) appendChar(s: int, c: int) {
    let sizes = peek(s + 16); let old = sizes & 0xFFFFFFFF;
    // Une place est faite de 16 octets, une ou plusieurs fois : si la dernière est entamée, il y reste au moins un octet.
    if (c >= 128 || peek4(s) != 1 || (old + TEXT + 1 & 15) == 0) { return appendSlowly(s, room() + 1024, 1 << 32 | writeChar(room() + 1024, c), true); }
    poke2(s + TEXT + old, c);               // la lettre, puis le zéro
    poke(s + 16, bothSizes(sizes, ONE_PLAIN));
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
    let count = textSize(s);
    let list = newList(type, count, 8);
    let to = peek(list + 32);
    for (let i in 0..<count) { poke(to + i * 8, peek1(s + TEXT + i)); }
    return list;
}

private method(int) lettersOf(s: int, type: int) {
    let list = newList(type, lengthOf(s), 4);
    var to = peek(list + 32);
    var i = 0;
    while (i < textSize(s)) {
        poke4(to, readChar(s + TEXT + i));
        i += charSize(peek1(s + TEXT + i));
        to += 4;
    }
    return list;
}

// Tout le texte doit former un entier : ni espace, ni autre caractère, ni débordement.
private method(int?) parseInt(s: int) { return parseIntIn(s, 10, ""); }

private method(int?) parseIntIn(s: int, base: int, where: string) {
    if (base < 2 || base > 36) { panic("« toInt » attend une base de 2 à 36, pas ${base}.", where); }
    let length = textSize(s);
    let sign = if (length > 0) peek1(s + TEXT) else 0;
    var i = if (sign is 45 or 43) 1 else 0;
    if (i == length) { return null; }
    var n = 0;
    if (base == 10 && length <= 18) {       // trop court pour déborder
        while (i < length) {
            let d = peek1(s + TEXT + i) - 48;
            if (!isBelow(d, 10)) { return null; }
            n = n * 10 + d;
            i++;
        }
        return if (sign == 45) -n else n;
    }
    // En base 2 et 16, les 64 bits d'un nombre négatif se relisent aussi : c'est ainsi que toBinary et toHex l'écrivent.
    let last = if (i == 0 && base is 2 or 16) -1 else ~(1 << 63) + (if (sign == 45) 1 else 0);
    while (i < length) {
        let c = peek1(s + TEXT + i);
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
        poke1(s + TEXT + i, if (d < 10) 48 + d else 87 + d);
        left = left >>> bits;
    }
    poke4(s + 20, size);
    return s;
}
