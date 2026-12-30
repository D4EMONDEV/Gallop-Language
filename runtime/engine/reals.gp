// --- Nombres à virgule --------------------------------------------------------------------------------
// Un nombre est écrit avec le moins de chiffres possible, et relu tel quel. Le relire demande parfois un calcul
// exact, sur de grands entiers : leur longueur, puis leurs parts de 32 bits, chacune dans 8 octets, la plus faible d'abord.

private let TENS = [1.0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22];
private let BIG_ROOM = 2048;                // de la place pour 255 parts
private let MAX_REAL = 1.7976931348623157e308;
private let MAX_FLOAT = 3.4028234663852886e38;

private method(int) firstBig() {
    if (Engine.numbers == 0) { Engine.numbers = take(3 * BIG_ROOM); }
    return Engine.numbers;
}

private method setBig(a: int, n: int) {
    poke(a + 8, n & 0xFFFFFFFF);
    poke(a + 16, n >>> 32);
    poke(a, if (n >>> 32 != 0) 2 else if (n != 0) 1 else 0);
}

// a = a * n + more, où n et more tiennent sur 32 bits.
private method timesBig(a: int, n: int, more: int) {
    let length = peek(a);
    var carry = more;
    for (let i in 1..length) {
        let part = peek(a + i * 8) * n + carry;
        poke(a + i * 8, part & 0xFFFFFFFF);
        carry = part >>> 32;
    }
    if (carry != 0) {
        poke(a + 8 + length * 8, carry);
        poke(a, length + 1);
    }
}

// a = a * 5 puissance n.
private method timesFives(a: int, n: int) {
    var left = n;
    while (left >= 13) { timesBig(a, 1_220_703_125, 0); left -= 13; }
    var small = 1;
    while (left > 0) { small *= 5; left--; }
    if (small > 1) { timesBig(a, small, 0); }
}

private method shiftBig(a: int, bits: int) {
    let length = peek(a);
    if (length == 0 || bits == 0) { return; }
    let parts = bits >> 5;
    let more = bits & 31;
    if (parts > 0) {
        for (let i in length..1 by -1) { poke(a + (i + parts) * 8, peek(a + i * 8)); }
        fillBytes(a + 8, 0, parts * 8);
        poke(a, length + parts);
    }
    if (more > 0) { timesBig(a, 1 << more, 0); }
}

private method(int) bitsOfBig(a: int) { return peek(a) * 32 - 31 + highestOne(peek(a + peek(a) * 8)); }

private method(int) compareBig(a: int, b: int) {
    let length = peek(a);
    if (length != peek(b)) { return if (length < peek(b)) -1 else 1; }
    for (let i in length..1 by -1) {
        let x = peek(a + i * 8);
        let y = peek(b + i * 8);
        if (x != y) { return if (x < y) -1 else 1; }
    }
    return 0;
}

private method trimBig(a: int) {
    var length = peek(a);
    while (length > 0 && peek(a + length * 8) == 0) { length--; }
    poke(a, length);
}

// a / b, qui tient sur 64 bits ; il ne reste dans a que le reste. b n'est pas nul.
private method(int) divideBig(a: int, b: int) {
    // Le premier bit de b doit être à 1 pour que ses 32 bits de tête suffisent à deviner chaque part du résultat, à 2 près.
    let spare = 31 - highestOne(peek(b + peek(b) * 8));
    timesBig(a, 1 << spare, 0);
    timesBig(b, 1 << spare, 0);
    let length = peek(b);
    let head = peek(b + length * 8);
    var result = 0;
    for (let step in 2..0 by -1) {
        // Les parts de a de rang step + 1 et plus, comparées à b.
        let top = length + step;
        let high = if (top + 1 <= peek(a)) peek(a + top * 8 + 8) else 0;
        let next = if (top <= peek(a)) peek(a + top * 8) else 0;
        var guess = min(divideWhole(high << 32 | next, head), 0xFFFFFFFF);
        result = result << 32;
        if (guess == 0) { continue; }
        var carry = 0;
        for (let i in 1..length) {
            let part = peek(b + i * 8) * guess + carry;
            carry = part >>> 32;
            let at = a + (i + step) * 8;
            let left = peek(at) - (part & 0xFFFFFFFF);
            poke(at, left & 0xFFFFFFFF);
            if (left < 0) { carry++; }
        }
        var rest = high - carry;
        while (rest < 0) {              // un de trop
            guess--;
            carry = 0;
            for (let i in 1..length) {
                let at = a + (i + step) * 8;
                let part = peek(at) + peek(b + i * 8) + carry;
                poke(at, part & 0xFFFFFFFF);
                carry = part >>> 32;
            }
            rest += carry;
        }
        if (top + 1 <= peek(a)) { poke(a + top * 8 + 8, 0); }
        result = result | guess;
    }
    trimBig(a);
    return result;
}

