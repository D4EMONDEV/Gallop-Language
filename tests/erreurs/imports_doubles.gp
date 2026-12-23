import imports_doubles.un;
import imports_doubles.deux;

method(int) commun(n: int) { return n; }

method main() {
    println(pareil(1)); //! « pareil(int) » est déclaré dans imports_doubles/un.gp et dans imports_doubles/deux.gp
    println(pareil("a"));
    println(pareil(1.5));
    let g: (int) => int = pareil; //! « pareil(int) » est déclaré dans
    println(commun(1)); //! « commun(int) » est déclaré dans
    println(Mixte(1)); //! « Mixte » est déclaré dans
    let h = Mixte; //! « Mixte » est déclaré dans
    var i = jetonUn();
    i = jetonDeux(); //! « Jeton (imports_doubles/un.gp) » attendu, « Jeton (imports_doubles/deux.gp) » reçu
    let j: Jeton = i; //! « Jeton » est déclaré dans
    println(Outil.Marteau); //! « Outil » est déclaré dans
    println(match (outil()) { Marteau => 1; Scie => 2; });
}
