struct V { x: int; }
class P { let nom: string; var v: V; let fixe: V; }

method(V) cree() { return V { x: 1 }; }

method f(a: int, v: V) {
    a = 2; //! Tu ne peux pas changer le paramètre « a ». Solution : copie-le dans une « var ».
    v.x = 1; //! Tu ne peux pas changer le paramètre « v ». Solution : copie-le dans une « var ».
    let a = 3; //! « a » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
}

method main() {
    let n = 1;
    n = 2; //! Tu ne peux plus changer « n » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    n++; //! Tu ne peux plus changer « n » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    let v = V { x: 1 };
    v.x = 2; //! Tu ne peux plus changer « v » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    let p = P { nom: "a", v: v, fixe: v };
    p.v.x = 3;
    p.nom = "b"; //! Tu ne peux plus changer « nom » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    p.fixe.x = 1; //! Tu ne peux plus changer « fixe » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    cree().x = 5; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    "abc".length = 2; //! Tu ne peux pas changer la longueur directement. Solution : ajoute ou retire des éléments.
    var s = "a";
    s -= "b"; //! « -= » ne s'applique pas à un « string ».
    var i = 1;
    i += 1.5; //! Pour cette affectation, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    i /= 0; //! On ne peut pas diviser par zéro. Pourquoi : une division par 0 n'a pas de résultat.
    let n = 3; //! « n » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
    { let n = 4; }
}
