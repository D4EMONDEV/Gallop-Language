// Durée de vie des objets : aucun de ces cas ne doit fuir ni lire de la mémoire libérée.
class Noeud {
    let valeur: int;
    var suivant: Noeud?;
}

class Boite {
    var contenu: Noeud;
    var nom: string = "boite";

    // Remplace le champ pendant que l'ancien contenu est encore utilisé.
    method(int) remplace(n: Noeud) {
        contenu = Noeud { valeur: 99 };
        nom = "vide" + "e";
        return n.valeur;
    }

    method(string) renomme(ancien: string) {
        nom = "nouveau" + "!";
        return ancien;
    }
}

struct Etiquette {
    texte: string;
    noeud: Noeud;
}

struct Colis {
    etiquette: Etiquette;
    poids: int;
}

method(Etiquette) etiquette(t: string) {
    let e = Etiquette { texte: t + "!", noeud: Noeud { valeur: 7 } };
    return e;
}

method(Noeud) choisir(a: Noeud, b: Noeud, premier: bool) {
    let x = a;
    let y = b;
    if (premier) {
        return x;
    }
    return y;
}

method(string) retours(n: int) {
    let s = "n" + "${n}";
    for (var i = 0; i < 10; i++) {
        let t = s + "-${i}";
        if (i < n) {
            continue;
        }
        let u = t + ".";
        if (n == 3) {
            break;
        }
        return u;
    }
    return s;
}

method(Noeud) liste(taille: int) {
    var tete = Noeud { valeur: 0 };
    for (var i = 1; i < taille; i++) {
        tete = Noeud { valeur: i, suivant: tete };
    }
    return tete;
}

method main() {
    let b = Boite { contenu: Noeud { valeur: 1 } };
    println("${b.remplace(b.contenu)} ${b.contenu.valeur} ${b.nom}");
    println("${b.renomme(b.nom)} ${b.nom}");

    // Champ d'un objet temporaire.
    println("${Boite { contenu: Noeud { valeur: 5 } }.contenu.valeur}");
    println(etiquette("temp").texte);
    println("${etiquette("temp").noeud.valeur}");

    // Copies de struct contenant des références.
    var c = Colis { etiquette: etiquette("fragile"), poids: 3 };
    let copie = c;
    c.etiquette.texte = "autre" + "";
    c.etiquette = etiquette("remplacee");
    c.etiquette.noeud = Noeud { valeur: 8 };
    println("${copie.etiquette.texte} ${c.etiquette.texte} ${copie.etiquette.noeud.valeur}${c.etiquette.noeud.valeur}");
    c = c; //! Cette ligne ne change rien : « c » y reçoit sa propre valeur.
    println(c.etiquette.texte);

    println("${choisir(Noeud { valeur: 1 }, Noeud { valeur: 2 }, false).valeur}");
    println("${retours(0)} ${retours(2)} ${retours(3)} ${retours(50)}");

    // Une affectation de soi à soi, puis d'un champ de soi.
    var n = Noeud { valeur: 1, suivant: Noeud { valeur: 2 } };
    n = n; //! Cette ligne ne change rien : « n » y reçoit sa propre valeur.
    n = n.suivant!;
    println("${n.valeur}");

    // Une très longue liste se libère sans épuiser la pile.
    let l = liste(1000000);
    println("${l.valeur}");

    var texte = "";
    for (var i = 0; i < 5; i++) {
        texte += "${i}";
        texte += texte;
    }
    let partage = texte;
    texte += "fin";
    println("${partage} ${texte.length}");

    liste(3);
    choisir(n, n, true);
}
