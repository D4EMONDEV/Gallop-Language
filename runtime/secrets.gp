// Les empreintes et les clés. Ce fichier s'ajoute à un programme qui utilise sha256 ou randomKey.

extern "engine" {
    private method(int) gp_secret_bits();
}

// L'empreinte SHA-256 de ces octets, en 64 chiffres hexadécimaux. Deux contenus différents n'ont jamais la même : elle dit si un fichier est bien
// celui que l'on attend.
method(string) sha256(bytes: int[]) {
    let sum = Sha256 { };
    let whole = bytes.length / 64 * 64;
    for (let at in 0..<whole by 64) { sum.add(bytes, at); }
    let end = bytes.slice(whole);
    end.push(0x80);
    while (end.length % 64 != 56) { end.push(0); }
    end.pushInt(8 * bytes.length, 8);
    for (let at in 0..<end.length by 64) { sum.add(end, at); }
    return sum.state.map(n => n.toHex().alignRight(8, '0')).join("");
}

// Celle d'un texte.
method(string) sha256(text: string) { return sha256(text.toBytes()); }

// Une clé que personne ne peut deviner : 43 lettres et chiffres, tirés par le système. seedRandom n'y change rien.
method(string) randomKey() {
    let letters: string[] = [];
    while (letters.length < 43) {
        var bits = gp_secret_bits();
        for (let i in 0..<10) {
            let n = bits & 63;
            if (n < 62 && letters.length < 43) { letters.push(string(KEY_LETTERS[n])); }     // toutes les lettres ont ainsi la même chance
            bits >>>= 6;
        }
    }
    return letters.join("");
}

private let KEY_LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";

private let SHA_STEPS = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];

private class Sha256 {
    let state: int[] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
    private let words: int[] = [];

    // Les 64 octets qui commencent là.
    method add(bytes: int[], at: int) {
        words.clear();
        for (let i in 0..<16) { words.push(bytes.intAt(at + 4 * i, 4)); }
        for (let i in 16..<64) {
            let x = words[i - 15];
            let y = words[i - 2];
            words.push(words[i - 16] + (turned(x, 7) ^ turned(x, 18) ^ x >> 3) + words[i - 7] + (turned(y, 17) ^ turned(y, 19) ^ y >> 10) & 0xFFFFFFFF);
        }
        var a = state[0]; var b = state[1]; var c = state[2]; var d = state[3];
        var e = state[4]; var f = state[5]; var g = state[6]; var h = state[7];
        for (let i in 0..<64) {
            let one = h + (turned(e, 6) ^ turned(e, 11) ^ turned(e, 25)) + (e & f ^ ~e & g) + SHA_STEPS[i] + words[i];
            let two = (turned(a, 2) ^ turned(a, 13) ^ turned(a, 22)) + (a & b ^ a & c ^ b & c);
            h = g; g = f; f = e;
            e = d + one & 0xFFFFFFFF;
            d = c; c = b; b = a;
            a = one + two & 0xFFFFFFFF;
        }
        for (let i, n in [a, b, c, d, e, f, g, h]) { state[i] = state[i] + n & 0xFFFFFFFF; }
    }

    // Les 32 bits de x, tournés vers la droite.
    private static method(int) turned(x: int, n: int) { return x >> n | x << 32 - n & 0xFFFFFFFF; }
}