// Au plus près, et le résultat pair s'il est juste au milieu. Il reste `a` d'une division par b.
private method(int) roundBig(q: int, a: int, b: int) {
    timesBig(a, 2, 0);
    let side = compareBig(a, b);
    return if (side > 0 || side == 0 && (q & 1) == 1) q + 1 else q;
}

// Le nombre à virgule le plus proche de a * 10 puissance `exponent`, où a est un grand entier que l'on ne garde pas. `size` : 8, ou 4 pour
// un « float ».
private method(double) nearestReal(a: int, exponent: int, size: int) {
    if (peek(a) == 0) { return 0.0; }
    let width = if (size == 8) 53 else 24;
    let least = if (size == 8) -1074 else -149;
    let b = a + BIG_ROOM;
    setBig(b, 1);
    if (exponent > 0) { timesFives(a, exponent); } else { timesFives(b, -exponent); }
    let shift = min(width - bitsOfBig(a) + bitsOfBig(b), exponent - least);
    if (shift > 0) { shiftBig(a, shift); } else { shiftBig(b, -shift); }
    var power = exponent - shift;           // celui du dernier bit
    var q = divideBig(a, b);
    if (q >> width != 0) {                  // un bit de trop
        let isExact = peek(a) == 0;
        let isHalf = (q & 1) == 1;
        q = q >> 1;
        power++;
        if (isHalf && (!isExact || (q & 1) == 1)) { q++; }
    } else { q = roundBig(q, a, b); }
    if (size == 4) { return double(q) * realOf(power + 1023 << 52); }
    if (q >> 53 != 0) { q = q >> 1; power++; }
    if (q >> 52 == 0) { return realOf(q); }
    return realOf(if (power > 971) 0x7FF << 52 else power + 1075 << 52 | q & (1 << 52) - 1);
}

private method(double) readBack(digits: int, exponent: int, size: int) {
    if (size == 8 && digits < 1 << 53 && exponent >= -22 && exponent <= 22) {       // un seul calcul, donc un seul arrondi
        return if (exponent < 0) double(digits) / TENS[-exponent] else double(digits) * TENS[exponent];
    }
    let a = firstBig();
    setBig(a, digits);
    return nearestReal(a, exponent, size);
}

private method addWords(text: string) { addText(addressOf(text)); }

// Les chiffres de n, avec une virgule avant les k derniers.
private method addDigits(n: int, k: int) {
    let from = room() + 1032;
    for (let i in 0..2) { poke(from + i * 8, ZEROS); }          // de quoi compléter un petit nombre
    let count = writeInt(from + 24, n);
    let length = max(count, k + 1);
    let whole = length - k;
    let start = from + 24 + count - length;
    let to = openText(56);
    for (let i in 0..2) { poke(to + i * 8, peek(start + i * 8)); }
    for (let i in 0..2) { poke(to + whole + 1 + i * 8, peek(start + whole + i * 8)); }
    poke1(to + whole, 46);
    Engine.textTop += length + 1;
}

// --- Le plus court ---
//
// Un nombre vaut c × 2 puissance q. Tout ce qui se trouve à moins d'une demi-unité de c se relit comme lui ; d'un quart seulement, en dessous d'une
// puissance de deux, dont le voisin est plus proche de ce côté. En multipliant ces deux bords et leur
// milieu par une puissance de dix bien choisie, connue sur 126 bits, on voit quel entier entre les deux a le moins de chiffres. La méthode, et la
// preuve que 126 bits suffisent toujours, sont de Raffaello Giulietti (« The Schubfach way to render doubles », 2020).

