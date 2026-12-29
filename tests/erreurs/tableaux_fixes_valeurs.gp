method(int) lance(n: int, f: () => void) { f(); return n; }

method main() {
    var s: string? = "abc";
    if (s != null) {
        println([lance(s.length, () => { s = null; }); 3].length); //! Cette valeur de type « string? » peut redevenir null. Pourquoi : une fonction « => » écrite plus loin la change. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».
    }
    var a: int[3] = [1, 2]; //! Pour la variable « a », un « int[3] » attend 3 valeurs, et tu en donnes 2.
    var b: int[1] = [1, 2]; //! Pour la variable « b », un « int[1] » attend 1 valeur, et tu en donnes 2.
    var c: int[3] = [0; 4]; //! Pour la variable « c », un « int[3] » attend 3 valeurs, et tu en donnes 4.
    var c2: int[3] = [0; 2]; //! Pour la variable « c2 », un « int[3] » attend 3 valeurs, et tu en donnes 2.
    let n = 3;
    var d: int[3] = [0; n]; //! Pour la variable « d », la taille d'un « int[3] » est connue d'avance. Solution : écris « [valeur; 3] ».
    var e: int[3] = [1, "a", 2]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int » et « string ».
    var f: int[3] = ["a"; 3]; //! Pour un élément de tableau, j'attendais un « int », et tu donnes un « string ».
    var g: int[2][3] = [[1, 2, 3], [4, 5]]; //! Pour un élément de tableau, un « int[3] » attend 3 valeurs, et tu en donnes 2.
    var h: int[3] = [1, 2, 3];
    h[3] = 1; //! La place 3 n'existe pas : celles d'un « int[3] » vont de 0 à 2.
    println(h[-1]); //! La place -1 n'existe pas : celles d'un « int[3] » vont de 0 à 2.
    println(g[2][0]); //! La place 2 n'existe pas : celles d'un « int[2][3] » vont de 0 à 1.
    h.push(4); //! « push » change la longueur, mais un « int[3] » a toujours 3 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    h.pop(); //! « pop » change la longueur, mais un « int[3] » a toujours 3 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    h.insert(0, 1); //! « insert » change la longueur, mais un « int[3] » a toujours 3 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    h.removeAt(0); //! « removeAt » change la longueur, mais un « int[3] » a toujours 3 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    h.clear(); //! « clear » change la longueur, mais un « int[3] » a toujours 3 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    h.length = 2; //! Tu ne peux pas changer la longueur directement. Solution : ajoute ou retire des éléments.
    h["a"] = 1; //! Pour l'indice, j'attendais un « int », et tu donnes un « string ».
    h += 1; //! « += » ne s'applique pas à un « int[3] » et un « int ».
}
