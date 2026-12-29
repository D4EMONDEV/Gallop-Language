// Les appels, et ce qui ne se modifie pas.
method(int) int[].somme2(fois: int) { return sum() * fois; }
method(T) T[].choisi<T>(i: int) { return this[i]; }
method(U[]) T[].vers<T, U>() { return []; }
method string.change() { this = "a"; } //! « this » ne se remplace pas. Solution : renvoie plutôt la nouvelle valeur.
method int[].change() { this = [1]; } //! « this » ne se remplace pas. Solution : change ses éléments.
method int[2].change() { this[0] = 1; }
method int.change() { this++; } //! « this » ne se remplace pas. Solution : renvoie plutôt la nouvelle valeur.
method(int) string.sansFin() { } //! « sansFin » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.

method main() {
    println([1].somme2()); //! « int[].somme2(int) » attend 1 argument, et tu n'en donnes pas.
    println([1].somme2("a")); //! Pour l'argument « fois » de « somme2 », j'attendais un « int », et tu donnes un « string ».
    println([1.5].somme2(1)); //! « double[] » n'a pas de méthode « somme2 ».
    println(["a"].choisi<int>(0)); //! Avec ces types, « choisi » s'ajoute à « int[] », pas à « string[] ».
    println([1].choisi(0, 1)); //! « T[].choisi(int) » attend 1 argument, et tu en donnes 2.
    let t: string[] = [1].vers();
    println([1].vers()); //! Je n'arrive pas à deviner U. Solution : écris-le, comme dans « objet.vers<int, string>(...) ».
    let f: int[2] = [1, 2];
    f.change(); //! « change » modifie le tableau, mais « f » est déclaré avec « let ». Solution : déclare-le avec « var ».
    [1, 2].change();
    let g = [1].choisi;
    let h: (int) => string = [1].choisi; //! Pour la variable « h », j'attendais « (int) => string », ce qui ne convient pas à « choisi ».
}