private let POWERS_ROOM = 9872;             // 617 puissances, de 16 octets
private let LOW_BITS = 0x7FFFFFFFFFFFFFFF;

private method(int) twosIn(tens: int) { return tens * 1741647 >> 19; }              // 10 puissance `tens` a cet exposant, en base 2

// Où sont les 63 bits du haut de 10 puissance -k, puis les 63 suivants, plus 1. Chacune n'est calculée que la première fois.
private method(int) powerOf(k: int) {
    if (Engine.powers == 0) {
        Engine.powers = take(POWERS_ROOM);
        fillBytes(Engine.powers, 0, POWERS_ROOM);
    }
    let place = Engine.powers + (k + 324) * 16;
    if (peek(place) == 0) { findPower(k, place); }
    return place;
}
private method findPower(k: int, place: int) {
    let a = firstBig();
    let b = a + BIG_ROOM;
    setBig(a, 1);
    setBig(b, 1);
    if (k < 0) { timesFives(a, -k); } else { timesFives(b, k); }
    let shift = 62 - k - twosIn(-k);
    if (shift > 0) { shiftBig(a, shift); } else { shiftBig(b, -shift); }
    var high = divideBig(a, b);
    shiftBig(a, 63);
    var low = divideBig(a, b) + 1;
    if (low < 0) { high++; low = 0; }
    poke(place, high);
    poke(place + 8, low);
}

// Le haut du produit de n et de cette puissance ; son dernier bit est à 1 s'il en manque un morceau.
private method(int) timesPower(high: int, low: int, n: int) {
    let middle = (high * n >>> 1) + highPart(low, n);
    return highPart(high, n) + (middle >>> 63) | ((middle & LOW_BITS) + LOW_BITS) >>> 63;
}

// Le plus court des entiers qui, multiplié par 10 puissance Engine.exponent, se relit c × 2 puissance q ; le plus proche, s'il y en a plusieurs.
private method(int) shortest(c: int, q: int, isPower: bool) {
    let k = q * 1262611 - (if (isPower) 524031 else 0) >> 22;
    Engine.exponent = k;
    let place = powerOf(k);
    let high = peek(place);
    let low = peek(place + 8);
    let shift = q + twosIn(-k) + 2;
    let middle = timesPower(high, low, c << 2 << shift);
    let odd = c & 1;                        // les bords eux-mêmes se relisent comme lui si c est pair
    let from = timesPower(high, low, (c << 2) - (if (isPower) 1 else 2) << shift) + odd;
    let to = timesPower(high, low, (c << 2) + 2 << shift) - odd;
    let n = middle >> 2;
    let short = n / 10 * 10;                // un chiffre de moins
    let isIn = from <= short << 2;
    if (isIn != ((short << 2) + 40 <= to)) { return if (isIn) short else short + 10; }
    let isDown = from <= n << 2;
    if (isDown != ((n << 2) + 4 <= to)) { return if (isDown) n else n + 1; }
    let side = middle - (n << 2) - 2;
    return if (side < 0 || side == 0 && (n & 1) == 0) n else n + 1;
}

