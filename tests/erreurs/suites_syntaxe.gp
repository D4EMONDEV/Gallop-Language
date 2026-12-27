method f(m: int, t: int[]) {
    let r: string.. = 1..10; //! une suite va d'un int à un autre, ou d'un char à un autre : son type est « int.. » ou « char.. »
    let s: Boite..; //! son type est « int.. » ou « char.. »
    for (let i in (1..3)) {}
    for (let i, x in 1..3) {} //! une suite se parcourt avec une seule variable
    for (let i in 1...3) {} //! écrivez 1..10 pour aller jusqu'à 10, ou 0..<10 pour s'arrêter avant
    for (let i in 1..=3) {} //! écrivez 1..10 pour aller jusqu'à 10
    for (let i in 1..<=3) {} //! écrivez 1..10 pour aller jusqu'à 10
    for (var i in 1..3) {} //! la variable d'un parcours se déclare avec « let »
    for (let i in 1..) {} //! expression attendue
    for (let i in ..3) {} //! expression attendue
    for (let i in 1..3..5) {} //! une suite n'a qu'un début et une fin ; pour avancer de plus de 1 : 1..9 by 2
    for (let i in 1..3 step 5) {} //! « ) » attendu après ce qu'il faut parcourir
    for (let i in 1..3 by) {} //! expression attendue
}
method g(m: int) {
    match (m) { 1.. => {} else => {} } //! expression attendue
    match (m) { null..3 => {} else => {} } //! le début d'une suite est un nombre, un caractère ou une constante
    match (m) { A(x)..3 => {} else => {} } //! le début d'une suite est un nombre, un caractère ou une constante
    match (m) { 1..3 by 2 => {} else => {} } //! « => » attendu après le motif
}
