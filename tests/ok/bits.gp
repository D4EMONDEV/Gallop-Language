// Les opérateurs sur les bits : & | ^ ~ << >> >>>, sur les int, et & | ^ sur les bool.
let LIRE = 0b001;
let ECRIRE = 0b010;
let LANCER = 1 << 2;
let TOUT = LIRE | ECRIRE | LANCER;
let SANS_ECRIRE = TOUT & ~ECRIRE;
let MASQUE = (1 << 16) - 1;
let SIGNE = 1 << 63;
let CASES: int[8] = [0; 1 << 3];
let SEUL = true ^ false;
let AUCUN = true & false | false;
let BORDS: int[8] = [1 << 64, -1 >> 64, -1 >>> 64, -1 >>> 63, -8 >> 1, -8 >>> 1, ~0, ~-1];

let CHOIX = if (true ^ true | false) "un" else if (!(true & false)) "deux" else "trois";

enum Droit { Lire, Ecrire, Lancer }

class Pile<T> {
    let elements: T[] = [];
    method pose(e: T) { elements.push(e); }
    method(T) haut() { return elements[elements.length - 1]; }
}

class Compteur {
    var bits: int = 0;
    static var appels: int = 0;
    let cases: int[] = [0, 0];
    method(int) valeur() { appels++; return bits; }
}

// La même chose, un bit après l'autre, sans aucun de ces opérateurs.
method(int) bit(n: int, i: int) {
    var x = n;
    for (let k in 0..<i) { let reste = (x % 2 + 2) % 2; x = (x - reste) / 2; }
    return (x % 2 + 2) % 2;
}
method(int) compose(f: (int) => int) {
    var total = 0;
    var poids = 1;
    for (let i in 0..63) { if (f(i) == 1) { total += poids; } poids = wrap(poids * 2); }
    return total;
}

method verifie(nom: string, juste: bool, a: int, b: int) {
    if (!juste) { println("${nom} est faux pour ${a} et ${b}"); exit(1); }
}

method compare(a: int, b: int) {
    let x: int[] = [];
    let y: int[] = [];
    for (let i in 0..63) { x.push(bit(a, i)); y.push(bit(b, i)); }
    verifie("&", a & b == compose(i => x[i] * y[i]), a, b);
    verifie("|", a | b == compose(i => max(x[i], y[i])), a, b);
    verifie("^", a ^ b == compose(i => abs(x[i] - y[i])), a, b);
    verifie("~", ~a == compose(i => 1 - x[i]), a, b);
    verifie("countBits", a.countBits() == x.sum(), a, b);
    verifie("lowestBit", (a.lowestBit() ?? 64) == (x.indexOf(1) ?? 64), a, b);
    var base2 = "";
    var debut = false;
    for (let i in 63..0 by -1) { if (x[i] == 1) { debut = true; } if (debut || i == 0) { base2 += string(x[i]); } }
    verifie("toBinary", a.toBinary() == base2, a, b);
    let n = (b % 70 + 70) % 70;
    verifie("<<", a << n == compose(i => if (i - n >= 0) x[i - n] else 0), a, b);
    verifie(">>", a >> n == compose(i => x[min(i + n, 63)]), a, b);
    verifie(">>>", a >>> n == compose(i => if (i + n > 63) 0 else x[i + n]), a, b);
}

method(bool) dit(nom: string, valeur: bool) { printf("${nom} "); return valeur; }
method(int) donne(n: int) { printf("${n} "); return n; }

// Un test sur les deux à la fois suffit à prouver qu'ils ne sont pas null.
method(int) prouve(texte: string?, nombre: int?) {
    if ((texte != null) & (nombre != null)) { return texte.length + nombre; }
    if ((texte == null) | (nombre == null)) { return -1; }
    return texte.length * nombre;
}