private method addShortest(n: int, size: int, v: double) {
    var digits = n;
    var exponent = Engine.exponent + 16;
    while (digits < 10_000_000_000_000_000) { digits *= 10; exponent--; }       // toujours 17 chiffres
    let first = digits / 10_000_000_000_000_000;
    let others = digits - first * 10_000_000_000_000_000;
    let head = others / 100_000_000;
    let left = eightDigits(head);
    let right = eightDigits(others - head * 100_000_000);
    // Combien y en a-t-il sans les 0 de la fin ?
    let count = if (right != 0) 10 + (highestOne(right) >> 3) else if (left != 0) 2 + (highestOne(left) >> 3) else 1;
    let from = room() + 1040;
    poke1(from, 48 + first);
    poke(from + 1, left + ZEROS);
    poke(from + 9, right + ZEROS);
    let to = openText(48);
    if (exponent >= 0 && exponent < 16) {
        if (size == 4 && count - 1 <= exponent) {       // un entier, que le « float » garde exactement
            addInt(int(v));
            addWords(".0");
            return;
        }
        poke(to, peek(from));
        poke(to + 8, peek(from + 8));
        let rest = from + exponent + 1;
        poke1(to + exponent + 1, 46);
        poke(to + exponent + 2, peek(rest));
        poke(to + exponent + 10, peek(rest + 8));
        Engine.textTop += max(count, exponent + 2) + 1;
        return;
    }
    if (exponent < 0 && exponent >= -5) {
        poke(to, 0x303030302E30);                       // 0.0000
        let at = to + 1 - exponent;
        poke(at, peek(from));
        poke(at + 8, peek(from + 8));
        poke1(at + 16, peek1(from + 16));
        Engine.textTop += 1 - exponent + count;
        return;
    }
    poke1(to, 48 + first);
    poke1(to + 1, 46);
    poke(to + 2, left + ZEROS);
    poke(to + 10, right + ZEROS);
    Engine.textTop += if (count == 1) 1 else count + 1;
    addPower(exponent);
}
private method addPower(exponent: int) {
    addChar(101);
    addChar(if (exponent < 0) 45 else 43);
    if (abs(exponent) < 10) { addChar(48); }
    addInt(abs(exponent));
}

private method addDouble(x: double) { addReal(x, 8); }
private method addFloat(x: float) { addReal(double(x), 4); }

private method addReal(x: double, size: int) {
    if (x != x) { addWords("nan"); return; }
    if (bitsOf(x) < 0) { addChar(45); }
    let v = abs(x);
    if (v > MAX_REAL) { addWords("inf"); return; }
    if (v == 0.0) { addWords("0.0"); return; }
    // Trois décimales au plus : un entier de 15 chiffres au plus, divisé par mille, le redonne.
    let whole = v * 1000.0 + 4503599627370496.0 - 4503599627370496.0;                   // au plus près
    if (whole < 1e15 && whole / 1000.0 == v && size == 8) {
        var n = int(whole);
        var decimals = 3;
        while (decimals > 1 && n % 10 == 0) { n /= 10; decimals--; }
        addDigits(n, decimals);
        return;
    }
    let bits = bitsOf(v);
    let own = bits & (1 << 52) - 1;
    let raw = bits >> 52;
    let c = if (raw == 0) own else own | 1 << 52;
    let q = max(raw, 1) - 1075;
    if (size == 8) { addShortest(shortest(c, q, own == 0 && raw > 1), size, v); return; }
    let short = max(q + 29, -149);              // un « float » a 24 bits, moins s'il est presque nul
    addShortest(shortest(c >> short - q, short, own == 0 && short > -149), size, v);
}

private method(double?) parseReal(s: int) { return realBetween(s + TEXT, s + TEXT + textSize(s), 8); }

// Le nombre écrit entre ces deux endroits. null si ce n'en est pas un, ou s'il est trop grand. `size` : 8, ou 4 pour un « float ».
private method(double?) realBetween(from: int, end: int, size: int) {
    var at = from;
    let isNegative = peek1(at) == 45;
    if (isNegative || peek1(at) == 43) { at++; }
    let a = firstBig();
    poke(a, 0);
    var count = 0;          // les chiffres lus
    var kept = 0;           // ceux que l'on garde, sans les 0 du début
    var small = 0;          // les premiers, tant qu'ils tiennent
    var exponent = 0;
    var hasPoint = false;
    var hasMore = false;    // un des chiffres laissés de côté n'est pas 0
    while (true) {
        let c = peek1(at);
        if (c == 46 && !hasPoint) { hasPoint = true; at++; continue; }
        if (c < 48 || c > 57) { break; }
        count++;
        at++;
        if (hasPoint) { exponent--; }
        if (kept == 0 && c == 48) { continue; }
        if (kept >= 800) {
            exponent++;
            if (c != 48) { hasMore = true; }
            continue;
        }
        kept++;
        if (kept <= 18) { small = small * 10 + c - 48; continue; }
        if (kept == 19) { setBig(a, small); }
        timesBig(a, 10, c - 48);
    }
    if (count == 0) { return null; }
    if (at < end && peek1(at) is 101 or 69) {
        at++;
        let isLess = peek1(at) == 45;
        if (isLess || peek1(at) == 43) { at++; }
        var written = 0;
        let first = at;
        while (peek1(at) >= 48 && peek1(at) <= 57) {
            if (written < 1 << 40) { written = written * 10 + peek1(at) - 48; }
            at++;
        }
        if (at == first) { return null; }
        exponent += if (isLess) -written else written;
    }
    if (at != end) { return null; }
    var v = 0.0;
    if (kept == 0 || kept + exponent < -330) { v = 0.0; }
    else if (kept + exponent > 310) { return null; }
    else if (kept <= 18) { v = readBack(small, exponent, size); }
    else {
        if (hasMore) { timesBig(a, 10, 1); exponent--; }
        v = nearestReal(a, exponent, size);
    }
    if (v > (if (size == 8) MAX_REAL else MAX_FLOAT)) { return null; }
    return if (isNegative) -v else v;
}

