// Changer une valeur à travers « ?. » : les règles d'une affectation ordinaire, et rien si l'objet est null.
class J {
    let nom: string?; var ami: J?; var liste: int[] = []; var n: int = 0; var p: P = P { x: 1 }; let q: P? = P { x: 2 };
    var fixe: int[2] = [1, 2]; var ages: int[string] = [];
    method plus() { n++; }
    method(J) moi() { return this; }
}
struct P { x: int?; method avance() { x ??= 1; } }

method f(j: J, a: J?) {
    a?.nom = "a"; //! Tu ne peux plus changer « nom » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    a?.n = "a"; //! Pour cette affectation, j'attendais un « int », et tu donnes un « string ».
    a?.n ??= 3; //! « ??= » ne sert à rien ici : « int » n'est jamais null.
    a?.n = a.n;
    a.n = 3; //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    j?.n = 3; //! « ?. » ne sert à rien ici : « J » n'est jamais null.
    j.q?.x = 3; //! « ?. » donne ici une copie : la changer ne servirait à rien. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    j.q?.x ??= 3; //! « ?. » donne ici une copie : la changer ne servirait à rien. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    a?.liste.length = 3; //! Tu ne peux pas changer la longueur directement. Solution : ajoute ou retire des éléments.
    a?.plus() = 3; //! Cet appel ne renvoie aucune valeur.
    a?.moi().n = 3;
    a?.moi() = j; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    (a?.liste) = []; //! Entre parenthèses, « ?. » ne donne qu'une valeur. Solution : pour changer ce champ, retire-les.
    a?.p.x = "a"; //! Pour cette affectation, j'attendais un « int? », et tu donnes un « string ».
    a?.p.x += 1; //! « += » ne s'applique pas à un « int? ».
    a?.q.x = 1; //! Cette valeur, de type « P? », est peut-être null. Solution : continue avec « ?. », ou donne une autre valeur avec « ?? ».
    a?.q?.x = 1; //! « ?. » donne ici une copie : la changer ne servirait à rien. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    a?.q?.avance(); //! « avance » modifie la struct, mais « ?. » donne ici une copie. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
}

method main() {}
