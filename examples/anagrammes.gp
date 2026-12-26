// Des anagrammes : des mots faits des mêmes lettres. Montre « == » entre dictionnaires, qui ne regarde pas l'ordre.
//   gallop run examples/anagrammes.gp chien niche table

let MOTS = "chien marie table niche aimer police rame maire arme picole soleil";

struct Famille {
    lettres: int[char];     // combien de fois chaque lettre apparaît
    mots: string[];
}

method(int[char]) compte(mot: string) {
    let lettres: int[char] = [];
    for (let c in mot) { lettres[c] = lettres.get(c, 0) + 1; }
    return lettres;
}

method(bool) sontAnagrammes(a: string, b: string) { return a != b && compte(a) == compte(b); }

// Les mots rangés par famille, dans l'ordre où ils arrivent.
method(string[][]) familles(mots: string[]) {
    let trouvees: Famille[] = [];
    for (let mot in mots) {
        let lettres = compte(mot);
        let famille = trouvees.find(f => f.lettres == lettres);
        if (famille != null) { famille.mots.push(mot); }    // le tableau est partagé : la famille change aussi
        else { trouvees.push(Famille { lettres: lettres, mots: [mot] }); }
    }
    return trouvees.map(f => f.mots);
}

method main(args: string[]) {
    let mots = if (args.length > 0) args else MOTS.split(' ');
    for (let mots in familles(mots).filter(f => f.length > 1)) { println(mots.join(", ")); }
}

test "reconnaît deux anagrammes" {
    check(compte("chien") == compte("niche"));
    check(sontAnagrammes("marie", "aimer"));
    check(!sontAnagrammes("rame", "ramer"));
    check(!sontAnagrammes("rame", "rame"));     // le même mot ne compte pas
}

test "range les mots par famille" {
    check(familles(["rame", "sol", "arme", "mare", "los"]) == [["rame", "arme", "mare"], ["sol", "los"]]);
    check(familles([]) == []);
}
