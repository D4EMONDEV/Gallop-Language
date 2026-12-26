let E: int[2] = [1, 2];
class Grille {
    static let COTE = 4;
    static let NOM = "a";
    static let ZERO = 0;
    private static let CACHE = 2;
    static var total: int = 0;
    let a: int[COTE][CACHE] = [[0; CACHE]; COTE];
    let b: int[total] = [0; 1]; //! « Grille.total » peut changer ; la taille d'un tableau est fixée d'avance
    let c: int[NOM] = [0; 1]; //! la taille d'un tableau est un « int » ; « Grille.NOM » est de type « string »
    let d: int[ZERO] = [0; 1]; //! un tableau de taille fixe a au moins une case ; « Grille.ZERO » vaut 0
    static let e: int[total] = [0; 1]; //! « Grille.total » peut changer
}
method f(a: int[Grille.COTE], b: int[Grille.total]) {} //! « Grille.total » peut changer
method g(a: int[Grille.CACHE]) {} //! « CACHE » est « private »
method h(a: int[Grille.rien]) {} //! « Grille » n'a pas de constante « rien »
method i(a: int[Rien.x]) {} //! type inconnu « Rien »
method j(a: int[COTE]) {} //! nom inconnu « COTE » ; écrivez Grille.COTE
method k(a: int[E.length]) {} //! une taille est un nombre ou une constante ; donnez un nom à ce calcul : let TAILLE = ...;
method l(a: int[Grille.NOM]) {} //! la taille d'un tableau est un « int » ; « Grille.NOM » est de type « string »
method m(a: int[Rien.x][Grille.COTE]) {} //! type inconnu « Rien »
method main() {
    let a: int[Grille.COTE] = [0; 3]; //! variable « a » : « int[4] » attend 4 valeurs, 3 reçues
}
