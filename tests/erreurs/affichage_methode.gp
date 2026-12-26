// « toString » choisit le texte affiché : elle a une seule forme.
class C { method(int) toString() { return 1; } } //! « toString » donne le texte qu'affiche println ; elle s'écrit donc « method(string) toString() »
class D { private method(string) toString() { return ""; } } //! sans « static » ni « private »
struct E { static method(string) toString() { return ""; } } //! sans « static » ni « private »
enum F { G method toString() {} } //! elle s'écrit donc « method(string) toString() »
interface K { method(int) toString(); } //! elle s'écrit donc « method(string) toString() »
class H { method(string) toString() { return "${this}"; } } //! afficher « this » ici rappellerait « toString » sans fin
class I { method(string) toString() { return string(this); } } //! afficher « this » ici rappellerait « toString » sans fin
class J { method(string) toString(n: int) { return "n${n}"; } method(int) toString(a: string) { return 1; } }
interface L { method(string) toString(); }
class M implements L { } //! toString
struct N { x: int; method(string) toString() { return "${this.x}"; } method(string) deux() { return "${this}${this}"; } }

method main() {
    println(J { }); //! une valeur de type « J » ne peut pas être affichée ; ajoutez « method(string) toString() » à « J »
    println(N { x: 1 }.toString() + N { x: 2 }.deux());
}
