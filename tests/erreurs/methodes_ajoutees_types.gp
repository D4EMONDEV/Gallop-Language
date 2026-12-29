// À quel type une méthode peut s'ajouter, et sous quel nom.
class Pile<T> { let e: T[] = []; private var n: int = 0; method pose(x: T) { e.push(x); } }
class Rare extends Pile<int> { method f() { n = 1; println(n); } } //! « n » est « private » : seules les méthodes de « Pile » peuvent s'en servir. | « n » est « private » : seules les méthodes de « Pile » peuvent s'en servir.
enum Dir { Nord, Sud }

method(int) string.length() { return 1; } //! « string » a déjà un champ « length ». Solution : donne un autre nom à ta méthode.
method(int) string.trim() { return 1; } //! « string » a déjà une méthode « trim ». Solution : donne un autre nom à ta méthode.
method(int) int[].push() { return 1; } //! « int[] » a déjà une méthode « push ». Solution : donne un autre nom à ta méthode.
method(int) DateTime.year() { return 1; } //! « DateTime » a déjà un champ « year ». Solution : donne un autre nom à ta méthode.
method(int) DateTime.addDays(n: double) { return 1; } //! « DateTime » a déjà une méthode « addDays ». Solution : donne un autre nom à ta méthode.
method(int) Dir.Nord() { return 1; } //! « Dir » a déjà un cas « Nord ». Solution : donne un autre nom à ta méthode.
method(string) DateTime.toString() { return ""; } //! « toString » ne s'ajoute pas. Pourquoi : println ne la trouverait pas. Solution : donne-lui un autre nom.
method(string) Pile<int>.toString() { return ""; } //! « toString » ne s'ajoute pas. Pourquoi : println ne la trouverait pas. Solution : écris-la dans « Pile ».
method(int) T.a<T>() { return 1; } //! « T » serait n'importe quel type. Solution : dis auquel s'ajoute cette méthode, comme « T[] ».
method(int) (int) => bool.b() { return 1; } //! Aucune méthode ne s'ajoute à une fonction. Solution : donne-la plutôt en paramètre.
method(int) Exception.c() { return 1; } //! Je ne connais pas le type « Exception ». Solution : déclare la tienne, « exception Erreur { message: string; } ».
method(int) Inconnu.d() { return 1; } //! Je ne connais pas le type « Inconnu ».
method(int) void.e() { return 1; } //! « void » ne sert que comme type de retour d'une méthode.
method(int) int[].f() { return 1; }
method(int) int[].f() { return 2; } //! « int[].f() » existe déjà avec ces paramètres.
method(int) Pile.g() { return 2; } //! Il manque les types de « Pile ». Solution : pour toutes ses versions, écris « Pile<T>.g<T>(...) ».
method(int) string.println() { return 2; } //! « println » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method(int) Inconnu.trois() { return 3; } //! Je ne connais pas le type « Inconnu ».
method(int) string.trois() { return 3; }

// Une méthode dont le type est faux ne gêne pas les autres.
method main() {
    println("a".trois());
    println(12.trois());
    println("a".absente()); //! « string » n'a pas de méthode « absente ».
}
