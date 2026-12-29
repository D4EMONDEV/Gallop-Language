// Ce qui vient du C, dans les déclarations du programme.
extern "stdio.h" {
    class FILE;
    class Autre;
    struct Point { x: double; nom: string; }
    struct Zone { coin: Point; notes: int[2]; f: FILE?; }
    let NOMBRE: int;
    let ZONE: Zone;
    method(FILE) ouvre(chemin: string, n: int);
    method(int) ouvre(chemin: string, n: int, m: int);
    method ferme(f: FILE);
    method range(f: (int) => int);
    method peutEtre(f: ((int) => void)?);
}

enum Forme { Rond, Carre }
class Boite<T> { let x: T; }
class Joueur {
    let nom: string;
    let f: FILE;
    var g: (int) => int = x => x;
    static var n: int = NOMBRE; //! « NOMBRE » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et la valeur de départ d'un « static var » est fixée d'avance.
    static let M = NOMBRE + 1; //! « NOMBRE » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et une constante est fixée d'avance.

    method essai() {
        range(x => x + nom.length); //! Le C appelle « f » de « range », et il ne peut pas garder l'objet courant. Solution : passe par un champ « static var » d'une classe.
        range(doublee); //! Le C appelle « f » de « range », et il ne peut pas garder l'objet courant. Solution : passe par un champ « static var » d'une classe.
        range(g); //! Le C appelle « f » de « range », et il lui faut une fonction connue d'avance. Solution : écris ici le nom d'une méthode, ou « x => ... ».
    }
    method(int) doublee(x: int) { return x * 2; }
    static method(int) triple(x: int) { return x * 3; }
}
class Heritier extends FILE { } //! « FILE » n'est pas une classe de Gallop, mais un objet du C. Solution : garde-le plutôt dans un champ.
class Suivi { weak var f: FILE?; } //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».

let TAILLE = NOMBRE; //! « NOMBRE » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et une constante est fixée d'avance.
let TAILLES: int[NOMBRE] = [0; 3]; //! « NOMBRE » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et la taille d'un tableau est fixée d'avance.

method(int) triple(x: int) { return x * 3; }
method(int) somme(f: (int) => int) { return f(1); }

method main() { }