// --- Calcul --------------------------------------------------------------------------------------------

// Tronque vers zéro ; hors limites, le plus grand ou le plus petit des int ; nan donne 0. L'instruction du processeur donne le plus petit
// des int dans tous ces cas.
private method(int) clampReal(x: double) {
    if (x >= 9223372036854775808.0) { return ~(1 << 63); }
    return if (x != x) 0 else 1 << 63;
}

private method(int) floorReal(x: double) {
    let n = int(x);
    return if (double(n) > x && n > 1 << 63) n - 1 else n;
}
private method(int) ceilReal(x: double) {
    let n = int(x);
    return if (double(n) < x && n < ~(1 << 63)) n + 1 else n;
}
// Au plus près ; juste au milieu, en s'éloignant de zéro.
private method(int) roundReal(x: double) {
    let n = int(x);
    if (abs(x) >= 4503599627370496.0 || x != x) { return n; }       // déjà un entier
    let rest = x - double(n);
    return if (rest >= 0.5) n + 1 else if (rest <= -0.5) n - 1 else n;
}

// a × b dépasse-t-il ce que contient un int ?
private method(bool) isFar(a: int, b: int) {
    if (a == 0 || b == 0) { return false; }
    let all = a * b;
    return all / b != a || a == -1 && b == 1 << 63 || b == -1 && a == 1 << 63;
}

private method(int) powerInt(x: int, n: int, isSure: bool, where: string) {
    if (n < 0) { panic("Avec deux int, « pow » donne un int : l'exposant ne peut pas être ${n}.\nSolution : pour un résultat à virgule, écris « pow(2.0, n) ».", where); }
    var result = 1;
    var base = x;
    var left = n;
    while (left > 0) {
        if ((left & 1) == 1) {
            if (isSure && isFar(result, base)) { panic(whyFar("pow(${x}, ${n}) est", x > 0 || (n & 1) == 0), where); }
            result *= base;
        }
        left = left >> 1;
        if (left == 0) { break; }
        if (isSure && isFar(base, base)) { panic(whyFar("pow(${x}, ${n}) est", x > 0 || (n & 1) == 0), where); }      // ce qui reste ne ferait que l'agrandir
        base *= base;
    }
    return result;
}

private method(double) readReal(list: int, at: int, size: int, isLittle: bool, where: string) {
    checkRealWidth(size, where);
    let bits = readInt(list, at, size, isLittle, where);
    return if (size == 8) realOf(bits) else shortRealOf(bits);
}

private method addRealBytes(list: int, x: double, size: int, isLittle: bool, where: string) {
    addWhole(list, bitsFor(x, size, where), size, isLittle, where);
}
private method(int) bitsFor(x: double, size: int, where: string) {
    checkRealWidth(size, where);
    if (size == 4 && abs(x) <= MAX_REAL && abs(double(float(x))) > MAX_REAL) { panic("${x} ne tient pas sur 4 octets.\nSolution : écris-le sur 8 octets.", where); }
    return if (size == 8) bitsOf(x) else shortBitsOf(x);
}
