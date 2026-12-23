method main() {
    var s = "abc";
    s[0] = 'x'; //! les chaînes ne sont pas modifiables
    s.length = 2; //! n'est pas modifiable directement
    let a: string = 'a'; //! « string » attendu, « char » reçu ; utilisez string(...)
    let b: char = "a"; //! « char » attendu, « string » reçu
    let c = 'a' + 'b'; //! « + » ne s'applique pas à « char » et « char »
    let d = 'a' + 1; //! « + » ne s'applique pas à « char » et « int »
    if ('a' == "a") {} //! « == » ne s'applique pas
    let e = char("a"); //! conversion impossible de « string » vers « char »
    let f = int("5"); //! utilisez texte.toInt()
    let g = double("5"); //! utilisez texte.toDouble()
    let h = float('a'); //! conversion impossible de « char » vers « float »
    s.substring(); //! « substring » attend 1 ou 2 arguments, 0 reçu
    s.substring("a"); //! argument de « substring » : « int » attendu
    s.contains(5); //! argument de « contains » : « string » attendu
    s.trim(1); //! « trim » attend 0 argument, 1 reçu
    s.majuscule(); //! « string » n'a pas de méthode « majuscule »
    println(s.trim); //! est une méthode
}
method readLine() {} //! méthode intégrée
