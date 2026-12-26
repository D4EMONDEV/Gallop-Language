class J {
    let nom: string = "j"; var ami: J?; var liste: int[] = []; private let cache: int = 3;
    method salue() {}
    method(int) double_(x: int) { return x * 2; }
    static let MAX = 3;
}
enum Sens { Nord, Sud }
method(J) sure() { return J { }; }
method f(a: J?, n: int?) {
    a?.double_("x"); //! argument « x » de « double_ » : « int » attendu, « string » reçu
    let g: string = a?.nom; //! mais cette valeur peut être null ; donnez une autre valeur avec « ?? »
    let h = J?.MAX; //! « J » est un type, jamais null ; écrivez J.MAX
    let i = Sens?.Nord; //! « Sens » est un type, jamais null ; écrivez Sens.Nord
    let k = n?.x; //! « int » n'a pas de champs
    let l = null?.x; //! « ?. » est inutile : cette valeur est toujours null
    println(a?.MAX ?? 0); //! « MAX » est « static » : ce membre appartient au type ; écrivez J.MAX
    println(a?.cache ?? 0); //! « cache » est « private »
    a?.salue();
    println(a.nom); //! cette valeur de type « J? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
    let z: int = n; //! variable « z » : « int » attendu, mais cette valeur peut être null ; testez-la avec « != null », ou utilisez « ?? » ou « ! »
    a?.double_(a.double_(1)); // dans les parenthèses, « a » n'est pas null
    println(a.nom); //! cette valeur de type « J? » peut être null
    if (a?.nom == "x") { println(a.nom); } else { println(a.nom); } //! cette valeur de type « J? » peut être null
    if (a?.nom != "x") { println(a.nom); } //! cette valeur de type « J? » peut être null
    if (a?.nom == null) { println(a.nom); } //! cette valeur de type « J? » peut être null
    if (a?.nom == "x" || n == 3) { println(n + 1); } //! peut être null ; testez-la d'abord avec « != null », ou donnez une autre valeur avec « ?? »
}
