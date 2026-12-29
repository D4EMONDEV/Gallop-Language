// --- Hasard --------------------------------------------------------------------------------------------
// xoshiro256++ : les mêmes tirages partout pour un même seedRandom. Sans lui, le système donne le point de départ. Ne convient pas pour un
// mot de passe.

private method(int) turn(x: int, n: int) { return x << n | x >>> (64 - n); }

private method startRandom(seed: int) {
    var x = seed;
    for (let i in 0..3) {                   // splitmix64 : deux nombres voisins donnent des suites sans rapport
        x += SCATTER;
        var z = x;
        z = (z ^ z >>> 30) * -4658895280553007687;
        z = (z ^ z >>> 27) * -7723592293110705685;
        poke(room() + RANDOM + i * 8, z ^ z >>> 31);
    }
    Engine.isRandomReady = true;
}

private method(int) nextRandom() {
    if (!Engine.isRandomReady) {
        fillRandom(room() + SCRATCH);
        startRandom(peek(room() + SCRATCH));
    }
    let a = peek(room() + RANDOM);
    let b = peek(room() + RANDOM + 8);
    let c = peek(room() + RANDOM + 16) ^ a;
    let d = peek(room() + RANDOM + 24);
    poke(room() + RANDOM, a ^ d ^ b);
    poke(room() + RANDOM + 8, b ^ c);
    poke(room() + RANDOM + 16, c ^ b << 17);
    poke(room() + RANDOM + 24, turn(d ^ b, 45));
    return turn(a + d, 23) + a;
}

// Un nombre de 0 à `last` compris, sans signe, tous aussi probables : ce qui dépasse est tiré de nouveau.
private method(int) randomTo(last: int) {
    let mask = -1 >>> (63 - highestOne(last | 1));
    while (true) {
        let x = nextRandom() & mask;
        if (!isBelow(last, x)) { return x; }
    }
}

// 64 bits que personne ne peut prévoir, même en connaissant les précédents : pour une clé.
private method(int) secretBits() {
    fillRandom(room() + SCRATCH);
    return peek(room() + SCRATCH);
}

// De 0 compris à 1 non compris.
private method(double) randomReal() { return double(nextRandom() >>> 11) * 1.1102230246251565e-16; }

private method(int) randomIn(first: int, last: int, step: int, isExclusive: bool, isLetter: bool, where: string) {
    let count = countSteps(first, last, step, isExclusive, where);
    if (count == 0 && (first != last || isExclusive)) {
        if (if (step > 0) first > last || isExclusive && first == last else first < last || isExclusive && first == last) {
            panic("« random » n'a rien à tirer dans une suite vide.", where);
        }
    }
    while (true) {
        let x = first + step * randomTo(count - 1);
        if (!isLetter || x < 0xD800 || x >= 0xE000) { return x; }       // le reste n'est pas des caractères
    }
}

private method shuffleList(list: int, size: int) {
    let data = peek(list + 32);
    for (let i in peek(list + 16) - 1..1 by -1) {
        let j = randomTo(i);
        if (i != j) { swapItems(data + i * size, data + j * size, size); }
    }
}
