// Les noms d'un bloc « extern » suivent les règles des autres.
extern "stdio.h" {
    class FILE;
    let NOMBRE: int; //! « NOMBRE » est déjà le nom d'une méthode
    method(FILE) ouvre(chemin: string, n: int);
    method range(f: (int) => int);
    method peutEtre(f: ((int) => void)?);
    method premier<T>(x: T); //! une fonction du C n'a pas de types à choisir
    method main(); //! « main » est écrite en Gallop : c'est elle qui lance le programme
    method println(s: string); //! « println » est une méthode intégrée et ne peut pas être redéfinie
    method(int) ouvre(chemin: string, n: int); //! « ouvre(string, int) » est déjà définie avec ces paramètres ; le type de retour ne suffit pas à distinguer deux surcharges
    method(Inconnu) ailleurs(x: Inconnu); //! type inconnu « Inconnu » | type inconnu « Inconnu »
    method FILE(); //! « FILE » est déjà le nom d'un type
    method NOMBRE();
    method generique(p: Boite<int>); //! « Boite<int> » ne passe pas en C : ce type n'existe que dans Gallop
}


enum Forme { Rond, Carre }
class Boite<T> { let x: T; }
class Joueur { let nom: string; }

method main() { } //! « main() » est déjà définie avec ces paramètres
