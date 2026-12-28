// La compression des archives ZIP, qui sert aussi aux PNG et au web : « deflate », décrite par le RFC 1951.
//
// Deux idées. Ce qui a déjà été écrit n'est pas répété : on dit seulement où le reprendre, et sur quelle longueur. Puis ce qui revient souvent
// est écrit avec moins de bits que ce qui est rare.

private let WINDOW = 32768;             // jusqu'où l'on peut remonter
private let SHORTEST = 3;
private let LONGEST = 258;
private let END = 256;                  // le signe qui termine un bloc ; avant lui, les 256 octets ; après lui, les longueurs
private let MOST_BITS = 15;
private let BLOCK = 32768;              // combien de signes dans un bloc

// Une longueur ou une distance s'écrit avec un signe, qui donne la plus petite de son groupe, puis quelques bits de plus.
private let LENGTH_BASE = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
private let LENGTH_BITS = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
private let DISTANCE_BASE = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
private let DISTANCE_BITS = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
// L'ordre dans lequel un bloc donne les tailles des codes qui décrivent les autres codes.
private let ORDER = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

exception DeflateError { message: string; }

// --- Compresser ---

// Ces octets, en moins de place si possible.
method(int[]) deflate(bytes: int[]) {
    let out = BitWriter { };
    let head = [-1; 1 << 15].copy();                    // la dernière place où ces trois octets ont été vus
    let before = [-1; WINDOW].copy();                   // et celle d'avant
    let signs: int[] = [];                              // un octet, ou une longueur et la distance qui la suit
    let size = bytes.length;
    var start = 0;                                      // où commence ce bloc
    var i = 0;
    var known = 0;                                      // jusqu'où les places sont notées
    var waiting = 0;                                    // la longueur trouvée à la place d'avant ; 0 s'il n'y en a pas
    var waitingFar = 0;
    while (i < size) {
        var best = 0;
        var far = 0;
        if (i + SHORTEST <= size) {
            var at = head[hashAt(bytes, i)];
            let limit = min(LONGEST, size - i);
            var tries = if (waiting >= 32) 16 else 96;
            while (at >= 0 && i - at <= WINDOW && tries > 0) {
                if (best == 0 || i + best < size && bytes[at + best] == bytes[i + best]) {
                    var n = 0;
                    while (n < limit && bytes[at + n] == bytes[i + n]) { n++; }
                    if (n > best) { best = n; far = i - at; if (n == limit) { break; } }
                }
                at = before[at & WINDOW - 1];
                tries--;
            }
            if (best < SHORTEST || best == SHORTEST && far > 4096) { best = 0; }
        }
        // Une répétition plus longue commence peut-être un octet plus loin : la première n'est choisie qu'ensuite.
        if (waiting > 0 && waiting >= best) {
            signs.push(waiting << 16 | waitingFar);
            let end = i - 1 + waiting;
            while (known < end) { note(bytes, known, head, before); known++; }
            i = end;
            waiting = 0;
        } else {
            if (waiting > 0) { signs.push(bytes[i - 1]); }
            if (best == 0) { signs.push(bytes[i]); }
            waiting = best;
            waitingFar = far;
            note(bytes, i, head, before);
            i++;
            known = i;
            if (i == size && waiting > 0) {             // c'était la fin
                signs.push(waiting << 16 | waitingFar);
                i = i - 1 + waiting;
                waiting = 0;
            }
        }
        if (signs.length >= BLOCK && waiting == 0) {
            writeBlock(out, signs, bytes, start, i, i >= size);
            signs.clear();
            start = i;
        }
    }
    if (signs.length > 0 || size == 0 || start < size) { writeBlock(out, signs, bytes, start, size, true); }
    out.finish();
    return out.bytes;
}

private method(int) hashAt(bytes: int[], i: int) { return ((bytes[i] << 10 ^ bytes[i + 1] << 5 ^ bytes[i + 2]) * 40503 >> 4) & 0x7FFF; }

private method note(bytes: int[], i: int, head: int[], before: int[]) {
    if (i + SHORTEST > bytes.length) { return; }
    let h = hashAt(bytes, i);
    before[i & WINDOW - 1] = head[h];
    head[h] = i;
}

private class BitWriter {
    let bytes: int[] = [];
    var bits: int = 0;
    var count: int = 0;

