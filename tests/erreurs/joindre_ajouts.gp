method(int[]?) peut() { return null; }
method(int) compte(x: () => void) { return 1; }
method main() {
    let a = [1, 2];
    a.push([3, 4]); //! « push » ajoute une seule valeur ; pour tout un tableau : pushAll(tableau)
    a.push(3, 4); //! « push » attend 1 argument, 2 reçus : push(valeur), ou pushAll(tableau) pour plusieurs
    a.insert(0, [1]); //! « insert » ajoute une seule valeur ; pour tout un tableau : insertAll(position, tableau)
    a.pushAll(3); //! « pushAll » ajoute tout un tableau ; pour une seule valeur : push(valeur)
    a.pushAll(); //! « pushAll » attend 1 argument, 0 reçu : pushAll(tableau)
    a.pushAll(["x"]); //! élément de tableau : « int » attendu, « string » reçu
    a.pushAll(["x": 1]); //! « pushAll » ajoute un tableau, pas un dictionnaire ; donnez ses clés, avec keys(), ou ses valeurs, avec values()
    a.pushAll(peut()); //! argument de « pushAll » : « int[] » attendu, mais cette valeur peut être null
    a.pushAll("abc"); //! argument de « pushAll » : « int[] » attendu, « string » reçu
    a.pushAll('a'..'c'); //! argument de « pushAll » : « int[] » attendu, « char[] » reçu
    a.pushAll(1.5..2); //! début de la suite : « int » attendu, « double » reçu
    a.pushAll(1..5 by 0); //! le pas d'une suite ne peut pas être 0
    a.insertAll(0, 1); //! « insertAll » ajoute tout un tableau ; pour une seule valeur : insert(position, valeur)
    a.insertAll("x", [1]); //! position de « insertAll » : « int » attendu, « string » reçu
    a.insertAll([1]); //! « insertAll » attend 2 arguments, 1 reçu : insertAll(position, tableau)
    let n = a.pushAll([1]); //! cet appel ne renvoie aucune valeur
    let f: int[2] = [1, 2];
    f.pushAll([1]); //! « pushAll » change la longueur, mais un « int[2] » a toujours 2 éléments
    ["a"].pushAll("abc"); //! « pushAll » ajoute tout un tableau ; pour une seule valeur : push(valeur)
    println(compte(() => a + a)); //! la fonction attendue ici ne renvoie aucune valeur : cette expression n'a aucun effet
    let vides: int[] = [];
    vides.pushAll(5..1); //! cette suite ne contient rien ; pour reculer, ajoutez « by -1 »
    vides.insertAll(0, 1..9 by -2); //! cette suite ne contient rien : son pas va dans l'autre sens
    vides.pushAll(3..<3); //! cette suite ne contient rien
    vides.pushAll(3..3);
}
