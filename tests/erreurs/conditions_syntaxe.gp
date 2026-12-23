method main(b: bool, x: int) {
    let a = if (b) 1; //! « else » attendu après la première valeur
    let c = if (b) { 1 } else { 2 }; //! ce « if » produit une valeur, sans accolades
    let d = if (b) 1 else { 2 }; //! ce « if » produit une valeur, sans accolades
    let e = [1].map(y => if (y > 1) { return 2; } else { return 3; }); //! sans accolades
    let f = 1 + if (b) 1 else 2; //! se met entre parenthèses
    let g = !if (b) true else b; //! se met entre parenthèses
    let h = if (b) if (b) 1 else 2; //! « else » attendu
    let i = if b 1 else 2; //! « ( » attendu après « if »
    let j = if (b = true) 1 else 2; //! une comparaison s'écrit « == »
    let k = if (b == ) 1 //! expression attendue
        else if (b) 2
        else 3;
    let l = h(, if (b) 1 else 2); //! expression attendue
    if (b) println("a") else println("b"); //! « { » attendu pour ouvrir le bloc
    match (x) { if (x > 2) => {} else => {} } //! un motif est un cas ou une valeur
    let m = match (x) { if (x > 2) => 1; else => 2; }; //! un motif est un cas ou une valeur
    let z = ; //! expression attendue
}
