class J {
    let nom: string = "j"; var ami: J?; var liste: int[] = []; private let cache: int = 3;
    method salue() {}
    method(int) double_(x: int) { return x * 2; }
    static let MAX = 3;
}
enum Sens { Nord, Sud }
method(J) sure() { return J { }; }
method f(a: J?, n: int?) {
    a?.double_("x"); //! Pour l'argument « x » de « double_ », j'attendais un « int », et tu donnes un « string ».
    let g: string = a?.nom; //! Pour la variable « g », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : donne une autre valeur avec « ?? ».
    let h = J?.MAX; //! « J » est un type, jamais null. Solution : écris « J.MAX ».
    let i = Sens?.Nord; //! « Sens » est un type, jamais null. Solution : écris « Sens.Nord ».
    let k = n?.x; //! « int » n'a pas de champs.
    let l = null?.x; //! « ?. » ne sert à rien ici : cette valeur est toujours null.
    println(a?.MAX ?? 0); //! « MAX » est « static » : il appartient au type, pas à un objet. Solution : écris « J.MAX ».
    println(a?.cache ?? 0); //! « cache » est « private » : seules les méthodes de « J » peuvent s'en servir.
    a?.salue();
    println(a.nom); //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    let z: int = n; //! Pour la variable « z », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    a?.double_(a.double_(1)); // dans les parenthèses, « a » n'est pas null
    println(a.nom); //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    if (a?.nom == "x") { println(a.nom); } else { println(a.nom); } //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    if (a?.nom != "x") { println(a.nom); } //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    if (a?.nom == null) { println(a.nom); } //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    if (a?.nom == "x" || n == 3) { println(n + 1); } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
}
