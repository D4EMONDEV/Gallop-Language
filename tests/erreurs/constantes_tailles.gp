let E = 2;
method f(t: int[E * 2]) {} //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
method g(t: int[2 + E]) {} //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
method i(t: int[E) {} //! Il manque « ] » après le type des clés. Solution : écris « valeur[clé] ».
method main() {
    let a: int[E * 2] = [0; 6]; //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
    let b: int[2][3 = [[0; 3]; 2]; //! Il manque « ] » après la taille. Solution : écris « type[taille] ».
    println(1 +); //! Il manque une valeur ici.
    a[1) = [0; //! Il manque « ] » après l'indice.
    return 1 +; //! Il manque une valeur ici.
}
