class J {
    let nom: string = "j"; var ami: J?; var liste: int[] = []; private let cache: int = 3;
    method salue() {}
    method(int) double_(x: int) { return x * 2; }
    static let MAX = 3;
}
enum Sens { Nord, Sud }
method(J) sure() { return J { }; }
method f(a: J?, n: int?) {
    let b = sure()?.nom; //! « ?. » ne sert à rien ici : « J » n'est jamais null.
    sure()?.double_(inconnu); //! « ?. » ne sert à rien ici : « J » n'est jamais null. | Je ne connais pas le nom « inconnu ».
    println(a?.nom); //! Je ne sais pas afficher un « string? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(a?.nom.length); //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println((a?.nom).length ?? 0); //! Cette valeur, de type « string? », est peut-être null. Solution : continue avec « ?. », ou donne une autre valeur avec « ?? ».
    (a?.liste).push(3); //! Cette valeur, de type « int[]? », est peut-être null. Solution : continue avec « ?. », ou donne une autre valeur avec « ?? ».
    println(a?.ami.nom ?? ""); //! Cette valeur, de type « J? », est peut-être null. Solution : continue avec « ?. », ou donne une autre valeur avec « ?? ».
    println(a?.nom.absent ?? ""); //! « string » n'a pas de champ « absent ».
    a?.liste.length; //! Cette ligne ne fait rien.
    sure()?.nom.length; //! « ?. » ne sert à rien ici : « J » n'est jamais null.
    println(a?.salue().nom ?? ""); //! Cet appel ne renvoie aucune valeur.
    let g = a?.liste.map(x => a.nom.length + x); println(a.nom); //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    a?.nom; //! Cette ligne ne fait rien.
    let c = a?.salue; //! « salue » est une méthode : après « ?. », il faut l'appeler. Solution : écris « ?.salue(...) ».
    let d = a?.salue(); //! Cet appel ne renvoie aucune valeur.
    a?.absent(); //! « J » n'a pas de méthode « absent ».
    let e = a?.absent; //! « J » n'a pas de champ « absent ».
}
