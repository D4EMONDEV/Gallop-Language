interface A {
    method nom();
    method(string) salut() { return ""; }
    method(int) age(x: int) { return x; }
    private method(string) cadre(t: string) { return t; }
}
interface B { method(string) salut() { return "b"; } method(string) f() { return ""; } method k(); }
interface D { method(int) f() { return 1; } method(int) k(); }
interface G { method(string) salut(); method(int) f(); }
class Conflit implements A, B { method nom() {} method k() {} } //! « A » et « B » donnent chacune un corps à « salut() » : je ne sais pas lequel choisir. Solution : écris celui de « Conflit », « override method(string) salut() { ... } ».
class Conflit2 implements A, B { method nom() {} method k() {} method(string) salut() { return ""; } } //! « A » donne déjà un corps à « salut() ». Solution : pour le remplacer, écris « override method ».
class Types implements B, D { method k() {} } //! Une classe ne peut pas implémenter « B » et « D » à la fois. Pourquoi : « f() » renvoie un « string » dans l'une, et renvoie un « int » dans l'autre. | Dans l'interface « D », « k() » renvoie un « int », et ici, elle ne renvoie rien.
class Types2 implements G, B { method k() {} } //! Une classe ne peut pas implémenter « B » et « G » à la fois. Pourquoi : « f() » renvoie un « string » dans l'une, et renvoie un « int » dans l'autre.
class Convient implements G, A { method nom() {} method(int) f() { return 1; } }
class Champ implements B { let salut: int = 1; method k() {} } //! « B » donne déjà une méthode « salut » à « Champ ». Solution : donne un autre nom à ce champ.
interface Double { method h() {} method h(x: int) {} }
class Champ2 implements Double { var h: int = 1; } //! « Double » donne déjà une méthode « h » à « Champ2 ». Solution : donne un autre nom à ce champ.
class Permis implements A { let cadre: int = 1; method nom() {} }
class Rien implements A { method nom() {} }
method essai(a: A, r: Rien, g: G) {
    println(a.cadre("x")); //! « cadre » est « private » : seules les méthodes de « A » peuvent s'en servir.
    println(r.cadre("x")); //! « Rien » n'a pas de méthode « cadre ».
    let f = a.cadre; //! « cadre » est « private » : seules les méthodes de « A » peuvent s'en servir.
    println(r.age("x")); //! Pour l'argument « x » de « age », j'attendais un « int », et tu donnes un « string ».
    println(r.salut(1)); //! « salut() » n'attend aucun argument, et tu en donnes 1.
    println(g.age(1)); //! « G » n'a pas de méthode « age ». Solution : pour appeler celle de « Convient », retrouve d'abord cette classe, « if (x is Convient(c)) { ... } ».
}
method main() {}
