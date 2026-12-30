// Le cas Carre n'est vu qu'à travers l'interface : ce que reçoit sa méthode ne se sait pas d'avance.
interface Forme { method(int) aire(cote: int); }
class Carre implements Forme { method(int) aire(cote: int) { return cote * cote; } } //! limites_interface.gp:3:69 4000000000 * 4000000000 est trop grand pour un « int ».
class Double implements Forme { method(int) aire(cote: int) { return cote + cote; } }
method(int) mesure(f: Forme, n: int) { return f.aire(n); }
method main() {
    println(Carre { }.aire(7));
    let formes: Forme[] = [Double { }, Carre { }];
    for (let f in formes) { println(mesure(f, 4_000_000_000)); }
}
