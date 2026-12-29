// « toString » choisit le texte affiché : elle a une seule forme.
class C { method(int) toString() { return 1; } } //! « toString » donne le texte qu'affiche println : elle se voit de partout. Solution : écris « method(string) toString() », sans « static » ni « private ».
class D { private method(string) toString() { return ""; } } //! « toString » donne le texte qu'affiche println : elle se voit de partout. Solution : écris « method(string) toString() », sans « static » ni « private ».
struct E { static method(string) toString() { return ""; } } //! « toString » donne le texte qu'affiche println : elle se voit de partout. Solution : écris « method(string) toString() », sans « static » ni « private ».
enum F { G method toString() {} } //! « toString » donne le texte qu'affiche println : elle se voit de partout. Solution : écris « method(string) toString() », sans « static » ni « private ».
interface K { method(int) toString(); } //! « toString » donne le texte qu'affiche println : elle se voit de partout. Solution : écris « method(string) toString() », sans « static » ni « private ».
class H { method(string) toString() { return "${this}"; } } //! Afficher « this » ici rappellerait « toString » sans fin. Solution : affiche plutôt ses champs.
class I { method(string) toString() { return string(this); } } //! Afficher « this » ici rappellerait « toString » sans fin. Solution : affiche plutôt ses champs.
class J { method(string) toString(n: int) { return "n${n}"; } method(int) toString(a: string) { return 1; } }
interface L { method(string) toString(); }
class M implements L { } //! Il manque à « M » ce que demande « L » : « method(string) toString() ».
struct N { x: int; method(string) toString() { return "${this.x}"; } method(string) deux() { return "${this}${this}"; } }

method main() {
    println(J { }); //! Je ne sais pas afficher un « J ». Solution : ajoute « method(string) toString() » à « J ».
    println(N { x: 1 }.toString() + N { x: 2 }.deux());
}
