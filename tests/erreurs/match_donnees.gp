enum Dir { Nord, Sud, Est }
enum Forme { Point, Cercle(rayon: double), Rect(l: double, h: double) }

method donnees(f: Forme, d: Dir) {
    match (f) { Cercle(a, b) => {} else => {} } //! « Cercle(rayon: double) » transporte 1 valeur, et tu donnes 2 noms. Solution : écris « _ » pour ignorer une valeur.
    match (f) { Point(a) => {} else => {} } //! « Point » ne transporte pas de données. Solution : retire les parenthèses.
    match (f) { Rect(a, a) => {} else => {} } //! « a » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
    match (f) { Cercle(r), Point => {} else => {} } //! Un cas qui nomme ses données doit être seul avant « => ».
    match (f) { Cercle(r) => r = 2.0; else => {} } //! Tu ne peux pas changer « r » : ce nom vient d'un cas.
    match (f) { Cercle(_) => println(_); else => {} } //! Je ne connais pas le nom « _ ».
    match (f) { Cercle(r) => {} else => println(r); } //! Je ne connais pas le nom « r ».
    match (d) { Nord => let a = 1; else => {} } //! Une variable déclarée ici ne servirait à rien. Solution : entoure ce cas d'accolades.
    match (d) { Forme.Point => {} else => {} } //! L'enum « Dir » n'a pas de cas « Forme.Point ».
}

method valeurs(d: Dir) {
    let a = match (d) { Nord => 1; else => "a"; }; //! Les cas d'un « match » doivent avoir le même type, et tu mélanges « int » et « string ».
    let b: int = match (d) { Nord => 1; else => 2.5; }; //! Pour la variable « b », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
}

method valeurs2(d: Dir) {
    let e = match (d) { Nord => null; else => null; }; //! Avec null seul, je n'arrive pas à deviner le type de « e ». Solution : écris-le, « e: Type? = null ».
    let g = match (d) { Nord => println(1); else => 2; }; //! Cet appel ne renvoie aucune valeur.
    let h = match (d) { Nord => 1; }; //! Ce « match » oublie : Sud, Est. Solution : ajoute ces cas, ou « else ».
}

method main() {}
