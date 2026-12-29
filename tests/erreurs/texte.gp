method main() {
    var s = "abc";
    s[0] = 'x'; //! Tu ne peux pas changer un caractère d'un texte. Solution : fais un nouveau texte.
    s.length = 2; //! Tu ne peux pas changer la longueur directement. Solution : ajoute ou retire des éléments.
    let a: string = 'a'; //! Pour la variable « a », j'attendais un « string », et tu donnes un « char ». Solution : utilise « string(...) » ou « "${...}" ».
    let b: char = "a"; //! Pour la variable « b », j'attendais un « char », et tu donnes un « string ».
    let c = 'a' + 'b'; //! « + » ne s'applique pas à un « char » et un « char ».
    let d = 'a' + 1; //! « + » ne s'applique pas à un « char » et un « int ».
    if ('a' == "a") {} //! « == » ne s'applique pas à un « char » et un « string ». Solution : un seul caractère s'écrit entre apostrophes, « 'a' ».
    let e = char("a"); //! Je ne sais pas transformer un « string » en « char ».
    let f = int("5"); //! Je ne sais pas transformer un « string » en « int ». Solution : utilise « texte.toInt() ».
    let g = double("5"); //! Je ne sais pas transformer un « string » en « double ». Solution : utilise « texte.toDouble() ».
    let h = float('a'); //! Je ne sais pas transformer un « char » en « float ».
    s.substring(); //! « substring » attend 1 ou 2 arguments, et tu n'en donnes pas.
    s.substring("a"); //! Pour l'argument de « substring », j'attendais un « int », et tu donnes un « string ».
    s.contains(5); //! Pour l'argument de « contains », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    s.trim(1); //! « trim » attend 0 argument, et tu en donnes 1.
    s.majuscule(); //! « string » n'a pas de méthode « majuscule ».
    println(s.trim); //! « trim » est une méthode. Solution : pour l'appeler, écris « trim() ».
}
method readLine() {} //! « readLine » est déjà une méthode de Gallop. Solution : choisis un autre nom.
