// Une vérification sortie d'une boucle arrête le programme au même moment : ce qui précède est déjà affiché, et rien de plus.
method affiche(t: int[], k: int, fois: int) {
    for (let i in 1..fois) { println("tour ${i}"); println(t[k]); }     //! boucles_arret.gp:3:60 La place 3 n'existe pas : le tableau a 3 éléments, de 0 à 2.
}
method(int) additionne(t: int[], k: int, fois: int) {
    var s = 0;
    for (let i in 1..fois) { s += t[k]; }           // aucun tour : aucune erreur
    return s;
}
method main() {
    let t = [10, 20, 30];
    println("${additionne(t, 7, 0)} ${additionne(t, 2, 2)}");
    affiche(t, 9, 0);
    affiche(t, 1, 2);
    affiche(t, 3, 2);
}
