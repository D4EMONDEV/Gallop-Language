enum Dir { Nord, Sud, Est }
enum Forme { Point, Cercle(rayon: double), Rect(l: double, h: double) }

method donnees(f: Forme, d: Dir) {
    match (f) { Cercle(a, b) => {} else => {} } //! « Cercle(rayon: double) » transporte 1 valeur, 2 noms donnés
    match (f) { Point(a) => {} else => {} } //! « Point » ne transporte pas de données
    match (f) { Rect(a, a) => {} else => {} } //! a
    match (f) { Cercle(r), Point => {} else => {} } //! un cas qui nomme ses données doit être seul
    match (f) { Cercle(r) => r = 2.0; else => {} } //! « r » vient d'un motif et n'est pas modifiable
    match (f) { Cercle(_) => println(_); else => {} } //! nom inconnu « _ »
    match (f) { Cercle(r) => {} else => println(r); } //! nom inconnu « r »
    match (d) { Nord => let a = 1; else => {} } //! entourez le cas d'accolades
    match (d) { Forme.Point => {} else => {} } //! n'a pas de cas « Forme.Point »
}

method valeurs(d: Dir) {
    let a = match (d) { Nord => 1; else => "a"; }; //! doivent avoir le même type : « int » et « string »
    let b: int = match (d) { Nord => 1; else => 2.5; }; //! « int » attendu, « double » reçu
}

method valeurs2(d: Dir) {
    let e = match (d) { Nord => null; else => null; }; //! type
    let g = match (d) { Nord => println(1); else => 2; }; //! valeur
    let h = match (d) { Nord => 1; }; //! ne traite pas : Sud, Est
}

method main() {}
