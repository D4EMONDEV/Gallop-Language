struct Point { x: int; method avance() { x++; } }
class Boite { let fixe: int[2]; var libre: int[2]; }

method(int[2]) deux() { return [1, 2]; }
method lit(t: int[]) {}

method parametre(t: int[3]) {
    t[0] = 1; //! le paramètre « t » n'est pas modifiable ; copiez-le dans une « var »
    t.sort(); //! « sort » modifie le tableau, mais le paramètre « t » n'est pas modifiable
}

method main() {
    let a: int[3] = [1, 2, 3];
    a[0] = 5; //! « a » est déclarée avec « let » et n'est pas modifiable
    a.reverse(); //! « reverse » modifie le tableau, mais « a » est déclarée avec « let »
    let p: Point[2] = [Point { x: 1 }; 2];
    p[0].avance(); //! « avance » modifie la struct, mais « p » est déclarée avec « let »
    p[0].x = 2; //! « p » est déclarée avec « let »
    let b = Boite { fixe: a.slice(1), libre: [1, 2] }; //! champ « fixe » : « int[2] » attendu, « int[] » reçu
    b.fixe[0] = 1; //! le champ « fixe » est déclaré avec « let »
    b.fixe.sortBy(x => x); //! « sortBy » modifie le tableau, mais le champ « fixe » est déclaré avec « let »
    b.libre[0] = 1;
    b.libre.sort();
    deux()[0] = 1; //! affectation dans une copie temporaire
    deux().sort(); //! « sort » modifie le tableau, mais cette valeur est une copie temporaire
    let d: int[2][string] = [];
    d["a"]![0] = 1; //! « ! » donne ici une copie
    lit(a); //! argument « t » de « lit » : « int[] » attendu, « int[3] » reçu ; copy() en donne une copie extensible
    let e: int[2] = a; //! « int[2] » attendu, « int[3] » reçu
    println(a < a); //! « < » ne s'applique pas à « int[3] » et « int[3] »
    println(a.toString()); //! « int[3] » n'a pas de méthode « toString » ; utilisez string(...)
}
