// Des types génériques mal écrits, ou suivis de types qui ne conviennent pas.
class Pile<T> { var t: T[] = []; }
struct Paire<A, B> { a: A; b: B; }
struct Boucle<T> { suite: Boucle<T>; } //! la struct « Boucle<T> » se contient elle-même : sa taille serait infinie
struct Sac<T> { x: T; }
struct Sac2 { a: Sac<Sac2>; } //! la struct « Sac2 » se contient elle-même : sa taille serait infinie
class Double<T, T> { } //! deux types à choisir portent le nom « T »
class Nomme<Pile> { } //! « Pile » est déjà le nom d'un type ; donnez-en un autre à celui que l'on choisira plus tard, comme T
class Compteur<T> { static var n: int = 0; static let MAX = 3; static var liste: T[] = []; } //! « Compteur<T> » est générique : on ne saurait pas si « n » change pour toutes ses versions ou pour une seule ; seul « static let » est permis | « Compteur<T> » est générique : on ne saurait pas si « liste » change pour toutes ses versions ou pour une seule ; seul « static let » est permis
class Constante<T> { static let VIDE: T? = null; } //! une constante a toujours une valeur : son type ne peut pas être « T? »
class Agenda<K> { var m: int[K] = []; }
class Lien<T> { weak var x: T? = null; } //! une référence faible doit avoir un type de classe « T? »
class Sans<T> implements T { } //! « T » n'est pas une interface
struct Gros<T> { t: T[10000]; }
struct Couple<T> { a: T; b: T; }
method f1(x: Pile) { } //! « Pile » attend un type, comme dans Pile<int>
method f2(x: Pile<int, int>) { } //! « Pile<T> » attend 1 type, 2 donnés
method f3(x: Paire<int>) { } //! « Paire<A, B> » attend 2 types, 1 donné
method f4(x: Pile<Absent>) { } //! type inconnu « Absent »
method f5(x: Absent<int>) { } //! type inconnu « Absent »
method f6(x: Agenda<double>) { } //! une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « double »
method f7(x: Lien<int>) { }
method f8(x: Pile<void>) { } //! « void » n'est valide que comme type de retour
method f9(x: Couple<int[10000]>) { } //! la struct « Couple<int[10000]> » est trop grande : ses champs contiennent au plus 16384 valeurs en tout ; utilisez un tableau extensible
method f10<T>(x: T<int>) { } //! « T » n'attend aucun type entre « < » et « > »
method f11(x: DateTime<int>) { } //! « DateTime » n'attend aucun type entre « < » et « > »
method main() { }
