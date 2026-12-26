class J { var nom: string; }
method(bool) lance(s: string, g: () => void) { g(); return false; }

method avant() {
    var j: J? = J { nom: "a" };
    println(j.nom); // la fonction qui modifie j n'existe pas encore
    let vide = () => { j = null; };
    let k = j;
    if (k != null) { println(k.nom); }
    if (j != null) { println(j.nom); } //! peut être null, et une fonction « => » la modifie ; testez-la en la nommant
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
            println(j.nom); //! peut redevenir null : une fonction « => » écrite plus loin la modifie
            println(j!.nom);
        }
        fs.push(() => { j = null; });
    }
    println([1, 2].any(x => lance(j!.nom, () => { j = null; })));
}

method tableau() {
    var j: J? = J { nom: "a" };
    println([1, 2].any(x => lance(j.nom, () => { j = null; }))); //! peut redevenir null
}

method autre() {
    var j: J? = J { nom: "a" };
    let lit = () => { if (j != null) { println(j.nom); } }; //! peut redevenir null
    let vide = () => { j = null; };
    lit();
    vide();
}

method sur(c: J?) {
    var j: J? = J { nom: "a" };
    let direct = () => j.nom; //! cette valeur de type « J? » peut être null ; testez-la
    let lit = () => { if (j != null) { println(j.nom); } };
    j = null; // seulement ici, jamais pendant que lit() s'exécute
    lit();
    if (c != null) { let nom = () => c.nom; println(nom()); }
}

method main() {}
