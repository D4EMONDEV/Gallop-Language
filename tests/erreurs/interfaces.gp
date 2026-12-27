import interfaces.voisin;

interface A { method f(); method(int) g(x: int); }
interface B { method h(); }
interface C { method(string) f(); method k(x: Absent); method f(); } //! type inconnu « Absent » | « f() » est déjà définie avec ces paramètres ; le type de retour ne suffit pas à distinguer deux surcharges
class SansRien implements A { } //! il manque à « SansRien » ce que demande « A » : method f(), method(int) g(x: int)
class Resultat implements A {
    method f() {}
    method(string) g(x: int) { return ""; } //! « g(int) » renvoie « int » dans l'interface « A », pas « string »
}
class Params implements B, A { //! il manque à « Params » ce que demande « A » : method(int) g(x: int)
    method f() {}
    method h() {}
    method(int) g(x: string) { return 1; }
}
class Prive implements B {
    private method h() {} //! « B » demande cette méthode : elle ne peut pas être « private »
}
class Double implements B, B { method h() {} } //! « B » est déjà écrite dans cette liste
class Autre { }
class Prolonge implements Autre { } //! « Autre » n'est pas une interface ; pour hériter d'une classe, écrivez « extends »
class Inconnu implements Zut { } //! type inconnu « Zut »
class Deux implements A, C {
    method f() {} //! « f() » renvoie « string » dans l'interface « C », pas « void »
    method(int) g(x: int) { return x; }
}
class Loin implements Cachee, Voisine { } //! type inconnu « Cachee » ; ce nom est « private » dans interfaces/voisin.gp | il manque à « Loin » ce que demande « Voisine » : method bonjour()
struct P { x: int; }
class Struct implements P { } //! « P » n'est pas une interface
class Faute implements B { method h(x: Absent) {} } //! type inconnu « Absent »
let E = 3;
class Constante implements E { } //! « E » est une constante, pas un type
let G: B = Prive { }; //! une constante est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs, pas « B »
method main() { }
