// Les fonctions que l'on donne au C.
extern "stdio.h" {
    class FILE;
    class Autre;
    struct Point { x: double; nom: string; }
    struct Zone { coin: Point; notes: int[2]; f: FILE?; }
    let NOMBRE: int;
    let ZONE: Zone;
    let TITRE: string;
    method(FILE) ouvre(chemin: string, n: int);
    method(int) ouvre(chemin: string, n: int, m: int);
    method ferme(f: FILE);
    method range(f: (int) => int);
    method peutEtre(f: ((int) => void)?);
}

class Joueur { static method(int) triple(x: int) { return x; } }
method(int) triple(x: int) { return x * 3; }
method(int) somme(f: (int) => int) { return f(1); }

method main() {
    let n = 1;
    let f = ouvre("a", 1);
    var k = 2;
    range(x => x + k); //! « f » de « range » est appelée par le C, qui ne peut pas garder « k » ; passez par un champ « static var » d'une classe
    range(triple);
    range(x => x);
    range(Joueur.triple);
    let action = triple;
    range(action); //! écrivez ici le nom d'une méthode, ou x => ... : « f » de « range » est appelée par le C, qui ne reçoit que l'adresse d'une fonction connue d'avance
    range(null); //! argument « f » de « range » : « (int) => int » ne peut pas être null ; déclarez le type « ((int) => int)? »
    range(if (n > 0) triple else x => x); //! écrivez ici le nom d'une méthode, ou x => ... : « f » de « range » est appelée par le C, qui ne reçoit que l'adresse d'une fonction connue d'avance
    peutEtre(null);
    peutEtre(x => { k = x; }); //! « f » de « peutEtre » est appelée par le C, qui ne peut pas garder « k » ; passez par un champ « static var » d'une classe
    let valeur = range; //! « range » attend une fonction, que le C appellera : elle s'appelle donc directement, avec le nom d'une méthode ou x => ...
    let liste = [ferme];
    somme(NOMBRE); //! argument « f » de « somme » : « (int) => int » attendu, « int » reçu
    let grille = [0; NOMBRE];
    match (n) { NOMBRE => {} 1..NOMBRE => {} NOMBRE => {} else => {} } //! « NOMBRE » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et la borne d'un motif est fixée d'avance | ce cas est déjà traité plus haut
    match (n) { NOMBRE => {} } //! un « match » sur « int » doit se terminer par « else »
    match ("a") { TITRE => {} else => {} } //! un texte du C ne sert pas de motif ; comparez-le avec « == »
    match (n) { ZONE => {} else => {} } //! ce motif est de type « Zone », mais la valeur examinée est de type « int »
    match (f) { FILE => {} else => {} } //! « match » examine un enum, une interface, une classe, int, char, string ou bool, pas « FILE »
    let p = Point { x: 1 }; //! valeur manquante pour : nom
    let z = Zone { }; //! valeur manquante pour : coin, notes
    for (let c in f) { } //! « for ... in » parcourt un tableau, un dictionnaire, une chaîne ou une suite, pas une valeur de type « FILE »
    println("${p.nom} ${ZONE.coin.x}");
}
