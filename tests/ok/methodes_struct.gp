// Méthodes de struct : celles qui lisent, celles qui modifient, et ce qui se passe pendant l'appel.
import imports.vecteur;

struct Vide { method(string) nom() { return "vide"; } method(Vide) moi() { return this; } }

struct Compteur {
    n: int = 0;
    method(int) suivant() { n++; return n; }
    method(int) suivant(pas: int) { for (var i = 0; i < pas; i++) { suivant(); } return n; }
    method(int) lit() { return n; }
    method(bool) pair() { return if (n == 0) true else Compteur { n: n - 1 }.impair(); }
    method(bool) impair() { return if (n == 0) false else Compteur { n: n - 1 }.pair(); }
    method descend() { if (n > 0) { n--; descend(); } }
}

struct Fiche {
    nom: string;
    notes: int[] = [];
    compte: Compteur = Compteur { n: 1 + 1 };
    suite: string? = null;
    prix: int[string] = [];

    method(string) change(nouveau: string) { let ancien = nom; nom = nouveau + "${compte.suivant()}"; return ancien; }
    method prend(autre: Fiche) { nom = "vidé" + "!"; suite = autre.nom; nom = autre.nom + "&" + autre.nom; }
    method prend(texte: string) { nom = "vidé" + "?"; nom = texte + "&" + texte; suite = null; }
    method redouble() { nom += nom; this.nom += "."; }
    method(Fiche) moi() { nom += "'"; return this; }
    method(Fiche) sansChanger() { return this; }
    method(string) dit() { return "${nom}/${compte.n}/${if (suite != null) "suite" else "fin"}"; }
    method(() => string) garde() { let mot = "mot"; return () => mot + dit() + nom; }
    method(() => string) parNom() { return dit; }
    method(string[]) cherche(noms: string[]) { nom += "#"; return noms.filter(n => n + "#" == nom).map(n => n + this.nom); }
    method range(liste: Fiche[]) { for (var i = 0; i < 20; i++) { liste.push(this); } nom += " rangée"; liste.push(this); }
    method(int) appelle(f: () => int) { let avant = nom; let r = f(); nom += avant; return r; }
    method(string) dansLOrdre() { // les mêmes lectures, de l'intérieur
        let lu = mele(this, change("k") + nom, this) + deux(nom, change("l"));
        return lu + "${compte.n} ${compte.suivant()} ${compte.n}";
    }
    method note(n: int) { notes.push(n); prix["n"] = n; } // tableau et dictionnaire sont partagés : la struct ne change pas
}

class Classeur {
    var fiche: Fiche;
    let fixe: Fiche = Fiche { nom: "fixe" };
    var actuel: Classeur?;
    method remplace() { fiche.change("a"); fiche = Fiche { nom: "autre" + "s" }; fiche.compte.suivant(); }
    method(string) dit() { return fiche.dit() + fixe.dit(); }
}

struct Remplaceur {
    texte: string;
    // Pendant l'appel, l'objet qui contient cette struct perd sa dernière référence, ou reçoit une autre struct.
    method libere(b: Boite) { b.dedans = null; texte += " libre"; }
    method ecrase(b: Boite) { b.r = Remplaceur { texte: "écrasé" + "e" }; texte += "!"; }
}

class Boite { var r: Remplaceur; var dedans: Boite?; }

method(string) deux(a: string, b: string) { return a + "," + b; }
method(Fiche) nouvelle(nom: string) { return Fiche { nom: nom }; }
method(string) mele(a: Fiche, b: string, c: Fiche) { return a.nom + b + c.nom; }

