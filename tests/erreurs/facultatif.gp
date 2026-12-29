struct A { a: A?; } //! La struct « A » se contient elle-même. Pourquoi : sa taille serait infinie. Solution : utilise une classe.
class C { weak var x: int?; } //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».

method f(n: int) {}

method main() {
    let n = "5".toInt();
    println(n + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    println(n); //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    f(n); //! Pour l'argument « n » de « f », j'attendais un « int », mais « n », de type « int? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    if (n > 5) {} //! « > » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    if (n == "5") {} //! « == » ne s'applique pas à un « int? » et un « string ».
    let s = readLine();
    println(s.length); //! « s », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(s.trim()); //! « s », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(s[0]); //! « s », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    for (let c in s) {} //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « string? ».
    var x: int? = 1;
    x += 1;
    x = null;
    x += 1; //! « += » ne s'applique pas à un « int? ».
    let y: int = null; //! Pour la variable « y », j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    readLine("a", "b"); //! « readLine » attend au plus un message, et tu en donnes 2.
    let d: double? = n; //! Pour la variable « d », j'attendais un « double? », et tu donnes un « int? ».
    let z = 5!; //! « ! » ne sert à rien ici : « int » n'est jamais null. Solution : retire-le.
}