    method write(value: int, size: int) {
        bits |= value << count;
        count += size;
        while (count >= 8) {
            bytes.push(bits & 255);
            bits >>= 8;
            count -= 8;
        }
    }
    method finish() { if (count > 0) { write(0, 8 - count); } }
}

// Quel signe dit cette longueur ? Celui de la plus grande base qui ne la dépasse pas.
private method(int) groupOf(value: int, bases: int[]) {
    var low = 0;
    var high = bases.length - 1;
    while (low < high) {
        let middle = (low + high + 1) / 2;
        if (bases[middle] <= value) { low = middle; } else { high = middle - 1; }
    }
    return low;
}

private method writeBlock(out: BitWriter, signs: int[], bytes: int[], start: int, end: int, isLast: bool) {
    let lengthGroups: int[] = [];
    for (let n in 0..LONGEST) { lengthGroups.push(if (n < SHORTEST) 0 else groupOf(n, LENGTH_BASE.copy())); }
    let farBases = DISTANCE_BASE.copy();
    let farGroups: int[] = [];
    let uses = [0; 286].copy();
    let farUses = [0; 30].copy();
    uses[END] = 1;
    for (let s in signs) {
        if (s < 256) { uses[s]++; farGroups.push(0); continue; }
        let group = groupOf(s & 0xFFFF, farBases);
        uses[257 + lengthGroups[s >> 16]]++;
        farUses[group]++;
        farGroups.push(group);
    }
    let sizes = codeSizes(uses, MOST_BITS);
    let farSizes = codeSizes(farUses, MOST_BITS);
    if (farSizes.all(n => n == 0)) { farSizes[0] = 1; }         // il en faut au moins un

    // Les tailles des codes sont écrites elles aussi en raccourci : 16 répète la dernière, 17 et 18 des zéros.
    var count = 286;
    while (count > 257 && sizes[count - 1] == 0) { count--; }
    var farCount = 30;
    while (farCount > 1 && farSizes[farCount - 1] == 0) { farCount--; }
    let short = shortened(sizes.slice(0, count) + farSizes.slice(0, farCount));
    let shortUses = [0; 19].copy();
    for (let s in short) { shortUses[s & 31]++; }
    let shortSizes = codeSizes(shortUses, 7);
    var shortCount = 19;
    while (shortCount > 4 && shortSizes[ORDER[shortCount - 1]] == 0) { shortCount--; }

    // Des trois façons d'écrire un bloc, la plus courte.
    var extra = 0;
    for (let g, n in uses) { if (g > 256) { extra += n * LENGTH_BITS[g - 257]; } }
    for (let g, n in farUses) { extra += n * DISTANCE_BITS[g]; }
    var made = 14 + 3 * shortCount + extra;
    for (let s in short) { made += shortSizes[s & 31] + (match (s & 31) { 16 => 2; 17 => 3; 18 => 7; else => 0; }); }
    for (let g, n in uses) { made += n * sizes[g]; }
    for (let g, n in farUses) { made += n * farSizes[g]; }
    let usual = usualSizes();
    var ready = extra;
    for (let g, n in uses) { ready += n * usual[g]; }
    for (let g, n in farUses) { ready += n * 5; }
    let plain = 8 * (end - start) + 32 * ((end - start) / 65535 + 1) + 7;
    if (plain <= made && plain <= ready) { writePlain(out, bytes, start, end, isLast); return; }
    out.write(if (isLast) 1 else 0, 1);
    if (ready <= made) {
        out.write(1, 2);
        writeSigns(out, signs, lengthGroups, farGroups, usual, [5; 30].copy());
        return;
    }
    out.write(2, 2);
    out.write(count - 257, 5);
    out.write(farCount - 1, 5);
    out.write(shortCount - 4, 4);
    for (let i in 0..<shortCount) { out.write(shortSizes[ORDER[i]], 3); }
    let shortCodes = codesOf(shortSizes);
    for (let s in short) {
        let sign = s & 31;
        out.write(shortCodes[sign], shortSizes[sign]);
        if (sign >= 16) { out.write(s >> 5, match (sign) { 16 => 2; 17 => 3; else => 7; }); }
    }
    writeSigns(out, signs, lengthGroups, farGroups, sizes, farSizes);
}

