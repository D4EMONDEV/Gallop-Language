struct M { v: float[0]; } //! Un tableau de taille fixe a au moins une case.
struct N { v: float[3; } //! Il manque « ] » après la taille. Solution : écris « type[taille] ».
method grand(t: int[9223372036854775808]) {} //! Ce nombre est trop grand pour un « int ».

method main() {
    let t = [1, 2]; 
    for (x in t) {} //! Il manque « let » devant la variable du parcours. Solution : écris « for (let x in ...) ».
    for (var x in t) {} //! La variable d'un parcours se déclare avec « let », pas avec « var ». Solution : écris « for (let x in ...) ».
    let a = [1, 2; //! Il manque « ] » ou « , » après un élément du tableau.
    t[0 = 1; //! Il manque « ] » après l'indice.
    let b = [0; 3, 4]; //! Il manque « ] » après la taille. Solution : écris « [valeur; taille] ».
    let c = [0; ]; //! Il manque une valeur ici.
    let d = [1, 2; 3]; //! Il manque « ] » ou « , » après un élément du tableau. | Il manque « ; » à la fin de l'instruction.
    let in = 3; //! « in » est un mot de Gallop : il ne peut pas servir de nom. Solution : choisis un autre nom.
}

method deux(a: int??) {} //! Ce type accepte déjà null. Solution : un seul « ? » suffit.
method dedans(a: ((string?)?)[]) {} //! Ce type accepte déjà null. Solution : un seul « ? » suffit.
