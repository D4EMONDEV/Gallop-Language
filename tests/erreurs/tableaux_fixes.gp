struct Point { x: int; method avance() { x++; } }
class Boite { let fixe: int[2]; var libre: int[2]; }

method(int[2]) deux() { return [1, 2]; }
method lit(t: int[]) {}

method parametre(t: int[3]) {
    t[0] = 1; //! Tu ne peux pas changer le paramètre « t ». Solution : copie-le dans une « var ».
    t.sort(); //! « sort » modifie le tableau, mais « t » est un paramètre : tu ne peux pas le changer. Solution : copie-le dans une « var ».
}

method main() {
    let a: int[3] = [1, 2, 3];
    a[0] = 5; //! Tu ne peux plus changer « a » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    a.reverse(); //! « reverse » modifie le tableau, mais « a » est déclaré avec « let ». Solution : déclare-le avec « var ».
    let p: Point[2] = [Point { x: 1 }; 2];
    p[0].avance(); //! « avance » modifie la struct, mais « p » est déclaré avec « let ». Solution : déclare-le avec « var ».
    p[0].x = 2; //! Tu ne peux plus changer « p » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    let b = Boite { fixe: a.slice(1), libre: [1, 2] }; //! Pour le champ « fixe », j'attendais un « int[2] », et tu donnes un « int[] ».
    b.fixe[0] = 1; //! Tu ne peux plus changer « fixe » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    b.fixe.sortBy(x => x); //! « sortBy » modifie le tableau, mais le champ « fixe » est déclaré avec « let ».
    b.libre[0] = 1;
    b.libre.sort();
    deux()[0] = 1; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    deux().sort(); //! « sort » modifie le tableau, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».
    let d: int[2][string] = [];
    d["a"]![0] = 1; //! « ! » donne ici une copie : la changer ne servirait à rien. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    lit(a); //! Pour l'argument « t » de « lit », j'attendais un « int[] », et tu donnes un « int[3] ». Solution : « copy() » en donne une copie extensible.
    let e: int[2] = a; //! Pour la variable « e », j'attendais un « int[2] », et tu donnes un « int[3] ».
    println(a < a); //! « < » ne s'applique pas à un « int[3] » et un « int[3] ».
    println(a.toString()); //! « int[3] » n'a pas de méthode « toString ». Solution : utilise « string(...) ».
}
