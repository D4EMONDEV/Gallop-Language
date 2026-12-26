// Un programme peut donner à ses propres membres le nom d'une fonction de calcul : le sien passe devant.
import calcul_noms.outils;

method(int) max(a: int, b: int) { return 100; }
method log(texte: string) { println("[${texte}]"); }
struct floor { x: int; }
let ceil = 5;

class Pile {
    let t: int[] = [4, 9];
    static let min = 3;
    method(int) max() { return t.max() ?? 0; }
    method(int) abs() { return 5; }
    method voir() { println("${max()} ${abs()} ${min(8, 6)} ${min} ${sqrt(16)}"); }
    static method(int) round(x: int) { return x + 1; }
    static method essai() { println(round(3)); }
}

method main() {
    println(max(1, 2));
    log("bonjour");
    println("${floor { x: 1 }} ${ceil}");
    Pile { }.voir();
    Pile.essai();
    println(tan(1));                        // celle de « outils »
    println(cos(0));                        // celle de « outils » est « private »
    println(melange(3));
    let sin = 3;                            // une variable qui n'est pas une fonction ne cache rien
    println(sin(sin - 3));
    let atan: (int) => int = x => x * 2;    // une fonction, si
    println(atan(4));
    let abs = abs(-7);
    println(abs);
    println(PI);
    if (true) { let PI = 3; println(PI); }
}
