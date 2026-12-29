// Les suites rangées dans une variable : let cases = 0..9;. Ce fichier s'ajoute à un programme qui en a, et lui seul peut donner de tels noms à
// ses struct. Une suite n'a qu'une écriture : 0..<10 devient 0..9, et 0..10 by 4 devient 0..8 by 4. Deux suites des mêmes nombres sont donc
// égales. Vide, elle est toujours 1..0.

// Une suite de nombres, comme 0..9 ou 100..0 by -10. Elle ne change pas.
struct int.. {
    let length: int;                // combien de nombres elle contient
    private let from: int = 1;
    private let to: int = 0;        // le dernier, celui qu'elle atteint vraiment
    private let stride: int = 1;

    // Ce nombre en fait-il partie ? Dans 0..10 by 5, il n'y a que 0, 5 et 10.
    method(bool) contains(n: int) {
        if (length == 0 || n < min(from, to) || n > max(from, to)) { return false; }
        return stride is 1 or -1 || from + stride * gp_steps(from, n, stride) == n;
    }

    // Le dernier nombre ; arrête le programme si la suite est vide.
    method(int) last() { return lastAt(""); }

    // Un tableau de ses nombres, que l'on peut ensuite changer.
    method(int[]) toArray() {
        let all: int[] = [];
        if (length > 0) { all.pushAll(from..to by stride); }
        return all;
    }

    // 0..9, ou 100..0 by -10
    method(string) toString() { return "${from}..${to}${if (stride == 1) "" else " by ${stride}"}"; }

    private method(int) at(i: int, where: string) {
        if (i < 0 || i >= length) { gp_panic(gp_no_value(i, length), where); }
        return from + stride * i;
    }

    private method(int) lastAt(where: string) {
        if (length == 0) { gp_panic("Une suite vide n'a pas de dernière valeur.", where); }
        return to;
    }

    private method(int) drawn(where: string) {
        if (length == 0) { gp_panic("« random » n'a rien à tirer dans une suite vide.", where); }
        return from + stride * random(0..<length);
    }

    // Combien de ses nombres viennent avant cette limite.
    private method(int) countBefore(limit: int) {
        if (length == 0 || (if (stride > 0) from >= limit else from <= limit)) { return 0; }
        return min(length, gp_steps(from, if (stride > 0) limit - 1 else limit + 1, stride) + 1);
    }
}

// Une suite de caractères, comme 'a'..'z'. Elle ne change pas.
struct char.. {
    let length: int;                // combien de caractères elle contient
    private let codes: int.. = int.. { length: 0 };     // de U+D800 à U+DFFF, ce ne sont pas des caractères : on les saute

    // Ce caractère en fait-il partie ?
    method(bool) contains(c: char) { return codes.contains(int(c)); }

    // Le dernier caractère ; arrête le programme si la suite est vide.
    method(char) last() { return lastAt(""); }

    // Un tableau de ses caractères, que l'on peut ensuite changer.
    method(char[]) toArray() {
        let all: char[] = [];
        for (let i in 0..<length) { all.push(at(i, "")); }
        return all;
    }

    // 'a'..'z', ou 'a'..'z' by 2
    method(string) toString() {
        if (length == 0) { return "'b'..'a'"; }
        let quoted = "${[at(0, ""), last()]}";        // ['a', 'z']
        let half = quoted.split("', '");
        return if (half.length != 2) quoted else "${half[0].substring(1)}'..'${half[1].substring(0, half[1].length - 1)}${if (codes.stride == 1) "" else " by ${codes.stride}"}";
    }

    private method(char) at(i: int, where: string) {
        if (i < 0 || i >= length) { gp_panic(gp_no_value(i, length), where); }
        let skipped = codes.length - length;
        return char(codes.at(if (skipped > 0 && i >= codes.countBefore(if (codes.stride > 0) 0xD800 else 0xDFFF)) i + skipped else i, where));
    }

    private method(char) lastAt(where: string) {
        if (length == 0) { gp_panic("Une suite vide n'a pas de dernière valeur.", where); }
        return at(length - 1, where);
    }

    private method(char) drawn(where: string) {
        if (length == 0) { gp_panic("« random » n'a rien à tirer dans une suite vide.", where); }
        return at(random(0..<length), where);
    }
}

private method(string) gp_no_value(i: int, length: int) {
    return "La place ${i} n'existe pas : ${if (length == 0) "cette suite est vide" else "cette suite a ${length} valeur${if (length > 1) "s" else ""}, et la dernière place est ${length - 1}"}.";
}

// Combien de pas pour aller de `from` à `to`, ou juste avant, dans le sens de `stride`. L'écart peut dépasser le plus grand int : ses 64 bits se
// lisent alors sans signe.
private method(int) gp_steps(from: int, to: int, stride: int) {
    let gap = if (stride > 0) to - from else from - to;
    let size = if (stride > 0) stride else -stride;
    if (size == 1 || gap >= 0 && size > 0) { return gap / size; }
    if (size < 0) { return if (gap < 0) 1 else 0; }             // le plus petit int, dont le contraire n'existe pas
    let half = (gap >>> 1) / size * 2;
    let rest = gap - half * size;
    return if (rest < 0 || rest >= size) half + 1 else half;
}

// first..last by step, ou first..<last by step.
private method(int..) gp_new_range(first: int, last: int, step: int, isExclusive: bool, where: string) {
    if (step == 0) { gp_panic("Le pas d'une suite ne peut pas être 0.\nPourquoi : elle n'avancerait jamais.", where); }
    if ((if (step > 0) first > last else first < last) || isExclusive && first == last) { return int.. { length: 0, from: 1, to: 0, stride: 1 }; }
    let steps = gp_steps(first, if (!isExclusive) last else if (step > 0) last - 1 else last + 1, step);
    let isHuge = steps < 0 || steps == 9223372036854775807;     // plus de nombres qu'un int ne sait en compter
    return int.. { length: if (isHuge) 9223372036854775807 else steps + 1, from: first, to: first + step * steps, stride: if (steps == 0) 1 else step };
}

private method(char..) gp_new_letters(first: char, last: char, step: int, isExclusive: bool, where: string) {
    let codes = gp_new_range(int(first), int(last), step, isExclusive, where);
    let low = codes.countBefore(if (codes.stride > 0) 0xD800 else 0xDFFF);
    let high = codes.countBefore(if (codes.stride > 0) 0xE000 else 0xD7FF);
    if (high == low || high < codes.length) { return char.. { length: codes.length - high + low, codes: codes }; }
    return char.. { length: low, codes: gp_new_range(codes.from, codes.at(low - 1, where), codes.stride, false, where) };     // elle finissait parmi eux
}
