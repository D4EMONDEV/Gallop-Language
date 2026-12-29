// Changer une valeur à travers « ?. » : la valeur donnée, et l'endroit où elle va.
class J {
    let nom: string?; var ami: J?; var liste: int[] = []; var n: int = 0; var p: P = P { x: 1 }; let q: P? = P { x: 2 };
    var fixe: int[2] = [1, 2]; var ages: int[string] = [];
    method plus() { n++; }
    method(J) moi() { return this; }
}
struct P { x: int?; method avance() { x ??= 1; } }

method g(a: J?, t: int[]?, f: int[2]?) {
    a?.fixe[2] = 1; //! La place 2 n'existe pas : celles d'un « int[2] » vont de 0 à 1.
    a?.ages[1] = 1; //! Pour la clé, j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    a?.absent = 1; //! « J » n'a pas de champ « absent ».
    a?.n = println("a"); //! Cet appel ne renvoie aucune valeur.
    a?.n = inconnu; //! Je ne connais pas le nom « inconnu ».
    a?.n = 1; println(a.n); //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    t[0] = 1; //! Cette valeur, de type « int[]? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
}

method main() {}