private method writePlain(out: BitWriter, bytes: int[], start: int, end: int, isLast: bool) {
    var at = start;
    while (true) {
        let n = min(65535, end - at);
        out.write(if (isLast && at + n == end) 1 else 0, 3);
        out.finish();
        out.write(n, 16);
        out.write(n ^ 0xFFFF, 16);
        for (let i in at..<at + n) { out.bytes.push(bytes[i]); }
        at += n;
        if (at == end) { return; }
    }
}

private method writeSigns(out: BitWriter, signs: int[], lengthGroups: int[], farGroups: int[], sizes: int[], farSizes: int[]) {
    let codes = codesOf(sizes);
    let farCodes = codesOf(farSizes);
    for (let i, s in signs) {
        if (s < 256) { out.write(codes[s], sizes[s]); continue; }
        let n = s >> 16;
        let group = lengthGroups[n];
        out.write(codes[257 + group], sizes[257 + group]);
        out.write(n - LENGTH_BASE[group], LENGTH_BITS[group]);
        let far = farGroups[i];
        out.write(farCodes[far], farSizes[far]);
        out.write((s & 0xFFFF) - DISTANCE_BASE[far], DISTANCE_BITS[far]);
    }
    out.write(codes[END], sizes[END]);
}

// Les tailles d'un bloc qui ne les donne pas.
private method(int[]) usualSizes() {
    let sizes: int[] = [];
    for (let i in 0..<288) { sizes.push(if (i < 144) 8 else if (i < 256) 9 else if (i < 280) 7 else 8); }
    return sizes;
}

// Une suite de tailles où « 16 » veut dire « encore la même », 3 à 6 fois, et « 17 » et « 18 », des zéros. Le nombre de fois est au-dessus de 5 bits.
private method(int[]) shortened(sizes: int[]) {
    let out: int[] = [];
    var i = 0;
    while (i < sizes.length) {
        let n = sizes[i];
        var run = 1;
        while (i + run < sizes.length && sizes[i + run] == n) { run++; }
        i += run;
        if (n != 0) { out.push(n); run--; }
        while (run >= 3) {
            let part = min(run, if (n != 0) 6 else 138);
            out.push(if (n != 0) 16 | part - 3 << 5 else if (part <= 10) 17 | part - 3 << 5 else 18 | part - 11 << 5);
            run -= part;
        }
        for (let k in 0..<run) { out.push(n); }
    }
    return out;
}

// La taille du code de chaque signe : courte pour les plus utilisés, 0 pour ceux qui ne servent pas, et jamais plus de `most` bits.
private method(int[]) codeSizes(uses: int[], most: int) {
    let sizes = uses.map(n => 0);
    let used: int[] = [];
    for (let i, n in uses) { if (n > 0) { used.push(i); } }
    if (used.length == 0) { return sizes; }
    if (used.length == 1) { sizes[used[0]] = 1; return sizes; }
    used.sortBy(i => uses[i]);

    // On réunit toujours les deux groupes les plus rares. Les groupes réunis naissent du plus rare au plus fréquent : deux files suffisent.
    let weights = used.map(i => uses[i]);
    let parents = weights.map(n => 0);
    var single = 0;
    var joined = used.length;
    let total = 2 * used.length - 1;
    while (weights.length < total) {
        var sum = 0;
        for (let k in 0..1) {
            let isSingle = single < used.length && (joined == weights.length || weights[single] <= weights[joined]);
            let chosen = if (isSingle) single else joined;
            if (isSingle) { single++; } else { joined++; }
            sum += weights[chosen];
            parents[chosen] = weights.length;
        }
        weights.push(sum);
        parents.push(0);
    }
    let depths = weights.map(n => 0);
    let counts = [0; 64].copy();
    for (let i in total - 2..0 by -1) {
        depths[i] = depths[parents[i]] + 1;
        if (i < used.length) { counts[min(depths[i], 63)]++; }
    }
    // Trop longs : on les raccourcit, puis on allonge les plus courts qu'il faut pour que tous restent différents.
    for (let n in most + 1..63) { counts[most] += counts[n]; counts[n] = 0; }
    var room = 0;
    for (let n in 1..most) { room += counts[n] << most - n; }
    while (room > 1 << most) {
        counts[most]--;
        var n = most - 1;
        while (counts[n] == 0) { n--; }
        counts[n]--;
        counts[n + 1] += 2;
        room--;
    }
    var at = 0;
    for (let n in most..1 by -1) { for (let k in 0..<counts[n]) { sizes[used[at]] = n; at++; } }
    return sizes;
}

