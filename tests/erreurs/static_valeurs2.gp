struct Point { x: int; }
enum Forme { Rond(r: int), Vide }
class Compte {
    static let MAX = 4;
    static var a: int = "x"; //! Pour le champ « a », j'attendais un « int », et tu donnes un « string ».
    static var b: int = null; //! Pour le champ « b », j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    static var c: int[3] = [1, 2]; //! Pour le champ « c », un « int[3] » attend 3 valeurs, et tu en donnes 2.
    static var d: Inconnu? = null; //! Je ne connais pas le type « Inconnu ».
    static var e: int = 1 / (MAX - 4); //! On ne peut pas diviser par zéro. Pourquoi : une division par 0 n'a pas de résultat.
    static var f: int = [1, 2, 3][MAX]; //! La place 4 n'existe pas : il y a 3 éléments, de 0 à 2.
    static weak var g: Point? = null; //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».
    static weak let h: Compte? = null; //! Une référence faible doit être « var ». Pourquoi : elle devient null toute seule.
    static var i: int[] = [0; MAX - 5]; //! La taille d'un tableau ne peut pas être négative.
    static var i2: int[][] = [[0; if (MAX > 2) -1 else 2]]; //! La taille d'un tableau ne peut pas être négative.
    static var j: void = 1; //! « void » ne sert que comme type de retour d'une méthode.
    static var k: int[string] = ["a": 1, "a": 2]; //! Cette clé est déjà présente plus haut.
    static var l: int = ["a": 1].length; //! Je ne peux pas calculer cette valeur avant de lancer le programme. Solution : donne-la dans une méthode.
    static var m: int = match (1) { 1 => 2; else => 3; }; //! La valeur de départ d'un « static var » ne peut pas utiliser « match ». Pourquoi : elle est calculée avant de lancer le programme. Solution : écris « if (condition) a else b ».
    static var n: Compte? = this; //! « this » n'existe que dans les méthodes d'un type.
    static var o: string = nom; //! Je ne connais pas le nom « nom ».
    static let p = Compte.q; //! « Compte » n'a pas de membre « static » « q ».
    let nom: string = "a";
}
method main() {}