method main() {
    println("${LIRE} ${ECRIRE} ${LANCER} ${TOUT} ${SANS_ECRIRE} ${MASQUE} ${SIGNE} ${CASES.length} ${SEUL} ${AUCUN}");
    println(BORDS);

    // Les priorités : * + << & ^ | puis les comparaisons, puis && et ||.
    let n = 6;
    println(n & 1 == 0);
    println(n & 2 != 0 && n | 1 == 7);
    println(1 << n + 1);
    println(1 | 2 ^ 3 & 4 << 1);
    println((1 | (2 ^ (3 & (4 << 1)))));
    println(7 - 2 & 3 * 2);
    println(-1 >>> 60 >> 1);
    println(-n >> 1);
    println(~n & 0xFF);
    println(- ~n);
    println(~~n == n && !(n & 4 == 0));
    println(64 >> 2 >> 1);
    println(2 << 3 << 1);
    let peut: int? = null;
    println(peut ?? 5 & 3);
    println(n > 3 & 1);

    // Une couleur, dans les deux sens.
    let couleur = 0x0A80FF;
    let rouge = couleur >> 16 & 0xFF;
    let vert = couleur >> 8 & 0xFF;
    let bleu = couleur & 0xFF;
    println("${rouge} ${vert} ${bleu} ${(rouge << 16 | vert << 8 | bleu) == couleur} #${couleur.toHex(6)}");

    // Sur place.
    var droits = 0;
    droits |= LIRE;
    droits |= ECRIRE;
    println(droits);
    droits &= ~ECRIRE;
    println(droits);
    droits ^= TOUT;
    println(droits);
    droits <<= 4;
    println(droits);
    droits >>= 2;
    println(droits);
    droits = -droits;
    droits >>>= 60;
    println(droits);
    var decale = 1;
    droits<<=decale;droits>>=decale;droits>>>=decale;
    println(droits);
    let c = Compteur { };
    c.bits |= 5;
    c.cases[c.valeur() & 1] |= 1 << 3;
    c.cases[1] ^= 1;
    Compteur.appels <<= 3;
    println("${c.bits} ${c.cases} ${Compteur.appels}");
    var oui = true;
    oui &= n > 3;
    println(oui);
    oui ^= true;
    println(oui);
    oui |= n > 3;
    println(oui);

    // Entre deux bool, les deux côtés sont toujours calculés, de gauche à droite.
    println(dit("a", false) & dit("b", true));
    println(dit("a", true) | dit("b", false));
    println(dit("a", true) ^ dit("b", true));
    println(dit("a", false) && dit("b", true));
    println(donne(12) & donne(10) | donne(1) << donne(5));
    println("${prouve("Épona", 3)} ${prouve(null, 3)} ${prouve("Épona", null)}");

    // Une taille calculée, et des décalages écrits qui font tout sortir.
    let huit: int[8] = [n; ~-9];
    let seize: int[16] = [0; 1 << 4];
    println("${huit.sum()} ${seize.length} ${CHOIX} ${n << 64} ${n << 63} ${-n >> 64} ${-n >>> 64} ${n >> 100} ${n << 0}");

    // « >> » ferme aussi deux types.
    let piles = Pile<Pile<int>> { };
    piles.pose(Pile<int> { });
    piles.haut().pose(256 >> 3);
    let trois: Pile<Pile<Pile<int>>>? = null;
    println("${piles.haut().haut() >> 1} ${trois == null}");
    let f: (int) => int = x => x >> 1;
    println(f(9) << 1);
    println([1, 2, 3].map(x => 1 << x));
    let a = 100; let b = 7; let d = 2;
    println(a > b >> d);
    println(a < b >> (d));
    println(a >> d > b);
    println(a >= b == (a >> d >= b));

    // Les méthodes.
    println("${10.toBinary()} ${10.toBinary(8)} ${255.toHex()} ${255.toHex(6)} ${0.toBinary()} ${0.toHex(4)} ${1000.toHex(1)} ${5.toBinary(-3)}");
    println((-1).toHex());
    println((-2).toBinary());
    println(SIGNE.toHex());
    println("${0b1011.countBits()} ${0.countBits()} ${(-1).countBits()} ${SIGNE.countBits()}");
    println("${0b1000.lowestBit()!} ${0.lowestBit() == null} ${(-1).lowestBit()!} ${SIGNE.lowestBit()!} ${(96).lowestBit() ?? -1}");
    println(0xFF.toBinary().length + (0xFE.countBits()));
    println("${couleur.toHex().toUpper()}|${couleur.toBinary().alignRight(26)}|");

    // Les bits de chaque droit, d'après l'enum.
    var masque = 0;
    for (let droit in [Droit.Lire, Droit.Lancer]) { masque |= 1 << (match (droit) { Lire => 0; Ecrire => 1; Lancer => 2; }); }
    println(match (masque) { LIRE => "lire"; SANS_ECRIRE => "sans écrire"; else => "autre"; });

    // Les bords, puis beaucoup de nombres au hasard.
    let bords = [0, 1, -1, 2, -2, 63, 64, 65, 255, 256, SIGNE, SIGNE + 1, ~SIGNE, 0x5555555555555555, 1 << 62, -(1 << 62)];
    for (let x in bords) { for (let y in bords) { compare(x, y); } }
    seedRandom(7);
    for (let i in 1..300) { compare(random(SIGNE..~SIGNE) >> random(0..63), random(SIGNE..~SIGNE) >> random(0..63)); }
    println("fini");
}