// Les codes de ces tailles, à l'envers : on les lit par leur premier bit.
private method(int[]) codesOf(sizes: int[]) {
    let next = firstCodes(sizes);
    let codes: int[] = [];
    for (let n in sizes) {
        if (n == 0) { codes.push(0); continue; }
        codes.push(turned(next[n], n));
        next[n]++;
    }
    return codes;
}
private method(int[]) firstCodes(sizes: int[]) {
    let counts = [0; 17].copy();
    for (let n in sizes) { counts[n]++; }
    let next = [0; 17].copy();
    counts[0] = 0;
    for (let n in 1..16) { next[n] = next[n - 1] + counts[n - 1] << 1; }
    return next;
}
private method(int) turned(code: int, size: int) {
    var left = code;
    var made = 0;
    for (let i in 0..<size) { made = made << 1 | left & 1; left >>= 1; }
    return made;
}

// --- Décompresser ---

// Ce que ces octets contiennent, à partir de `start`. `size` est ce que l'on attend : davantage est refusé.
method(int[]) inflate(bytes: int[], start: int, size: int) {
    let out: int[] = [];
    let input = BitReader(bytes, start);
    while (true) {
        let isLast = input.read(1) == 1;
        match (input.read(2)) {
            0 => {
                input.skipToByte();
                let n = input.read(16);
                if (input.read(16) != (n ^ 0xFFFF)) { throw damaged(); }
                if (out.length + n > size) { throw damaged(); }
                for (let k in 0..<n) { out.push(input.read(8) & 255); }
            }
            1 => readSigns(input, out, size, Codes(usualSizes()), Codes([5; 30].copy()));
            2 => {
                let count = input.read(5) + 257;
                let farCount = input.read(5) + 1;
                let shortCount = input.read(4) + 4;
                let shortSizes = [0; 19].copy();
                for (let i in 0..<shortCount) { shortSizes[ORDER[i]] = input.read(3); }
                let short = Codes(shortSizes);
                let sizes: int[] = [];
                while (sizes.length < count + farCount) {
                    let sign = short.next(input);
                    if (sign < 16) { sizes.push(sign); continue; }
                    if (sign == 16 && sizes.length == 0) { throw damaged(); }
                    let same = if (sign == 16) sizes.last() else 0;
                    let run = match (sign) { 16 => 3 + input.read(2); 17 => 3 + input.read(3); else => 11 + input.read(7); };
                    for (let k in 0..<run) { sizes.push(same); }
                }
                if (sizes.length > count + farCount || sizes[END] == 0) { throw damaged(); }
                readSigns(input, out, size, Codes(sizes.slice(0, count)), Codes(sizes.slice(count, count + farCount)));
            }
            else => throw damaged();
        }
        if (isLast) { break; }
    }
    if (out.length != size) { throw damaged(); }
    return out;
}

private method(DeflateError) damaged() { return DeflateError { message: "ces données sont abîmées" }; }

private method readSigns(input: BitReader, out: int[], size: int, codes: Codes, farCodes: Codes) {
    while (true) {
        let sign = codes.next(input);
        if (sign < 256) {
            if (out.length == size) { throw damaged(); }
            out.push(sign & 255);
            continue;
        }
        if (sign == END) { return; }
        if (sign > 285) { throw damaged(); }
        let n = LENGTH_BASE[sign - 257] + input.read(LENGTH_BITS[sign - 257]);
        let group = farCodes.next(input);
        if (group > 29) { throw damaged(); }
        let far = DISTANCE_BASE[group] + input.read(DISTANCE_BITS[group]);
        let from = out.length - far;
        if (from < 0 || out.length + n > size) { throw damaged(); }
        for (let k in from..<from + n) { out.push(out[k]); }        // peut relire ce qu'elle vient d'écrire
    }
}

private class BitReader {
    let bytes: int[];
    var at: int;
    var bits: int = 0;
    var count: int = 0;

    constructor(bytes: int[], at: int) { this.bytes = bytes; this.at = at; }

