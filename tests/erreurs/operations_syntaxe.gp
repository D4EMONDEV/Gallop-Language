method main() {
    let t = [1];
    t.map(x => { x }); //! Il manque « ; » à la fin de l'instruction.
    t.map(x => ); //! Il manque une valeur ici.
    t.map(3 => x); //! Il manque « ) » après les arguments.
}
