class J { var nom: string; }
method(bool) lance(s: string, g: () => void) { g(); return false; }

method avant() {
    var j: J? = J { nom: "a" };
    println(j.nom); // la fonction qui modifie j n'existe pas encore
    let vide = () => { j = null; };
    let k = j;
    if (k != null) { println(k.nom); }
    if (j != null) { println(j.nom); } //! « j », de type « J? », est peut-être null, et une fonction « => » change cette variable. Solution : teste-le en le nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    println(j!.nom);
    let s: string? = null;
    vide();
}

method boucle(n: int) {
    var j: J? = J { nom: "a" };
    let fs: (() => void)[] = [];
    for (var i = 0; i < n; i++) {
        if (j != null) {
            for (let f in fs) { f(); }
            println(j.nom); //! Cette valeur de type « J? » peut redevenir null. Pourquoi : une fonction « => » écrite plus loin la change. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».
            println(j!.nom);
        }
        fs.push(() => { j = null; });
    }
    println([1, 2].any(x => lance(j!.nom, () => { j = null; })));
}

method tableau() {
    var j: J? = J { nom: "a" };
    println([1, 2].any(x => lance(j.nom, () => { j = null; }))); //! Cette valeur de type « J? » peut redevenir null. Pourquoi : une fonction « => » écrite plus loin la change. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».
}

method autre() {
    var j: J? = J { nom: "a" };
    let lit = () => { if (j != null) { println(j.nom); } }; //! Cette valeur de type « J? » peut redevenir null. Pourquoi : une fonction « => » écrite plus loin la change. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».
    let vide = () => { j = null; };
    lit();
    vide();
}

method sur(c: J?) {
    var j: J? = J { nom: "a" };
    let direct = () => j.nom; //! « j », de type « J? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    let lit = () => { if (j != null) { println(j.nom); } };
    j = null; // seulement ici, jamais pendant que lit() s'exécute
    lit();
    if (c != null) { let nom = () => c.nom; println(nom()); }
}

method main() {}
