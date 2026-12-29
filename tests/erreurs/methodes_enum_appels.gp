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
    Dir.opposee(); //! « opposee » est une méthode : elle s'appelle sur une valeur. Solution : écris « Dir.Nord.opposee(...) ».
    let a = Dir.opposee; //! « opposee » est une méthode : elle s'appelle sur une valeur. Solution : écris « Dir.Nord.opposee(...) ».
    let b = d.absente(); //! « Dir » n'a pas de méthode « absente ».
    let c = d.opposee(1); //! « opposee() » n'attend aucun argument, et tu en donnes 1.
    let e: Dir? = cherche();
    e.opposee(); //! « e », de type « Dir? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    d.Nord(); //! « Dir » n'a pas de méthode « Nord ».
    let f = d.Sud; //! « Dir » n'a pas de champ « Sud ». Solution : les données d'un cas se lisent avec « is » ou « match ».
    let g = Dir.Est.opposee(); //! L'enum « Dir » n'a pas de cas « Est ».
    let h = Forme.Rond.aire(); //! « Rond » attend 1 valeur, et tu n'en donnes pas. Solution : écris « Forme.Rond(r: double) ».
    let pas = Pas { vers: d };
    pas.tourne(); //! « tourne » modifie la struct, mais « pas » est déclaré avec « let ». Solution : déclare-le avec « var ».
    opposee(); //! Je ne connais pas la méthode « opposee ».
}
