struct Point { x: int; }

method main() {
    let nom = "Zoé";
    nom.toUpper(); //! « toUpper » ne change pas le texte, elle en donne un nouveau ; écrivez par exemple : texte = texte.toUpper()
    'a'.toLower(); //! « toLower » ne change pas le texte, elle en donne un nouveau
    println(nom.toUpper(1)); //! « toUpper » attend 0 argument, 1 reçu
    println('a'.toUpper('b')); //! « toUpper » n'attend aucun argument, 1 reçu : toUpper()
    println(nom.upper()); //! « string » n'a pas de méthode « upper » ; utilisez toUpper()
    println(nom.toLowerCase()); //! « string » n'a pas de méthode « toLowerCase » ; utilisez toLower()
    println('a'.lower()); //! « char » n'a pas de méthode « lower » ; utilisez toLower()
    println((5).toUpper()); //! « int » n'a pas de méthode « toUpper »
    println(["a"].toUpper()); //! « string[] » n'a pas de méthode « toUpper »
    println(Point { x: 1 }.toLower()); //! « Point » n'a pas de méthode « toLower »
    let peut = readLine();
    println(peut.toUpper()); //! cette valeur de type « string? » peut être null
    println(peut?.toUpper()); //! une valeur de type « string? » ne peut pas être affichée
    let s: string = 'a'.toUpper().toUpper; //! « toUpper » est une méthode ; pour l'appeler, écrivez toUpper()
    let c: char = "a".toUpper(); //! « char » attendu, « string » reçu
    let f = nom.toLower; //! « toLower » est une méthode ; pour l'appeler, écrivez toLower()
}
