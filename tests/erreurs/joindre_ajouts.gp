method(int[]?) peut() { return null; }
method(int) compte(x: () => void) { return 1; }
method main() {
    let a = [1, 2];
    a.push([3, 4]); //! « push » ajoute une seule valeur. Solution : pour tout un tableau, écris « pushAll(tableau) ».
    a.push(3, 4); //! « push » attend 1 argument, et tu en donnes 2. Solution : écris « push(valeur) ».
    a.insert(0, [1]); //! « insert » ajoute une seule valeur. Solution : pour tout un tableau, écris « insertAll(position, tableau) ».
    a.pushAll(3); //! « pushAll » ajoute tout un tableau. Solution : pour une seule valeur, écris « push(valeur) ».
    a.pushAll(); //! « pushAll » attend 1 argument, et tu n'en donnes pas. Solution : écris « pushAll(tableau) ».
    a.pushAll(["x"]); //! Pour un élément de tableau, j'attendais un « int », et tu donnes un « string ».
    a.pushAll(["x": 1]); //! « pushAll » ajoute un tableau, pas un dictionnaire. Solution : donne ses clés, avec « keys() », ou ses valeurs, avec « values() ».
    a.pushAll(peut()); //! Pour l'argument de « pushAll », j'attendais un « int[] », mais cette valeur, de type « int[]? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    a.pushAll("abc"); //! Pour l'argument de « pushAll », j'attendais un « int[] », et tu donnes un « string ».
    a.pushAll('a'..'c'); //! Pour l'argument de « pushAll », j'attendais un « int[] », et tu donnes un « char[] ».
    a.pushAll(1.5..2); //! Pour le début de la suite, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    a.pushAll(1..5 by 0); //! Le pas d'une suite ne peut pas être 0. Pourquoi : elle n'avancerait jamais.
    a.insertAll(0, 1); //! « insertAll » ajoute tout un tableau. Solution : pour une seule valeur, écris « insert(position, valeur) ».
    a.insertAll("x", [1]); //! Pour la position de « insertAll », j'attendais un « int », et tu donnes un « string ».
    a.insertAll([1]); //! « insertAll » attend 2 arguments, et tu en donnes 1. Solution : écris « insertAll(position, tableau) ».
    let n = a.pushAll([1]); //! Cet appel ne renvoie aucune valeur.
    let f: int[2] = [1, 2];
    f.pushAll([1]); //! « pushAll » change la longueur, mais un « int[2] » a toujours 2 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    ["a"].pushAll("abc"); //! « pushAll » ajoute tout un tableau. Solution : pour une seule valeur, écris « push(valeur) ».
    println(compte(() => a + a)); //! La fonction attendue ici ne renvoie aucune valeur, et cette expression n'a aucun effet.
    let vides: int[] = [];
    vides.pushAll(5..1); //! Cette suite ne contient rien. Solution : pour reculer, ajoute « by -1 ».
    vides.insertAll(0, 1..9 by -2); //! Cette suite ne contient rien. Pourquoi : son pas va dans l'autre sens.
    vides.pushAll(3..<3); //! Cette suite ne contient rien.
    vides.pushAll(3..3);
}
