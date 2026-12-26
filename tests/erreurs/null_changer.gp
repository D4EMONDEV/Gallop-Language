// Changer une valeur à travers « ?. » : les règles d'une affectation ordinaire, et rien si l'objet est null.
class J {
    let nom: string?; var ami: J?; var liste: int[] = []; var n: int = 0; var p: P = P { x: 1 }; let q: P? = P { x: 2 };
    var fixe: int[2] = [1, 2]; var ages: int[string] = [];
    method plus() { n++; }
    method(J) moi() { return this; }
}
struct P { x: int?; method avance() { x ??= 1; } }

method f(j: J, a: J?) {
    a?.nom = "a"; //! le champ « nom » est déclaré avec « let » et n'est pas modifiable
    a?.n = "a"; //! affectation : « int » attendu, « string » reçu
    a?.n ??= 3; //! « ??= » est inutile : « int » n'est jamais null
    a?.n = a.n;
    a.n = 3; //! cette valeur de type « J? » peut être null
    j?.n = 3; //! « ?. » est inutile : « J » n'est jamais null
    j.q?.x = 3; //! « ?. » donne ici une copie ; rangez-la dans une « var », modifiez-la, puis réaffectez-la
    j.q?.x ??= 3; //! « ?. » donne ici une copie
    a?.liste.length = 3; //! la longueur n'est pas modifiable directement
    a?.plus() = 3; //! cet appel ne renvoie aucune valeur
    a?.moi().n = 3;
    a?.moi() = j; //! affectation dans une copie temporaire
    (a?.liste) = []; //! entre parenthèses, « ?. » ne donne qu'une valeur ; pour changer ce champ, retirez-les
    a?.p.x = "a"; //! affectation : « int? » attendu, « string » reçu
    a?.p.x += 1; //! « += » ne s'applique pas à « int? »
    a?.q.x = 1; //! cette valeur de type « P? » peut être null ; continuez avec « ?. »
    a?.q?.x = 1; //! « ?. » donne ici une copie
    a?.q?.avance(); //! « avance » modifie la struct
}

method main() {}
