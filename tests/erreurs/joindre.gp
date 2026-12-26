class Chien { }
class Chat { }
class Sac { let t: int[] = []; method plus(x: int[]) { t += x; } } //! « += » ne dit pas si le tableau est modifié : t.pushAll(x) l'ajoute au même tableau, t + x en donne un nouveau
method(int[]?) peut() { return null; }
method main() {
    var a = [1, 2];
    let c = a;
    a += [3]; //! « += » ne dit pas si le tableau est modifié : a.pushAll([3]) l'ajoute au même tableau, a = a + [3] fait un nouveau tableau
    c += a; //! « += » ne dit pas si le tableau est modifié : c.pushAll(a) l'ajoute au même tableau, c + a en donne un nouveau
    a += 3; //! « += » ne s'applique pas à « int[] » ; pour ajouter une valeur : a.push(3)
    a += "x"; //! « += » ne s'applique pas à « int[] » et « string »
    a += [1000000000, 2000000000, 3000000000]; //! a.pushAll(autre) l'ajoute au même tableau, a = a + autre fait un nouveau tableau
    var f: int[2] = [1, 2];
    f += [1]; //! « += » ne s'applique pas à « int[2] » ; sa longueur ne change pas, mais f + [1] donne un nouveau tableau
    f += 1; //! « += » ne s'applique pas à « int[2] » et « int »
    let z = a + 3; //! « + » ne s'applique pas à « int[] » et « int » ; pour une seule valeur, mettez-la entre crochets : tableau + [valeur]
    let y = 3 + a; //! « + » ne s'applique pas à « int » et « int[] » ; pour une seule valeur, mettez-la entre crochets : [valeur] + tableau
    let x = a + ["x"]; //! « + » ne réunit pas « int[] » et « string[] » : leurs éléments n'ont pas le même type
    let w = [] + []; //! impossible de deviner le type des éléments de ces tableaux
    let v = a + peut(); //! « + » : cette valeur de type « int[]? » peut être null
    let u = [Chien { }] + [Chat { }]; //! « + » ne réunit pas « Chien[] » et « Chat[] » : leurs éléments n'ont pas le même type ; ajoutez-les, avec pushAll, à un tableau d'un type commun
    let g = a + [b => b]; //! « + » ne réunit pas « int[] » et ce tableau : leurs éléments n'ont pas le même type
    a + c; //! cette expression n'a aucun effet ; pour ajouter à la fin d'un tableau : a.pushAll(b)
    let o: int[4] = f + f; //! variable « o » : « int[4] » attendu, « int[] » reçu
}
