// Les tests d'un programme qui se sert de l'héritage.
exception Vide { }
abstract class File {
    protected let valeurs: int[] = [];
    abstract method(int) sors();
    method entre(x: int) { valeurs.push(x); }
    method(int) taille() { return valeurs.length; }
}
class Pile extends File {
    override method(int) sors() {
        if (taille() == 0) { throw Vide { }; }
        return valeurs.pop();
    }
}
class Attente extends File {
    var sortis: int = 0;
    override method(int) sors() {
        if (taille() == 0) { throw Vide { }; }
        sortis++;
        return valeurs.removeAt(0);
    }
}
method(int) vide(f: File) {
    var total = 0;
    while (f.taille() > 0) { total = total * 10 + f.sors(); }
    return total;
}
method remplis(f: File) { for (let i in 1..3) { f.entre(i); } }
test "une pile rend le dernier" {
    let p = Pile { };
    remplis(p);
    check(vide(p) == 321);
}
test "une attente rend le premier" {
    let a = Attente { };
    remplis(a);
    check(vide(a) == 123);
    check(a.sortis == 3);
}
test "vide" {
    let f: File = Pile { };
    f.sors();
}
test "comparer un objet à sa classe parente" {
    let a = Attente { };
    let f: File = a;
    check(f == a);
    check(f != Pile { });
}
