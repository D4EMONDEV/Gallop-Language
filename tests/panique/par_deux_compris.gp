// Un tour de trop dans une boucle qui avance par deux : « <= » au lieu de « < ». Rien n'est écrit après le tableau.
method double2(t: int[]) { var i = 0; while (i <= t.length) { t[i] = t[i] * 2; i++; } }      //! par_deux_compris.gp:2:70 La place 11 n'existe pas : le tableau a 11 éléments, de 0 à 10.

method main() {
    let voisin = [7; 8].copy();
    let t = (1..11).toArray();
    let autre = [7; 8].copy();
    println("${t.length} ${voisin} ${autre}");
    double2(t);
}
