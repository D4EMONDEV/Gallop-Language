interface A {
    method nom();
    method(string) salut() { return ""; }
    method(int) age(x: int) { return x; }
    private method(string) cadre(t: string) { return t; }
}
interface B { method(string) salut() { return "b"; } method(string) f() { return ""; } method k(); }
interface D { method(int) f() { return 1; } method(int) k(); }
interface G { method(string) salut(); method(int) f(); }
class Conflit implements A, B { method nom() {} method k() {} } //! « A » et « B » donnent chacune un corps à « salut() » ; « Conflit » doit écrire le sien : override method(string) salut() { ... }
class Conflit2 implements A, B { method nom() {} method k() {} method(string) salut() { return ""; } } //! « A » donne déjà un corps à « salut() »
class Types implements B, D { method k() {} } //! « f() » renvoie « string » dans « B » et « int » dans « D » : une classe ne peut pas implémenter les deux | « k() » renvoie « int » dans l'interface « D », pas « void »
class Types2 implements G, B { method k() {} } //! « f() » renvoie « string » dans « B » et « int » dans « G » : une classe ne peut pas implémenter les deux
class Convient implements G, A { method nom() {} method(int) f() { return 1; } }
class Champ implements B { let salut: int = 1; method k() {} } //! « B » donne déjà une méthode « salut » à « Champ » ; ce champ doit porter un autre nom
interface Double { method h() {} method h(x: int) {} }
class Champ2 implements Double { var h: int = 1; } //! « Double » donne déjà une méthode « h » à « Champ2 »
class Permis implements A { let cadre: int = 1; method nom() {} }
class Rien implements A { method nom() {} }
method essai(a: A, r: Rien, g: G) {
    println(a.cadre("x")); //! « cadre » est « private » : seules les méthodes de « A » peuvent s'en servir
    println(r.cadre("x")); //! « Rien » n'a pas de méthode « cadre »
    let f = a.cadre; //! « cadre » est « private » : seules les méthodes de « A » peuvent s'en servir
    println(r.age("x")); //! argument « x » de « age » : « int » attendu, « string » reçu
    println(r.salut(1)); //! « salut() » attend 0 argument, 1 reçu
    println(g.age(1)); //! « G » n'a pas de méthode « age » ; pour appeler celle de « Convient »
}
method main() {}
