method main() {
    let t = [1, 2];
    let pas = t.length - 2;
    t.pushAll(1..5 by pas); //! joindre_pas.gp:4:23 Le pas d'une suite ne peut pas être 0.
}