method main() {
    println(Vide { }.moi().nom());

    // De gauche à droite : ce qui est lu avant l'appel garde sa valeur.
    var c = Compteur { };
    println("${c.n} ${c.suivant()} ${c.n} ${c.suivant(3)} ${c.n}");
    println(c.n + c.suivant() * 10 + c.n * 100);
    println([c.n, c.suivant(), c.n].map(x => "${x}").join(" "));
    println(c.n < c.suivant() && c.n == c.lit() && c.suivant() == c.n);
    let paire = Compteur { n: c.n - c.suivant() };
    println("${paire.lit()} ${Compteur { n: 7 }.pair()} ${paire.n}");
    c.n += c.suivant();
    c.n = c.suivant() + c.n;
    println(c.lit());
    c.descend();
    while (c.suivant() < 5) { if (c.n == 3) { c.suivant(); } }
    println(c.n);

    var f = Fiche { nom: "a" + "b" };
    println(deux(f.nom, f.change("c")) + f.nom);
    println(deux(f.change("d"), f.nom));
    println(f.nom + f.change("e") + f.nom);
    println(mele(f, f.change("f" + "g"), f));
    f.prend(f);
    println(f.dit());
    f.prend(f.nom);
    println(f.dit());
    f.redouble();
    println(f.nom);
    f.nom += f.change("h");
    println(f.nom);
    println(f.moi().dit() + " " + f.sansChanger().nom);
    let textes = ["1": f.nom, "2": f.change("i"), "3": f.nom];
    println("${textes["1"]!} ${textes["2"]!} ${textes["3"]!}");

    f.nom = "court";
    println(f.dansLOrdre());

    // Fonctions : une méthode qui lit garde une copie de la struct.
    let g = f.garde();
    let h = f.parNom();
    let k = f.dit;
    f.change("j");
    println("${g()} ${h()} ${k()} ${f.dit()}");
    f.nom = "x";
    println(f.cherche(["x", "y"]).join(" "));
    println(["p", "q"].map(n => { return f.change(n); }).join(" ") + f.nom);
    println([1, 2].map(n => f.compte.suivant(n)).map(n => "${n}").join(" "));

    // Une fonction modifie la même variable pendant l'appel.
    var v = nouvelle("v" + "1");
    let remplace = () => { v = nouvelle("neuf" + "s"); v.compte.suivant(); return v.compte.n; };
    println("${v.appelle(remplace)} ${v.dit()}");
    println(mele(v, "${v.appelle(remplace)}", v));

    // Éléments de tableau, même si le tableau est déplacé pendant l'appel.
    let liste = [nouvelle("un" + "e"), nouvelle("deux" + "e")];
    liste[1].range(liste);
    println("${liste.length} ${liste[1].nom} ${liste[2].nom} ${liste[22 - 1].nom} ${liste[22].nom}");
    var i = Compteur { n: -1 };
    liste[i.suivant()].change("élément${i.suivant()}");
    println(liste[0].dit());
    liste[i.n].compte.suivant(4);
    println("${liste[1].compte.n} ${liste[1].sansChanger().compte.lit()}");
    let grille = [[Compteur { }, Compteur { }]];
    grille[0][1].suivant(2);
    println("${grille[0][0].n} ${grille[0][1].n}");
    for (let e in liste.slice(0, 2)) { e.note(5); }
    println("${liste[0].notes.length} ${liste[1].prix["n"]!}");

    // Champs d'objets, y compris quand l'objet disparaît pendant l'appel.
    let classeur = Classeur { fiche: f };
    classeur.remplace();
    classeur.actuel = Classeur { fiche: classeur.fiche };
    classeur.actuel!.fiche.change("dedans");
    println(classeur.dit() + classeur.actuel!.dit());
    let boite = Boite { r: Remplaceur { texte: "b" + "0" }, dedans: Boite { r: Remplaceur { texte: "b" + "1" } } };
    boite.dedans!.r.libere(boite);
    boite.r.ecrase(boite);
    println("${boite.r.texte} ${boite.dedans == null}");

    // T? : une fois testée, la struct se modifie sur place.
    var peut: Fiche? = nouvelle("peut" + "-être");
    if (peut != null) { peut.change("sûr"); println(deux(peut.nom, peut.change("certain")) + peut.nom); }
    println(if (peut != null) peut.dit() else "rien");

    // Struct d'un autre fichier.
    var a = Vecteur { x: 1, y: 2 };
    a.ajoute(a);
    a.ajoute(Vecteur { x: 1 });
    println("${a.texte()} ${a.plus(a).texte()} ${a.norme1()}");
}
