class J { let nom: string; var ami: J?; }

method f(x: int?, b: bool, j: J) {
    let a = if (b) 1 else "x"; //! Les deux valeurs d'un « if » doivent avoir le même type, et tu mélanges « int » et « string ».
    let c: int = if (b) x else 2; //! Pour la variable « c », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    let d: int = if (x != null) 2 else x; //! Pour la variable « d », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    let d2: int = if (b) 1
        else if (b) 2
        else x; //! Pour la variable « d2 », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    let e = if (1) 1 else 2; //! Pour la condition, j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
    let g = if (b) f(x, b, j) else 2; //! Cet appel ne renvoie aucune valeur.
    let h = if (b) y => y else y => 2; //! Je n'arrive pas à deviner le type des paramètres. Solution : écris « (y: type) => ... ».
    let i = if (b) null else []; //! Je n'arrive pas à deviner le type des éléments de « i ». Solution : écris-le, « i: type[] = ... », ou « type[clé] » pour un dictionnaire.
    let k = if (b) null else null; //! Avec null seul, je n'arrive pas à deviner le type de « k ». Solution : écris-le, « k: Type? = null ».
    let l = if (x == null) 0 else x + 1;
    let m = x + 1; //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    let n = if (j.ami != null) j.ami.nom else ""; //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    (if (b) 1 else 2); //! Cette ligne ne fait rien.
}

// Un null caché dans l'une des valeurs ne se perd pas, même si l'autre n'a pas encore de type.
method null_cache(b: bool) {
    let a: int[]? = if (b) null else [];
    println(a.length); //! « a », de type « int[]? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    let c: int[]? = match (b) { true => null; false => []; };
    println(c.length); //! « c », de type « int[]? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    var d: int[]? = [];
    println(d.length);
    d = if (b) [] else if (b) [1] else null;
    println(d.length); //! « d », de type « int[]? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    d = [];
    d = if (b) null else [];
    println(d.length); //! « d », de type « int[]? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    let e: int[]? = if (b) [1] else [];
    println(e.length);
}

method main() {}
