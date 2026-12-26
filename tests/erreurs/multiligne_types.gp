// Une fois lu, c'est une chaîne comme une autre ; les positions suivent les lignes du fichier.
method f(x: int, t: int?) {
    println("""
        ${inconnu} //! nom inconnu « inconnu »

        ${x} et ${t} //! une valeur de type « int? » ne peut pas être affichée
        """);
    println("""
        a
        """ + y); //! nom inconnu « y »
}
