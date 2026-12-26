// Quand un même nom désigne plusieurs choses, le plus proche l'emporte : la variable, puis le membre du type, puis le reste.
let MAX = 1;
class Zone { static let NOM = "Zone.NOM"; let nom: string = "un objet"; }
class Taille { static let NOM = "Taille.NOM"; }
class Cote {}

class Carte {
    static let MAX = 2;                         // cache la constante du fichier
    static let Cote = 3;                        // porte le nom d'un type
    static var Zone: string[] = ["a", "b"];     // de même
    let taille: int = 7;
    let grille: int[MAX][Carte.Cote] = [[MAX; Cote]; Carte.MAX];
    static method(string) lit() {
        let Taille = [1, 2, 3];
        return "${MAX} ${Zone.length} ${Taille.length} ${taille()} ${match (2) { MAX => "deux"; else => "autre"; }}";
    }
    method(string) dit() { return "${grille.length} ${grille[0].length} ${grille[0][0]} ${Cote + MAX}"; }
}
method(string) taille() { return "taille()"; }  // un champ qui n'est pas une fonction ne la cache pas

// Une constante peut dépendre d'un autre type, déclaré plus loin, qui en utilise d'autres.
class Debut {
    static let TOTAL = Suite.DOUBLE + PLUS;
    static let PLUS = 100;
    static var liste: int[] = if (TOTAL > 1000) [1] else [Suite.DOUBLE, PLUS];
    static var peut: int? = if (TOTAL > 1000) 1 else null;
}
class Suite {
    static let DOUBLE = PLUS * 2;
    static let PLUS = 5;
}

// Sans destructeur, les champs disparaissent aussi à la fin, et un champ « weak » ne garde rien.
class Lien {
    static var fort: Lien? = null;
    let suite: Lien?;
    static weak var faible: Lien?;
}

method main() {
    println(Carte.lit());
    println(Carte { }.dit());
    println("${MAX} ${Zone.NOM} ${Taille.NOM} ${Carte.Zone.length}");
    let coins: int[Carte.Cote] = [4; 3];        // une constante, pas le type « Cote »
    println("${coins.length} ${coins[2]}");
    let Zone = Zone { };
    println(Zone.nom);
    println("${Debut.TOTAL} ${Debut.liste.length} ${Debut.peut == null}");
    Lien.fort = Lien { suite: Lien { } };
    Lien.faible = Lien.fort;
    println("${Lien.faible != null}");
}
