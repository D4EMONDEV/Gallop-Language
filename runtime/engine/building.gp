// --- Le texte en construction ---------------------------------------------------------------------
// Un texte assemblé, comme "a${x}b", s'écrit morceau par morceau à la fin de celui-ci, puis s'en détache.

private method(int) openText(count: int) {
    if (Engine.textRoom - Engine.textTop < count) { growText(count); }
    return Engine.text + Engine.textTop;
}
private method growText(count: int) {
    let wanted = max(2 * Engine.textRoom, max(Engine.textTop + count, 4096));
    Engine.text = if (Engine.textRoom == 0) take(wanted) else widen(Engine.text, Engine.textRoom, Engine.textTop, wanted);
    Engine.textRoom = wanted;
}

private method addBytes(from: int, count: int) {
    copyWords(openText(count), from, count);
    Engine.textTop += count;
}

private method addText(s: int) { addBytes(s + TEXT, textSize(s)); }
private method addChar(c: int) { Engine.textTop += writeChar(openText(4), c); }
private method addBool(value: bool) { addText(addressOf(if (value) "true" else "false")); }

private method(int) endText(start: int) {
    let s = textOf(Engine.text + start, Engine.textTop - start);
    Engine.textTop = start;
    return s;
}

private method addInt(n: int) {
    var left = n;
    if (n < 0) { addChar(45); left = -n; }
    Engine.textTop += writeInt(openText(32), left);
}

private let ZEROS = 0x3030303030303030;

// Les huit chiffres de n, un par octet, le premier dans celui du bas : on partage en deux, puis chaque moitié en deux, puis encore.
private method(int) eightDigits(n: int) {
    let head = n / 10000;
    let halves = n - head * 10000 << 32 | head;
    let hundreds = halves * 10486 >> 20 & 0x7F0000007F;
    let pairs = halves - hundreds * 100 << 16 | hundreds;
    let tens = pairs * 103 >> 10 & 0xF000F000F000F;
    return pairs - tens * 10 << 8 | tens;
}

// Écrit ici n, dont le signe ne compte pas, et renvoie le nombre de ses chiffres. Peut toucher aux 7 octets qui suivent.
private method(int) writeInt(to: int, n: int) {
    if (isBelow(n, 10)) { poke1(to, 48 + n); return 1; }
    if (isBelow(n, 100_000_000)) {
        let digits = eightDigits(n);
        let empty = lowestOne(digits) & 56;             // les 0 du début
        poke(to, digits + ZEROS >>> empty);
        return 8 - (empty >> 3);
    }
    let head = if (n < 0) divideWhole(n, 100_000_000) else n / 100_000_000;
    let count = writeInt(to, head);
    poke(to + count, eightDigits(n - head * 100_000_000) + ZEROS);
    return count + 8;
}

private method closeAll(count: int) { for (let i in 0..<count) { addChar(41); } }

// Un texte tel qu'on l'écrirait dans un programme, entre guillemets.
private method addQuoted(s: int) { addQuotedBytes(s + TEXT, textSize(s), 34); }
private method addQuotedChar(c: int) {
    let size = writeChar(room() + 1024, c);
    addQuotedBytes(room() + 1024, size, 39);
}
private method addQuotedBytes(from: int, count: int, quote: int) {
    addChar(quote);
    for (let i in 0..<count) {
        let c = peek1(from + i);
        let letter = if (c == 10) 110 else if (c == 9) 116 else if (c == 13) 114 else if (c == 0) 48 else if (c == quote || c == 92) c
            else if (c == 36 && quote == 34 && i + 1 < count && peek1(from + i + 1) == 123) 36 else 0;
        if (letter > 0) { addChar(92); addChar(letter); }
        else if (c < 32 || c == 127) {
            addWords("\\u{");
            if (c >= 16) { addInt(c >> 4); }
            addChar(if ((c & 15) < 10) 48 + (c & 15) else 55 + (c & 15));
            addChar(125);
        }
        else {
            poke1(openText(1), c);
            Engine.textTop++;
        }
    }
    addChar(quote);
}

// Les tableaux et les dictionnaires en cours d'affichage : l'un d'eux peut se contenir. false s'il l'est déjà.
private method(bool) enterShow(object: int) {
    for (let i in 0..<Engine.shownLength) { if (peek(Engine.shown + i * 8) == object) { return false; } }
    if (Engine.shownLength == Engine.shownRoom) {
        let more = max(2 * Engine.shownRoom, 16);
        Engine.shown = if (Engine.shown == 0) take(more * 8) else widen(Engine.shown, Engine.shownRoom * 8, Engine.shownRoom * 8, more * 8);
        Engine.shownRoom = more;
    }
    poke(Engine.shown + Engine.shownLength * 8, object);
    Engine.shownLength++;
    return true;
}
private method leaveShow() { Engine.shownLength--; }

// Les paires de tableaux ou de dictionnaires déjà rencontrées par la comparaison en cours, quand ils peuvent se contenir. La première
// différence arrête tout : tant que l'on compare, aucune de ces paires n'est différente. En retrouver une n'apprend donc rien, et chacune
// n'est parcourue qu'une fois.
private method(int) placeOfPair(a: int, b: int) {
    var i = (a * 31 + b) * 0x9E3779B97F4A7C1 >>> 32 & Engine.pairRoom - 1;
    while (true) {
        let at = Engine.pairs + i * 16;
        if (peek(at) == 0 || peek(at) == a && peek(at + 8) == b) { return at; }
        i = i + 1 & Engine.pairRoom - 1;
    }
}

private method(bool) enterComparison(a: int, b: int) {
    if (Engine.pairCount * 2 >= Engine.pairRoom) {
        let old = Engine.pairs;
        let count = Engine.pairRoom;
        Engine.pairRoom = if (count == 0) 32 else 4 * count;
        Engine.pairs = take(Engine.pairRoom * 16);
        fillBytes(Engine.pairs, 0, Engine.pairRoom * 16);
        for (let i in 0..<count) {
            let at = old + i * 16;
            if (peek(at) == 0) { continue; }
            let place = placeOfPair(peek(at), peek(at + 8));
            poke(place, peek(at));
            poke(place + 8, peek(at + 8));
        }
        if (count > 0) { give(old, count * 16); }
    }
    let place = placeOfPair(a, b);
    if (peek(place) != 0) { return false; }
    poke(place, a);
    poke(place + 8, b);
    Engine.pairCount++;
    Engine.pairDepth++;
    return true;
}

private method leaveComparison() {
    Engine.pairDepth--;
    if (Engine.pairDepth > 0) { return; }
    give(Engine.pairs, Engine.pairRoom * 16);
    Engine.pairs = 0;
    Engine.pairCount = 0;
    Engine.pairRoom = 0;
}
