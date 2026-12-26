// all, any, find et filter sur un texte.
method(bool) estNote(n: int) { return n > 0; }
method main() {
    let code = "abc";
    println(code.all()); //! « all » attend 1 argument, 0 reçu : all(x => condition)
    println(code.any(c => true, 2)); //! « any » attend 1 argument, 2 reçus : any(x => condition)
    println(code.find(c => c)); //! condition de « find » : « bool » attendu, « char » reçu | une valeur de type « char? » ne peut pas être affichée ; testez d'abord qu'elle n'est pas null, ou donnez une autre valeur avec « ?? »
    println(code.filter(c => c != "a")); //! « != » ne s'applique pas à « char » et « string »
    println(code.all((c: string) => c != "a")); //! les caractères d'un texte sont de type « char », pas « string »
    println(code.all((c, d) => c != d)); //! la fonction donnée à « all » reçoit un seul élément : all(x => condition)
    println(code.all(estNote)); //! argument « n » de « estNote » : « int » attendu, « char » reçu
    println(code.all('a')); //! « all » attend une fonction à appeler pour chaque élément : all(x => condition)
    println(code.chars()); //! « string » n'a pas de méthode « chars » ; un texte se parcourt directement : for (let c in texte), ou texte.all(c => ...)
    println(code.map(c => c)); //! « string » n'a pas de méthode « map » ; un texte se parcourt directement : for (let c in texte), ou texte.all(c => ...)
    let premier: char = code.find(c => c != ' '); //! variable « premier » : « char » attendu, mais cette valeur peut être null ; testez-la en la nommant, if (let x = ...), ou utilisez « ?? » ou « ! »
    let liste: char[] = code.filter(c => c != ' '); //! variable « liste » : « char[] » attendu, « string » reçu
    code.all(c => c != ' ');
    let f = code.all; //! « all » est une méthode ; pour l'appeler, écrivez all()
    println([1, 2].all((c: string) => c != "a")); //! les éléments de ce tableau sont de type « int », pas « string »
}
