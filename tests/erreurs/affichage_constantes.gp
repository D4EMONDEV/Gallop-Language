// Le texte d'une constante est connu d'avance : aucun « toString » ne peut y servir.
class Chien { let nom: string; }
enum Dir { Nord, Sud method(string) toString() { return "vers le ${if (this == Dir.Nord) "nord" else "sud"}"; } }
enum Forme { Vide, Boite(c: Chien) }
enum Simple { Un, Deux(n: int[]) }
let BON = "${Simple.Un}";
let DIR = "${Dir.Nord}"; //! Une constante ne peut pas appeler « toString » de « Dir ». Pourquoi : elle est calculée avant de lancer le programme.
let DIRS: Dir[2] = [Dir.Nord, Dir.Sud];
let TOUTES = string(DIRS); //! Une constante ne peut pas appeler « toString » de « Dir ». Pourquoi : elle est calculée avant de lancer le programme.
let FORME = "${Forme.Vide}"; //! Je ne sais pas afficher un « Forme ». Pourquoi : la donnée « c » de « Boite » est de type « Chien ». Solution : ajoute « method(string) toString() » à « Chien ».
class R { static var s: string = "${Dir.Sud}"; } //! La valeur de départ d'un « static var » ne peut pas appeler « toString » de « Dir ». Pourquoi : elle est calculée avant de lancer le programme.

method main() { println("${BON}${DIRS}"); }
