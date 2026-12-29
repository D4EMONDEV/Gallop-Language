method main() {
    var t = 0;
    let f = () => t += 1; //! Dans une fonction courte, on ne peut pas changer une variable. Solution : ajoute des accolades, « x => { ... } ».
    let g = (int x) => x; //! Le nom d'un paramètre vient avant son type. Solution : écris « x: int ».
    let h = () + 3; //! Il manque « => » après les paramètres d'une fonction.
    let i = (a, b); //! Il manque « => » après les paramètres d'une fonction.
    let k = x => ; //! Il manque une valeur ici.
    let l = (x: ) => 3; //! Il manque un type ici.
    let m = (x => x; //! Il manque « ) » pour fermer la parenthèse.
    let o: int => bool = t; //! Il manque des parenthèses à ce type de fonction. Solution : écris « (int) => bool ».
    let p: (x: int) => bool = t; //! Les paramètres d'un type de fonction n'ont pas de nom. Solution : écris « (int, string) => bool ».
    let q: (int, int) = t; //! Il manque « => » dans un type de fonction. Solution : écris « (int) => bool ».
    let r: () => = t; //! Il manque un type ici.
    let s: (void) => int = t;
    let n = () => { return 3; } //! Il manque « ; » à la fin de l'instruction.
}
