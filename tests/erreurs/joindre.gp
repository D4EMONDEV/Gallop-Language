class Chien { }
class Chat { }
class Sac { let t: int[] = []; method plus(x: int[]) { t += x; } } //! « += » ne dit pas si le tableau est modifié. Solution : « t.pushAll(x) » l'ajoute au même tableau, et « t + x » en donne un nouveau.
method(int[]?) peut() { return null; }
method main() {
    var a = [1, 2];
    let c = a;
    a += [3]; //! « += » ne dit pas si le tableau est modifié. Solution : « a.pushAll([3]) » l'ajoute au même tableau, et « a = a + [3] » en fait un nouveau.
    c += a; //! « += » ne dit pas si le tableau est modifié. Solution : « c.pushAll(a) » l'ajoute au même tableau, et « c + a » en donne un nouveau.
    a += 3; //! « += » ne s'applique pas à un « int[] ». Solution : pour ajouter une valeur, écris « a.push(3) ».
    a += "x"; //! « += » ne s'applique pas à un « int[] » et un « string ».
    a += [1000000000, 2000000000, 3000000000]; //! « += » ne dit pas si le tableau est modifié. Solution : « a.pushAll(autre) » l'ajoute au même tableau, et « a = a + autre » en fait un nouveau.
    var f: int[2] = [1, 2];
    f += [1]; //! « += » ne s'applique pas à un « int[2] ». Solution : sa longueur ne change pas, mais « f + [1] » donne un nouveau tableau.
    f += 1; //! « += » ne s'applique pas à un « int[2] » et un « int ».
    let z = a + 3; //! « + » ne s'applique pas à un « int[] » et un « int ». Solution : pour une seule valeur, mets-la entre crochets, « tableau + [valeur] ».
    let y = 3 + a; //! « + » ne s'applique pas à un « int » et un « int[] ». Solution : pour une seule valeur, mets-la entre crochets, « [valeur] + tableau ».
    let x = a + ["x"]; //! « + » ne réunit pas « int[] » et « string[] » : leurs éléments n'ont pas le même type.
    let w = [] + []; //! Je n'arrive pas à deviner le type des éléments de ces tableaux.
    let v = a + peut(); //! « + » ne marche pas avec null, et cette valeur de type « int[]? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    let u = [Chien { }] + [Chat { }]; //! « + » ne réunit pas « Chien[] » et « Chat[] » : leurs éléments n'ont pas le même type. Solution : ajoute-les, avec « pushAll », à un tableau d'un type commun.
    let g = a + [b => b]; //! « + » ne réunit pas « int[] » et ce tableau : leurs éléments n'ont pas le même type.
    a + c; //! Cette ligne ne fait rien. Solution : pour ajouter à la fin d'un tableau, écris « a.pushAll(b) ».
    let o: int[4] = f + f; //! Pour la variable « o », j'attendais un « int[4] », et tu donnes un « int[] ».
}
