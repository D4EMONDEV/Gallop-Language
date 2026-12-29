enum Dir { Nord, Sud }
enum Forme { Point, Cercle(rayon: double, n: int) }
struct S { d: Dir; f: Forme; }

method main() {
    let d = Dir.Nord;
    println(Forme.Point.nom); //! « Forme » n'a pas de champ « nom ». Solution : les données d'un cas se lisent avec « is » ou « match ».
    println(Forme.Cercle(1.0, 1).rayon); //! « Forme » n'a pas de champ « rayon ». Solution : les données d'un cas se lisent avec « is » ou « match ».
    if (Forme.Point < Forme.Point) {} //! « < » ne s'applique pas à un « Forme » et un « Forme ».
    if (d < Dir.Sud) {} //! « < » ne s'applique pas à un « Dir » et un « Dir ».
    if (d == 0) {} //! « == » ne s'applique pas à un « Dir » et un « int ».
    if (d == Forme.Point) {} //! « == » ne s'applique pas à un « Dir » et un « Forme ».
    if (d == null) {} //! Cette valeur de type « Dir » n'est jamais null.
    d.tourne(); //! « Dir » n'a pas de méthode « tourne ».
    d = Dir.Sud; //! Tu ne peux plus changer « d » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    var s = S { d: d }; //! Il manque une valeur pour : f.
}

class Boussole { // un champ passe avant un enum de même nom
    var Dir: int = 1;
    method essai() { println(Dir.Nord); println(Dir); } //! « int » n'a pas de champs.
}
