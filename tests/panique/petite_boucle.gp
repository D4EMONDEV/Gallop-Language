// Le compilateur écrit les tours d'une petite boucle l'un après l'autre : la dernière lecture sort du tableau, mais ce qui la précède s'affiche.
method somme(t: int[]) {
    for (let i in 0..<3) {
        var s = 0;
        for (let k in 0..2) {
            s += t[i + k];      //! petite_boucle.gp:6:18
        }
        println("à partir de ${i} : ${s}");
    }
}

method main() {
    somme([1, 2, 3, 4, 5]);
    somme([1, 2, 3, 4]);
}
