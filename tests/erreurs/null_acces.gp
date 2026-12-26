class J {
    let nom: string = "j"; var ami: J?; var liste: int[] = []; private let cache: int = 3;
    method salue() {}
    method(int) double_(x: int) { return x * 2; }
    static let MAX = 3;
}
enum Sens { Nord, Sud }
method(J) sure() { return J { }; }
method f(a: J?, n: int?) {
    let b = sure()?.nom; //! « ?. » est inutile : « J » n'est jamais null
    sure()?.double_(inconnu); //! « ?. » est inutile : « J » n'est jamais null | nom inconnu « inconnu »
    println(a?.nom); //! ne peut pas être affichée ; testez d'abord qu'elle n'est pas null, ou donnez une autre valeur avec « ?? »
    println(a?.nom.length); //! une valeur de type « int? » ne peut pas être affichée
    println((a?.nom).length ?? 0); //! cette valeur de type « string? » peut être null ; continuez avec « ?. »
    (a?.liste).push(3); //! cette valeur de type « int[]? » peut être null ; continuez avec « ?. »
    println(a?.ami.nom ?? ""); //! cette valeur de type « J? » peut être null ; continuez avec « ?. »
    println(a?.nom.absent ?? ""); //! « string » n'a pas de
    a?.liste.length; //! cette expression n'a aucun effet
    sure()?.nom.length; //! « ?. » est inutile : « J » n'est jamais null
    println(a?.salue().nom ?? ""); //! cet appel ne renvoie aucune valeur
    let g = a?.liste.map(x => a.nom.length + x); println(a.nom); //! cette valeur de type « J? » peut être null
    a?.nom; //! cette expression n'a aucun effet
    let c = a?.salue; //! « salue » est une méthode ; après « ?. », il faut l'appeler : ?.salue(...)
    let d = a?.salue(); //! cet appel ne renvoie aucune valeur
    a?.absent(); //! « J » n'a pas de méthode « absent »
    let e = a?.absent; //! « J » n'a pas de champ « absent »
}
