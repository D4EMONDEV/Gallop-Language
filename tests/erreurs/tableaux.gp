class P { var pv: int = 1; }

method f(t: P?[]) {}
method g(t: int[]) {}
method g(t: string[]) {}

method main() {
    let a = []; //! Je n'arrive pas à deviner le type des éléments de « a ». Solution : écris-le, « a: type[] = ... », ou « type[clé] » pour un dictionnaire.
    let b = [1, "x"]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int » et « string ».
    let c: int[] = [1, 2.5]; //! Pour un élément de tableau, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let d: int[] = 5; //! Pour la variable « d », j'attendais un « int[] », et tu donnes un « int ».
    let e: int[] = null; //! Pour la variable « e », j'attendais un « int[] », et tu donnes null. Solution : pour accepter null, déclare le type « int[]? ».
    let p = [P {}];
    f(p); //! Pour l'argument « t » de « f », j'attendais un « P?[] », et tu donnes un « P[] ».
    f([P {}, null]);
    p[0].pv = 2;
    p["0"]; //! Pour l'indice, j'attendais un « int », et tu donnes un « string ». | Cette ligne ne fait rien.
    println(p[1.5].pv); //! Pour l'indice, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    println(5[0]); //! « [ ] » s'applique aux tableaux, aux dictionnaires et aux textes, pas à « int ».
    p.push(1); //! Pour l'argument de « push », j'attendais un « P », et tu donnes un « int ».
    p.push(); //! « push » attend 1 argument, et tu n'en donnes pas. Solution : écris « push(valeur) ».
    p.pop(1); //! « pop » attend 0 argument, et tu en donnes 1.
    p.ajoute(1); //! « P[] » n'a pas de méthode « ajoute ».
    println(p.push); //! « push » est une méthode. Solution : pour l'appeler, écris « push() ».
    println(p.taille); //! « P[] » n'a pas de champ « taille ».
    p.length = 0; //! Tu ne peux pas changer la longueur directement. Solution : ajoute ou retire des éléments.
}
