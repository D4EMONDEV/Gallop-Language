method f(m: int, t: int[]) {
    let r: string.. = 1..10; //! Une suite va d'un int à un autre, ou d'un char à un autre. Solution : écris « int.. » ou « char.. ».
    let s: Boite..; //! Une suite va d'un int à un autre, ou d'un char à un autre. Solution : écris « int.. » ou « char.. ».
    for (let i in (1..3)) {}
    for (let i, x in 1..3) {} //! Une suite se parcourt avec une seule variable.
    for (let i in 1...3) {} //! Je ne sais pas où cette suite s'arrête. Solution : écris « 1..10 » pour aller jusqu'à 10, ou « 0..<10 » pour t'arrêter juste avant.
    for (let i in 1..=3) {} //! Je ne sais pas où cette suite s'arrête. Solution : écris « 1..10 » pour aller jusqu'à 10, ou « 0..<10 » pour t'arrêter juste avant.
    for (let i in 1..<=3) {} //! Je ne sais pas où cette suite s'arrête. Solution : écris « 1..10 » pour aller jusqu'à 10, ou « 0..<10 » pour t'arrêter juste avant.
    for (var i in 1..3) {} //! La variable d'un parcours se déclare avec « let », pas avec « var ». Solution : écris « for (let i in ...) ».
    for (let i in 1..) {} //! Il manque une valeur ici.
    for (let i in ..3) {} //! Il manque une valeur ici.
    for (let i in 1..3..5) {} //! Une suite n'a qu'un début et une fin. Solution : pour avancer de plus de 1, écris « 1..9 by 2 ».
    for (let i in 1..3 step 5) {} //! Il manque « ) » après ce qu'il faut parcourir.
    for (let i in 1..3 by) {} //! Il manque une valeur ici.
}
method g(m: int) {
    match (m) { 1.. => {} else => {} } //! Il manque une valeur ici.
    match (m) { null..3 => {} else => {} } //! Une suite commence par un nombre, un caractère ou une constante.
    match (m) { A(x)..3 => {} else => {} } //! Une suite commence par un nombre, un caractère ou une constante.
    match (m) { 1..3 by 2 => {} else => {} } //! Il manque « => » après le motif. Solution : écris « motif => ... ».
}
