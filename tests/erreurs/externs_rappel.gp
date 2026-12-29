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
    range(x => x + k); //! Le C appelle « f » de « range », et il ne peut pas garder « k ». Solution : passe par un champ « static var » d'une classe.
    range(triple);
    range(x => x);
    range(Joueur.triple);
    let action = triple;
    range(action); //! Le C appelle « f » de « range », et il lui faut une fonction connue d'avance. Solution : écris ici le nom d'une méthode, ou « x => ... ».
    range(null); //! Pour l'argument « f » de « range », j'attendais un « (int) => int », et tu donnes null. Solution : pour accepter null, déclare le type « ((int) => int)? ».
    range(if (n > 0) triple else x => x); //! Le C appelle « f » de « range », et il lui faut une fonction connue d'avance. Solution : écris ici le nom d'une méthode, ou « x => ... ».
    peutEtre(null);
    peutEtre(x => { k = x; }); //! Le C appelle « f » de « peutEtre », et il ne peut pas garder « k ». Solution : passe par un champ « static var » d'une classe.
    let valeur = range; //! « range » attend une fonction, que le C appellera. Solution : appelle-la directement, avec le nom d'une méthode ou « x => ... ».
    let liste = [ferme];
    somme(NOMBRE); //! Pour l'argument « f » de « somme », j'attendais un « (int) => int », et tu donnes un « int ».
    let grille = [0; NOMBRE];
    match (n) { NOMBRE => {} 1..NOMBRE => {} NOMBRE => {} else => {} } //! « NOMBRE » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et la borne d'un motif est fixée d'avance. | Ce cas est déjà traité plus haut.
    match (n) { NOMBRE => {} } //! Un « match » sur un « int » doit se terminer par « else ».
    match ("a") { TITRE => {} else => {} } //! Un texte du C ne sert pas de cas. Solution : compare-le avec « == ».
    match (n) { ZONE => {} else => {} } //! Ce cas est de type « Zone », mais la valeur examinée est de type « int ».
    match (f) { FILE => {} else => {} } //! « match » examine un enum, une interface, une classe, int, char, string ou bool, pas un « FILE ».
    let p = Point { x: 1 }; //! Il manque une valeur pour : nom.
    let z = Zone { }; //! Il manque une valeur pour : coin, notes.
    for (let c in f) { } //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « FILE ».
    println("${p.nom} ${ZONE.coin.x}");
}
