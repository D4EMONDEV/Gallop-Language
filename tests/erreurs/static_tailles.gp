let E: int[2] = [1, 2];
class Grille {
    static let COTE = 4;
    static let NOM = "a";
    static let ZERO = 0;
    private static let CACHE = 2;
    static var total: int = 0;
    let a: int[COTE][CACHE] = [[0; CACHE]; COTE];
    let b: int[total] = [0; 1]; //! « Grille.total » peut changer, et la taille d'un tableau est fixée d'avance. Solution : utilise un « let ».
    let c: int[NOM] = [0; 1]; //! La taille d'un tableau est un « int », et « Grille.NOM » est un « string ».
    let d: int[ZERO] = [0; 1]; //! Un tableau de taille fixe a au moins une case, et « Grille.ZERO » vaut 0.
    static let e: int[total] = [0; 1]; //! « Grille.total » peut changer, et la taille d'un tableau est fixée d'avance. Solution : utilise un « let ».
}
method f(a: int[Grille.COTE], b: int[Grille.total]) {} //! « Grille.total » peut changer, et la taille d'un tableau est fixée d'avance. Solution : utilise un « let ».
method g(a: int[Grille.CACHE]) {} //! « CACHE » est « private » : seules les méthodes de « Grille » peuvent s'en servir.
method h(a: int[Grille.rien]) {} //! « Grille » n'a pas de constante « rien ».
method i(a: int[Rien.x]) {} //! Je ne connais pas le type « Rien ».
method j(a: int[COTE]) {} //! Je ne connais pas le nom « COTE ». Solution : écris « Grille.COTE ».
method k(a: int[E.length]) {} //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
method l(a: int[Grille.NOM]) {} //! La taille d'un tableau est un « int », et « Grille.NOM » est un « string ».
method m(a: int[Rien.x][Grille.COTE]) {} //! Je ne connais pas le type « Rien ».
method main() {
    let a: int[Grille.COTE] = [0; 3]; //! Pour la variable « a », un « int[4] » attend 4 valeurs, et tu en donnes 3.
}
