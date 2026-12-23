class J { let nom: string; var ami: J?; }

method f(x: int?, b: bool, j: J) {
    let a = if (b) 1 else "x"; //! les deux valeurs d'un « if » doivent avoir le même type : « int » et « string »
    let c: int = if (b) x else 2; //! variable « c » : « int » attendu, mais cette valeur peut être null
    let d: int = if (x != null) 2 else x; //! peut être null
    let d2: int = if (b) 1
        else if (b) 2
        else x; //! peut être null
    let e = if (1) 1 else 2; //! condition : « bool » attendu, « int » reçu
    let g = if (b) f(x, b, j) else 2; //! cet appel ne renvoie aucune valeur
    let h = if (b) y => y else y => 2; //! impossible de deviner le type des paramètres
    let i = if (b) null else []; //! impossible de deviner le type des éléments de « i »
    let k = if (b) null else null; //! impossible de deviner le type de « k » à partir de null
    let l = if (x == null) 0 else x + 1;
    let m = x + 1; //! peut être null
    let n = if (j.ami != null) j.ami.nom else ""; //! copiez-la dans une variable « let »
    (if (b) 1 else 2); //! n'a aucun effet
}

// Un null caché dans l'une des valeurs ne se perd pas, même si l'autre n'a pas encore de type.
method null_cache(b: bool) {
    let a: int[]? = if (b) null else [];
    println(a.length); //! peut être null
    let c: int[]? = match (b) { true => null; false => []; };
    println(c.length); //! peut être null
    var d: int[]? = [];
    println(d.length);
    d = if (b) [] else if (b) [1] else null;
    println(d.length); //! peut être null
    d = [];
    d = if (b) null else [];
    println(d.length); //! peut être null
    let e: int[]? = if (b) [1] else [];
    println(e.length);
}

method main() {}
