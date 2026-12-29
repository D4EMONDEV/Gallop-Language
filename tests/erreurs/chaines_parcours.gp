// all, any, find et filter sur un texte.
method(bool) estNote(n: int) { return n > 0; }
method main() {
    let code = "abc";
    println(code.all()); //! « all » attend 1 argument, et tu n'en donnes pas. Solution : écris « all(x => condition) ».
    println(code.any(c => true, 2)); //! « any » attend 1 argument, et tu en donnes 2. Solution : écris « any(x => condition) ».
    println(code.find(c => c)); //! Pour la condition de « find », j'attendais un « bool », et tu donnes un « char ». | Je ne sais pas afficher un « char? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(code.filter(c => c != "a")); //! « != » ne s'applique pas à un « char » et un « string ». Solution : un seul caractère s'écrit entre apostrophes, « 'a' ».
    println(code.all((c: string) => c != "a")); //! Les caractères d'un texte sont de type « char », pas « string ».
    println(code.all((c, d) => c != d)); //! La fonction donnée à « all » reçoit un seul élément. Solution : écris « all(x => condition) ».
    println(code.all(estNote)); //! Pour l'argument « n » de « estNote », j'attendais un « int », et tu donnes un « char ».
    println(code.all('a')); //! « all » attend une fonction à appeler pour chaque élément. Solution : écris « all(x => condition) ».
    println(code.chars()); //! « string » n'a pas de méthode « chars ». Solution : un texte se parcourt directement, « for (let c in texte) » ou « texte.all(c => ...) ».
    println(code.map(c => c)); //! « string » n'a pas de méthode « map ». Solution : un texte se parcourt directement, « for (let c in texte) » ou « texte.all(c => ...) ».
    let premier: char = code.find(c => c != ' '); //! Pour la variable « premier », j'attendais un « char », mais cette valeur, de type « char? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let liste: char[] = code.filter(c => c != ' '); //! Pour la variable « liste », j'attendais un « char[] », et tu donnes un « string ».
    code.all(c => c != ' '); //! « all » donne une réponse, et personne ne la lit. Solution : garde-la, « let x = ... », ou écris « for (let x in t) { ... } » pour faire quelque chose avec chacun.
    let f = code.all; //! « all » est une méthode. Solution : pour l'appeler, écris « all() ».
    println([1, 2].all((c: string) => c != "a")); //! Les éléments de ce tableau sont de type « int », pas « string ».
}
