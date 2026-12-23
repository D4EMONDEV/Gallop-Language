struct A { b: B; }
struct B { a: A; } //! se contient elle-même
struct C { c: C; } //! se contient elle-même
class D { var d: D?; var d: int; } //! a déjà un champ « d »
class D { } //! est déjà défini
class E { weak var x: int; weak let y: E?; } //! doit avoir un type de classe | doit être « var »
class F { var a: int = this.b; var b: int = a; } //! « this » n'existe que | nom inconnu « a »
class G { var x: int; method x() {} } //! a déjà un champ « x »

method f(a: int) {}
method(int) f(b: int) { return 1; } //! le type de retour ne suffit pas
method g(a: int, a: int) {} //! deux paramètres portent le nom
method printf(a: int) {} //! méthode intégrée
method A() {} //! est déjà le nom d'un type
method(string) main(a: int) { return ""; } //! ne prend aucun paramètre, ou un seul : main(args: string[]) | « main » renvoie
