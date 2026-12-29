struct Point { x: int; }

method main() {
    let nom = "Zoé";
    nom.toUpper(); //! « toUpper » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « texte = texte.toUpper() ».
    'a'.toLower(); //! « toLower » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « texte = texte.toLower() ».
    println(nom.toUpper(1)); //! « toUpper » attend 0 argument, et tu en donnes 1.
    println('a'.toUpper('b')); //! « toUpper » n'attend aucun argument, et tu en donnes 1. Solution : écris « toUpper() ».
    println(nom.upper()); //! « string » n'a pas de méthode « upper ». Solution : utilise « toUpper() ».
    println(nom.toLowerCase()); //! « string » n'a pas de méthode « toLowerCase ». Solution : utilise « toLower() ».
    println('a'.lower()); //! « char » n'a pas de méthode « lower ». Solution : utilise « toLower() ».
    println((5).toUpper()); //! « int » n'a pas de méthode « toUpper ».
    println(["a"].toUpper()); //! « string[] » n'a pas de méthode « toUpper ».
    println(Point { x: 1 }.toLower()); //! « Point » n'a pas de méthode « toLower ».
    let peut = readLine();
    println(peut.toUpper()); //! « peut », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(peut?.toUpper()); //! Je ne sais pas afficher un « string? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    let s: string = 'a'.toUpper().toUpper; //! « toUpper » est une méthode. Solution : pour l'appeler, écris « toUpper() ».
    let c: char = "a".toUpper(); //! Pour la variable « c », j'attendais un « char », et tu donnes un « string ».
    let f = nom.toLower; //! « toLower » est une méthode. Solution : pour l'appeler, écris « toLower() ».
}
