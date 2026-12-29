// De même pour les déclarations, les « match » et les boucles.
method main() {
    let n = 3; var i = 0; let t = [1, 2];
    let f = f"n = ${n}"; //! « f » est de trop devant un texte. Solution : retire-le : « ${...} » suffit pour y mettre une valeur.
    println(carre(x: 3)); //! Les valeurs se donnent dans l'ordre, sans dire leur nom. Solution : retire « x: ».
    let m = {"a": 1}; //! Un tableau et un dictionnaire s'écrivent entre crochets. Solution : écris « [1, 2] », ou « ["Zoé": 12] » pour un dictionnaire.
    let g = lambda x: x + 1; //! Une fonction courte s'écrit avec « => ». Solution : écris « x => ... ».
    println(match (n) { 1 => "un", 2 => "deux", _ => "autre" }); //! Chaque cas d'un « match » se termine par « ; ». Solution : remplace cette virgule par « ; ». | Tous les autres cas se disent « else ». Solution : écris « else => ...; ».
    match (n) { case 1: println(1); default: println(2); } //! « case » est de trop : un cas commence par sa valeur. Solution : écris « 1 => ...; ». | Tous les autres cas se disent « else ». Solution : écris « else => ...; ».
    int k = 3; //! Une variable commence par « let », ou par « var » si elle change ensuite. Solution : écris « let k = ...; ».
    const c = 3; //! Une variable commence par « let », ou par « var » si elle change ensuite. Solution : écris « let c = ...; ».
    String s; //! Une variable commence par « let », ou par « var » si elle change ensuite. Solution : écris « var s: String; ».
    for (int j = 0; j < 3; j++) { println(j); } //! Une variable qui change commence par « var ». Solution : écris « var j = ...; », ou plus simplement « for (let j in 0..<10) { ... } ».
    if (n > 5) { println("a"); } elif (n > 2) { println("b"); } //! « elif » n'existe pas. Solution : écris « else if (condition) { ... } ».
    switch (n) { case 1: println("un"); } //! « switch » n'existe pas. Solution : écris « match (valeur) { 1 => ...; 2 => ...; else => ...; } ».
    do { i++; } while (i < 3); //! « do » n'existe pas. Solution : écris « while (true) { ... } », avec un « break; » pour en sortir.
    foreach (x in t) { println(x); } //! « foreach » n'existe pas. Solution : écris « for (let x in t) { ... } ».
    function dedans(x) { return x; } //! Une méthode ne se déclare pas à l'intérieur d'une autre. Solution : sors-la de celle-ci, et écris « method dedans(...) { ... } ».
    let val = 3; let from = 2; let def = val + from; let loop = def; println(loop); do(3);
}
method do(n: int) { println(n); }
