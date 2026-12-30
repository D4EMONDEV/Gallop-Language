// Dans une classe, une de ses méthodes ne cache celles du même nom, ailleurs, que si l'une des siennes attend autant d'arguments.
import noms_dehors.mesures;

method(int) somme(a: int, b: int) { return a + b; }
method(int) somme(a: int, b: int, c: int) { return a + b + c; }
method(string) aire() { return "aire()"; }

abstract class Forme {
    method(string) range(nom: string) { return "Forme.range(${nom})"; }
    static method(int) somme() { return somme(4, 5); }
    static method(int) min() { return min(8, 3) + max(1, 2); }
    static method start() { println(start(() => 12).wait()); }
    method(int) produit() { return 3; }
    static method(int) essai() { return produit(2); }
}

class Rond extends Forme {
    method(string) aire(a: int, b: int) { return "Rond.aire(${a}, ${b})"; }
    method(string) aire(a: int, b: int, c: int) { return "Rond.aire à trois"; }
    method montre() {
        println(range("coin"));                     // celle dont il hérite
        println(range(1, 2.5));                     // celle du fichier importé
        println(mesures.range(3, 0.5));
        println("${aire()}, ${aire(7)}, ${aire(1, 2)}, ${aire(1, 2, 3)}");
        println(somme() + somme(1, 2, 3));
        let f = () => aire(4);
        println(f());
        println(produit(5) + produit());
        println(garde());
        println([3, 1, 2].map(x => produit(x)));
    }
    method(string) garde() { return garde("a", "b"); }
}
method(int) produit(a: int) { return a * 10; }

interface Bruit {
    method(string) cri();
    method(string) cri(fois: int) { return cri() + cri("!", fois); }
}
class Chien implements Bruit { method(string) cri() { return "ouaf"; } }
method(string) cri(signe: string, fois: int) { return (1..fois).map(i => signe).join(""); }

enum Sens { Haut, Bas method(string) montre() { return montre(2) + montre(this, "?"); } }
method(string) montre(n: int) { return "n${n}"; }
method(string) montre(s: Sens, fin: string) { return "${s}${fin}"; }

struct Point { x: int; method(int) max() { return max(x, 10); } }

method(int) int[].somme() { return somme(this[0], this[1]) + max(1, 2) + max()!; }
method(string) string.aire() { return "${this} ${aire(this.length)}"; }

method main() {
    Rond { }.montre();
    println(Forme.somme());
    println(Forme.min());
    Forme.start();
    println(Forme.essai());
    println(Chien { }.cri(3));
    println(Sens.Bas.montre());
    println("${Point { x: 4 }.max()} ${Point { x: 40 }.max()}");
    println([5, 6].somme());
    println("abc".aire());
}
