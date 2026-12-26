enum Dir {
    Nord, Sud
    method(Dir) opposee() { return if (this == Dir.Nord) Dir.Sud else Dir.Nord; }
}
enum Forme {
    Point, Rond(r: double),
    method(double) aire() { return 1; }
}
struct Pas {
    vers: Dir;
    method tourne() { vers = vers.opposee(); }
}

method(Dir?) cherche() { return null; }
method main() {
    let d = Dir.Nord;
    Dir.opposee(); //! « opposee » est une méthode ; appelez-la sur une valeur : Dir.Nord.opposee(...)
    let a = Dir.opposee; //! « opposee » est une méthode ; appelez-la sur une valeur : Dir.Nord.opposee(...)
    let b = d.absente(); //! « Dir » n'a pas de méthode « absente »
    let c = d.opposee(1); //! « opposee() » attend 0 argument, 1 reçu
    let e: Dir? = cherche();
    e.opposee(); //! peut être null
    d.Nord(); //! « Dir » n'a pas de méthode « Nord »
    let f = d.Sud; //! « Dir » n'a pas de champ « Sud »
    let g = Dir.Est.opposee(); //! l'enum « Dir » n'a pas de cas « Est »
    let h = Forme.Rond.aire(); //! « Rond » attend 1 valeur, 0 reçue
    let pas = Pas { vers: d };
    pas.tourne(); //! « tourne » modifie la struct, mais « pas » est déclarée avec « let »
    opposee(); //! méthode inconnue « opposee »
}
