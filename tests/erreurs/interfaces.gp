import interfaces.voisin;

interface A { method f(); method(int) g(x: int); }
interface B { method h(); }
interface C { method(string) f(); method k(x: Absent); method f(); } //! Je ne connais pas le type « Absent ». | « f() » existe déjà avec ces paramètres. Pourquoi : le type de retour ne suffit pas à distinguer deux méthodes.
class SansRien implements A { } //! Il manque à « SansRien » ce que demande « A » : « method f() », « method(int) g(x: int) ».
class Resultat implements A {
    method f() {}
    method(string) g(x: int) { return ""; } //! Dans l'interface « A », « g(int) » renvoie un « int », et ici, elle renvoie un « string ».
}
class Params implements B, A { //! Il manque à « Params » ce que demande « A » : « method(int) g(x: int) ».
    method f() {}
    method h() {}
    method(int) g(x: string) { return 1; }
}
class Prive implements B {
    private method h() {} //! « B » demande cette méthode : elle ne peut pas être « private ».
}
class Double implements B, B { method h() {} } //! « B » est déjà dans cette liste.
class Autre { }
class Prolonge implements Autre { } //! « Autre » n'est pas une interface, mais une classe. Solution : pour en hériter, écris « extends ».
class Inconnu implements Zut { } //! Je ne connais pas le type « Zut ».
class Deux implements A, C {
    method f() {} //! Dans l'interface « C », « f() » renvoie un « string », et ici, elle ne renvoie rien.
    method(int) g(x: int) { return x; }
}
class Loin implements Cachee, Voisine { } //! Je ne connais pas le type « Cachee ». Pourquoi : ce nom est « private » dans interfaces/voisin.gp. | Il manque à « Loin » ce que demande « Voisine » : « method bonjour() ».
struct P { x: int; }
class Struct implements P { } //! « P » n'est pas une interface.
class Faute implements B { method h(x: Absent) {} } //! Je ne connais pas le type « Absent ».
let E = 3;
class Constante implements E { } //! « E » est une constante, pas un type.
let G: B = Prive { }; //! Une constante ne contient pas de « B ». Pourquoi : c'est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs.
method main() { }
