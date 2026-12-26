// Le texte d'une constante est connu d'avance : aucun « toString » ne peut y servir.
class Chien { let nom: string; }
enum Dir { Nord, Sud method(string) toString() { return "vers le ${if (this == Dir.Nord) "nord" else "sud"}"; } }
enum Forme { Vide, Boite(c: Chien) }
enum Simple { Un, Deux(n: int[]) }
let BON = "${Simple.Un}";
let DIR = "${Dir.Nord}"; //! elle ne peut pas appeler « toString » de « Dir »
let DIRS: Dir[2] = [Dir.Nord, Dir.Sud];
let TOUTES = string(DIRS); //! elle ne peut pas appeler « toString » de « Dir »
let FORME = "${Forme.Vide}"; //! une valeur de type « Forme » ne peut pas être affichée : la donnée « c » de « Boite » est de type « Chien » ; ajoutez
class R { static var s: string = "${Dir.Sud}"; } //! elle ne peut pas appeler « toString » de « Dir »

method main() { println("${BON}${DIRS}"); }
