// Changer une valeur à travers « ?. » : la valeur donnée, et l'endroit où elle va.
class J {
    let nom: string?; var ami: J?; var liste: int[] = []; var n: int = 0; var p: P = P { x: 1 }; let q: P? = P { x: 2 };
    var fixe: int[2] = [1, 2]; var ages: int[string] = [];
    method plus() { n++; }
    method(J) moi() { return this; }
}
struct P { x: int?; method avance() { x ??= 1; } }

method g(a: J?, t: int[]?, f: int[2]?) {
    a?.fixe[2] = 1; //! indice 2 hors limites
    a?.ages[1] = 1; //! « string » attendu, « int » reçu
    a?.absent = 1; //! « J » n'a pas de champ « absent »
    a?.n = println("a"); //! cet appel ne renvoie aucune valeur
    a?.n = inconnu; //! nom inconnu « inconnu »
    a?.n = 1; println(a.n); //! cette valeur de type « J? » peut être null
    t[0] = 1; //! cette valeur de type « int[]? » peut être null
}

method main() {}
