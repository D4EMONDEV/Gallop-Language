// Une fois lu, c'est une chaîne comme une autre ; les positions suivent les lignes du fichier.
method f(x: int, t: int?) {
    println("""
        ${inconnu} //! Je ne connais pas le nom « inconnu ».

        ${x} et ${t} //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
        """);
    println("""
        a
        """ + y); //! Je ne connais pas le nom « y ».
}
