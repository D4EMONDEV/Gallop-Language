// Des types génériques mal écrits, ou suivis de types qui ne conviennent pas.
class Pile<T> { var t: T[] = []; }
struct Paire<A, B> { a: A; b: B; }
struct Boucle<T> { suite: Boucle<T>; } //! La struct « Boucle<T> » se contient elle-même. Pourquoi : sa taille serait infinie. Solution : utilise une classe.
struct Sac<T> { x: T; }
struct Sac2 { a: Sac<Sac2>; } //! La struct « Sac2 » se contient elle-même. Pourquoi : sa taille serait infinie. Solution : utilise une classe.
class Double<T, T> { } //! Deux types à choisir s'appellent « T ».
class Nomme<Pile> { } //! « Pile » est déjà le nom d'un type. Solution : donne un autre nom à celui que l'on choisira plus tard, comme « T ».
class Compteur<T> { static var n: int = 0; static let MAX = 3; static var liste: T[] = []; } //! « Compteur<T> » est générique : je ne saurais pas si « n » change pour toutes ses versions ou pour une seule. Solution : utilise « static let ». | « Compteur<T> » est générique : je ne saurais pas si « liste » change pour toutes ses versions ou pour une seule. Solution : utilise « static let ».
class Constante<T> { static let VIDE: T? = null; } //! Une constante a toujours une valeur : son type ne peut pas être « T? ».
class Agenda<K> { var m: int[K] = []; }
class Lien<T> { weak var x: T? = null; } //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».
class Sans<T> implements T { } //! « T » n'est pas une interface.
struct Gros<T> { t: T[10000]; }
struct Couple<T> { a: T; b: T; }
method f1(x: Pile) { } //! « Pile » attend un type. Solution : écris par exemple « Pile<int> ».
method f2(x: Pile<int, int>) { } //! « Pile<T> » attend 1 type, et tu en donnes 2.
method f3(x: Paire<int>) { } //! « Paire<A, B> » attend 2 types, et tu en donnes 1.
method f4(x: Pile<Absent>) { } //! Je ne connais pas le type « Absent ».
method f5(x: Absent<int>) { } //! Je ne connais pas le type « Absent ».
method f6(x: Agenda<double>) { } //! Un « double » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
method f7(x: Lien<int>) { }
method f8(x: Pile<void>) { } //! « void » ne sert que comme type de retour d'une méthode.
method f9(x: Couple<int[10000]>) { } //! La struct « Couple<int[10000]> » est trop grande : ses champs contiennent au plus 16384 valeurs en tout. Solution : utilise un tableau extensible.
method f10<T>(x: T<int>) { } //! « T » n'attend aucun type entre « < » et « > ».
method f11(x: DateTime<int>) { } //! « DateTime » n'attend aucun type entre « < » et « > ».
method main() { }