    // Au moins `n` bits d'avance ; après la fin, des zéros, que rien ne doit utiliser.
    method fill(n: int) {
        while (count < n) {
            bits |= (if (at < bytes.length) bytes[at] else 0) << count;
            at++;
            count += 8;
        }
    }
    method skip(n: int) {
        bits >>= n;
        count -= n;
        if (at - count / 8 > bytes.length) { throw damaged(); }
    }
    method(int) read(n: int) {
        fill(n);
        let value = bits & (1 << n) - 1;
        skip(n);
        return value;
    }
    method skipToByte() { skip(count % 8); }
}

private let QUICK = 10;

// Retrouve les signes d'après leurs codes. Les `QUICK` prochains bits donnent presque toujours la réponse d'un coup.
private class Codes {
    private let quick: int[] = [0; 1 << QUICK].copy();      // le signe et la taille de son code ; 0 si le code est plus long
    private let counts: int[] = [0; 17].copy();
    private let signs: int[] = [];                          // dans l'ordre de leurs codes

    constructor(sizes: int[]) {
        for (let n in sizes) { counts[n]++; }
        counts[0] = 0;
        var room = 1 << MOST_BITS;
        for (let n in 1..MOST_BITS) { room -= counts[n] << MOST_BITS - n; }
        if (room < 0) { throw damaged(); }                  // deux signes auraient le même code
        for (let n in 1..MOST_BITS) { if (counts[n] > 0) { for (let s, m in sizes) { if (m == n) { signs.push(s); } } } }
        let codes = codesOf(sizes);
        for (let s, n in sizes) {
            if (n == 0 || n > QUICK) { continue; }
            for (let at in codes[s]..<(1 << QUICK) by 1 << n) { quick[at] = s << 4 | n; }
        }
    }

    method(int) next(input: BitReader) {
        input.fill(MOST_BITS);
        let found = quick[input.bits & (1 << QUICK) - 1];
        if (found != 0) { input.skip(found & 15); return found >> 4; }
        var code = 0;
        var first = 0;
        var index = 0;
        for (let n in 1..MOST_BITS) {
            code |= input.bits >> n - 1 & 1;
            let count = counts[n];
            if (code - first < count) { input.skip(n); return signs[index + code - first]; }
            index += count;
            first = first + count << 1;
            code <<= 1;
        }
        throw damaged();
    }
}

// --- Vérifier ---

private method(int[]) crcTable() {
    let table: int[] = [];
    for (let i in 0..255) {
        var c = i;
        for (let bit in 0..<8) { c = if ((c & 1) == 1) 0xEDB88320 ^ c >> 1 else c >> 1; }
        table.push(c);
    }
    return table;
}

// CRC-32 : un nombre qui change si un seul octet change.
method(int) crc32(bytes: int[]) {
    let table = crcTable();
    var crc = 0xFFFFFFFF;
    for (let b in bytes) { crc = table[(crc ^ b) & 255] ^ crc >> 8; }
    return crc ^ 0xFFFFFFFF;
}

// --- Tests ---

private method(string) trip(bytes: int[]) {
    let small = deflate(bytes);
    return if (inflate(small, 0, bytes.length) == bytes) "${small.length}" else "différent";
}

test "compresse, puis retrouve" {
    check(trip([]) == "2" && trip([7]) == "3");
    let same: int[] = [];
    for (let i in 0..<100_000) { same.push(65); }
    check(trip(same).toInt()! < 150);
    seedRandom(5);
    let chance: int[] = [];
    for (let i in 0..<70_000) { chance.push(random(0..255)); }
    check(trip(chance).toInt()! <= 70_020);                 // rien à gagner, et presque rien à perdre
    let text = (("La mer est calme, ".alignLeft(40, '.')) + "\n").toBytes();
    let long: int[] = [];
    for (let i in 0..<3000) { long.pushAll(text); long.push(i & 255); }
    check(trip(long).toInt()! < long.length / 10);
}

test "refuse des données abîmées" {
    for (let bad in [[], [7], [5, 1, 0, 0, 0], [3, 0], [255, 255, 255]]) {
        var isRefused = false;
        try { inflate(bad, 0, 10); } catch (e: DeflateError) { isRefused = true; }
        check(isRefused);
    }
}

test "le nombre qui vérifie" { check(crc32("123456789".toBytes()) == 0xCBF43926 && crc32([]) == 0); }
