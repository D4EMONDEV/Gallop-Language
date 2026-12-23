method main() {
    var t = 0;
    let f = () => t += 1; //! une affectation s'écrit entre accolades : x => { ... }
    let g = (int x) => x; //! un paramètre s'écrit « x: int »
    let h = () + 3; //! « => » attendu après les paramètres d'une fonction
    let i = (a, b); //! « => » attendu après les paramètres d'une fonction
    let k = x => ; //! expression attendue
    let l = (x: ) => 3; //! type attendu
    let m = (x => x; //! « ) » attendu pour fermer la parenthèse
    let o: int => bool = t; //! un type de fonction s'écrit avec des parenthèses : (int) => bool
    let p: (x: int) => bool = t; //! les paramètres d'un type de fonction n'ont pas de nom
    let q: (int, int) = t; //! « => » attendu dans un type de fonction
    let r: () => = t; //! type attendu
    let s: (void) => int = t;
    let n = () => { return 3; } //! « ; » attendu à la fin de l'instruction
}
