method(int) lance(n: int, f: () => void) { f(); return n; }

method main() {
    var s: string? = "abc";
    if (s != null) {
        println([lance(s.length, () => { s = null; }); 3].length); //! cette valeur de type « string? » peut redevenir null
    }
    var a: int[3] = [1, 2]; //! variable « a » : « int[3] » attend 3 valeurs, 2 reçues
    var b: int[1] = [1, 2]; //! « int[1] » attend 1 valeur, 2 reçues
    var c: int[3] = [0; 4]; //! « int[3] » attend 3 valeurs, 4 reçues
    var c2: int[3] = [0; 2]; //! « int[3] » attend 3 valeurs, 2 reçues
    let n = 3;
    var d: int[3] = [0; n]; //! la taille d'un « int[3] » est connue d'avance : [valeur; 3]
    var e: int[3] = [1, "a", 2]; //! les éléments d'un tableau doivent avoir le même type
    var f: int[3] = ["a"; 3]; //! élément de tableau : « int » attendu, « string » reçu
    var g: int[2][3] = [[1, 2, 3], [4, 5]]; //! élément de tableau : « int[3] » attend 3 valeurs, 2 reçues
    var h: int[3] = [1, 2, 3];
    h[3] = 1; //! indice 3 hors limites : ceux d'un « int[3] » vont de 0 à 2
    println(h[-1]); //! indice -1 hors limites
    println(g[2][0]); //! ceux d'un « int[2][3] » vont de 0 à 1
    h.push(4); //! « push » change la longueur, mais un « int[3] » a toujours 3 éléments ; utilisez un tableau extensible
    h.pop(); //! « pop » change la longueur
    h.insert(0, 1); //! « insert » change la longueur
    h.removeAt(0); //! « removeAt » change la longueur
    h.clear(); //! « clear » change la longueur
    h.length = 2; //! la longueur n'est pas modifiable directement
    h["a"] = 1; //! indice : « int » attendu
    h += 1; //! « += » ne s'applique pas à « int[3] »
}
