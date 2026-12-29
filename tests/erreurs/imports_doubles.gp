import imports_doubles.un;
import imports_doubles.deux;

method(int) commun(n: int) { return n; }

method main() {
    println(pareil(1)); //! « pareil(int) » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.pareil » ou « deux.pareil ».
    println(pareil("a"));
    println(pareil(1.5));
    let g: (int) => int = pareil; //! « pareil(int) » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.pareil » ou « deux.pareil ».
    println(commun(1)); //! « commun(int) » est déclaré dans imports_doubles.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « deux.commun » pour l'autre.
    println(Mixte(1)); //! « Mixte » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Mixte » ou « deux.Mixte ».
    let h = Mixte; //! « Mixte » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Mixte » ou « deux.Mixte ».
    var i = jetonUn();
    i = jetonDeux(); //! Pour cette affectation, j'attendais un « Jeton (imports_doubles/un.gp) », et tu donnes un « Jeton (imports_doubles/deux.gp) ».
    let j: Jeton = i; //! « Jeton » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Jeton » ou « deux.Jeton ».
    println(Outil.Marteau); //! « Outil » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Outil » ou « deux.Outil ».
    println(match (outil()) { Marteau => 1; Scie => 2; });
}
