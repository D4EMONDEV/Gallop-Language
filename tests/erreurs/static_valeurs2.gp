struct Point { x: int; }
enum Forme { Rond(r: int), Vide }
class Compte {
    static let MAX = 4;
    static var a: int = "x"; //! champ « a » : « int » attendu, « string » reçu
    static var b: int = null; //! champ « b » : « int » ne peut pas être null ; déclarez le type « int? »
    static var c: int[3] = [1, 2]; //! champ « c » : « int[3] » attend 3 valeurs, 2 reçues
    static var d: Inconnu? = null; //! type inconnu « Inconnu »
    static var e: int = 1 / (MAX - 4); //! division par zéro
    static var f: int = [1, 2, 3][MAX]; //! indice 4 hors limites
    static weak var g: Point? = null; //! une référence faible doit avoir un type de classe « T? »
    static weak let h: Compte? = null; //! une référence faible doit être « var » : elle devient null toute seule
    static var i: int[] = [0; MAX - 5]; //! la taille d'un tableau ne peut pas être négative
    static var i2: int[][] = [[0; if (MAX > 2) -1 else 2]]; //! la taille d'un tableau ne peut pas être négative
    static var j: void = 1; //! « void » n'est valide que comme type de retour
    static var k: int[string] = ["a": 1, "a": 2]; //! cette clé est déjà présente plus haut
    static var l: int = ["a": 1].length; //! cette valeur ne peut pas être calculée avant de lancer le programme ; donnez-la dans une méthode
    static var m: int = match (1) { 1 => 2; else => 3; }; //! elle ne peut pas utiliser « match »
    static var n: Compte? = this; //! « this » n'existe que dans les méthodes d'un type
    static var o: string = nom; //! nom inconnu « nom »
    static let p = Compte.q; //! « Compte » n'a pas de membre « static » « q »
    let nom: string = "a";
}
method main() {}
