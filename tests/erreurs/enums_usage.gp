enum Dir { Nord, Sud }
enum Forme { Point, Cercle(rayon: double, n: int) }
struct S { d: Dir; f: Forme; }

method main() {
    let d = Dir.Nord;
    println(Forme.Point); //! ne peut pas être affichée
    println(Forme.Cercle(1.0, 1).rayon); //! les données d'un cas se lisent avec « match »
    if (Forme.Point == Forme.Point) {} //! ne compare pas les enums qui transportent des données
    if (d < Dir.Sud) {} //! « < » ne s'applique pas à « Dir » et « Dir »
    if (d == 0) {} //! « == » ne s'applique pas à « Dir » et « int »
    if (d == Forme.Point) {} //! ne s'applique pas à « Dir » et « Forme »
    if (d == null) {} //! n'est jamais null
    d.tourne(); //! « Dir » n'a pas de méthode « tourne »
    d = Dir.Sud; //! n'est pas modifiable
    var s = S { d: d }; //! f
}

class Boussole { // un champ passe avant un enum de même nom
    var Dir: int = 1;
    method essai() { println(Dir.Nord); println(Dir); } //! « int » n'a pas de champs
}
