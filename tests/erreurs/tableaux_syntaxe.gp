struct M { v: float[0]; } //! un tableau de taille fixe a au moins une case
struct N { v: float[3; } //! « ] » attendu après la taille : type[taille]
method grand(t: int[9223372036854775808]) {} //! entier trop grand pour le type int (64 bits)

method main() {
    let t = [1, 2]; 
    for (x in t) {} //! for (let x in ...)
    for (var x in t) {} //! for (let x in ...)
    let a = [1, 2; //! après un élément du tableau
    t[0 = 1; //! après l'indice
    let b = [0; 3, 4]; //! « ] » attendu après la taille : [valeur; taille]
    let c = [0; ]; //! expression attendue
    let d = [1, 2; 3]; //! après un élément du tableau | à la fin de l'instruction
    let in = 3; //! est un mot-clé
}

method deux(a: int??) {} //! accepte déjà null
method dedans(a: ((string?)?)[]) {} //! accepte déjà null
