method main() {
    let t = [1];
    t.map(x => { x }); //! « ; » attendu
    t.map(x => ); //! expression attendue
    t.map(3 => x); //! « ) » attendu
}
