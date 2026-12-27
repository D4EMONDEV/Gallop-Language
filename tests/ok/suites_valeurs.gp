// Une suite rangée dans une variable, un champ, une constante ou un paramètre.
let CASES = 0..9;
let LETTRES = 'a'..'e';
let TAILLE = 5;
let RANGS = 0..<TAILLE;
struct Zone { nom: string; lignes: int.. = 1..3; }
class Jeu { static let DE = 1..6; var limites: int..? = null; let colonnes: int..; }
method(string) dit(allowed: int..) { return "${allowed} (${allowed.length})"; }
method(int..) pair(n: int) { return 0..n by 2; }
method(bool) dans(r: char.., c: char) { return r.contains(c); }
method main() {
    let r = 0..9;
    println(r); println(r.length); println(r[3]); println(r.last()); println(r.contains(9)); println(r.contains(10));
    for (let i in r) { printf("${i} "); } println("");
    for (let i in 10..0 by -3) { printf("${i} "); } println("");
    let down = 10..0 by -3; println(down); for (let i in down) { printf("${i} "); } println(down.toArray());
    println((0..<10) == r); println((0..10 by 4) == (0..8 by 4));
    println(dit(1..120)); println(dit(CASES)); println(dit(pair(7)));
    println(CASES.map(i => i * 2)); println(RANGS.sum()); println((1..5).filter(i => i % 2 == 1)); println(LETTRES);
    for (let c in LETTRES) { printf(c); } println("");
    println(Zone { nom: "A" }); println(Zone { nom: "A" } == Zone { nom: "A", lignes: 1..<4 });
}
