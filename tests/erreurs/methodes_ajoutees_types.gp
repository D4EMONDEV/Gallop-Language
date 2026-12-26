// À quel type une méthode peut s'ajouter, et sous quel nom.
class Pile<T> { let e: T[] = []; private var n: int = 0; method pose(x: T) { e.push(x); } }
class Rare extends Pile<int> { method f() { n = 1; println(n); } } //! « n » est « private » : seules les méthodes de « Pile » peuvent s'en servir | « n » est « private » : seules les méthodes de « Pile » peuvent s'en servir
enum Dir { Nord, Sud }

method(int) string.length() { return 1; } //! « string » a déjà un champ « length » ; donnez un autre nom à votre méthode
method(int) string.trim() { return 1; } //! « string » a déjà une méthode « trim » ; donnez un autre nom à votre méthode
method(int) int[].push() { return 1; } //! « int[] » a déjà une méthode « push » ; donnez un autre nom à votre méthode
method(int) DateTime.year() { return 1; } //! « DateTime » a déjà un champ « year » ; donnez un autre nom à votre méthode
method(int) DateTime.addDays(n: double) { return 1; } //! « DateTime » a déjà une méthode « addDays » ; donnez un autre nom à votre méthode
method(int) Dir.Nord() { return 1; } //! « Dir » a déjà un cas « Nord » ; donnez un autre nom à votre méthode
method(string) DateTime.toString() { return ""; } //! « toString » ne s'ajoute pas : println ne la trouverait pas ; donnez-lui un autre nom
method(string) Pile<int>.toString() { return ""; } //! « toString » ne s'ajoute pas : println ne la trouverait pas ; écrivez-la dans « Pile »
method(int) T.a<T>() { return 1; } //! « T » serait n'importe quel type ; dites auquel s'ajoute cette méthode, comme « T[] »
method(int) (int) => bool.b() { return 1; } //! aucune méthode ne s'ajoute à une fonction ; donnez-la plutôt en paramètre
method(int) Exception.c() { return 1; } //! type inconnu « Exception »
method(int) Inconnu.d() { return 1; } //! type inconnu « Inconnu »
method(int) void.e() { return 1; } //! « void » n'est valide que comme type de retour
method(int) int[].f() { return 1; }
method(int) int[].f() { return 2; } //! « int[].f() » est déjà définie avec ces paramètres
method(int) Pile.g() { return 2; } //! « Pile » attend des types ; pour toutes ses versions, écrivez Pile<T>.g<T>(...)
method(int) string.println() { return 2; } //! « println » est une méthode intégrée et ne peut pas être redéfinie
method(int) Inconnu.trois() { return 3; } //! type inconnu « Inconnu »
method(int) string.trois() { return 3; }

// Une méthode dont le type est faux ne gêne pas les autres.
method main() {
    println("a".trois());
    println(12.trois());
    println("a".absente()); //! « string » n'a pas de méthode « absente »
}
