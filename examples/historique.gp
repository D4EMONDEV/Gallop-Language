// Annuler et refaire, écrit une seule fois pour un texte, un dessin ou un réglage :  gallop run examples/historique.gp

// T est choisi plus tard : Historique<string>, Historique<Dessin>...
class Historique<T> {
    private var present: T;
    private let passe: T[] = [];
    private var futur: T[] = [];

    constructor(depart: T) { present = depart; }

    method(T) actuel() { return present; }

    method change(nouveau: T) {
        passe.push(present);
        present = nouveau;
        futur = [];             // on repart d'ici : plus rien à refaire
    }

    method(bool) annule() { return deplace(passe, futur); }
    method(bool) refait() { return deplace(futur, passe); }

    private method(bool) deplace(source: T[], reserve: T[]) {
        if (source.length == 0) { return false; }
        reserve.push(present);
        present = source.pop();
        return true;
    }
}

struct Point { x: int; y: int; }

// Le résultat d'un calcul qui peut échouer, quel que soit son type.
enum Resultat<T> {
    Reussi(valeur: T),
    Rate(raison: string),

    method(T) ou(defaut: T) {
        return match (this) { Reussi(v) => v; Rate => defaut; };
    }
}

method(Resultat<int>) lisNombre(texte: string) {
    let n = texte.toInt();
    return if (n != null) Resultat.Reussi(n) else Resultat.Rate("« ${texte} » n'est pas un nombre");
}

// Une méthode peut aussi être générique : T et U se devinent d'après ce qu'on lui donne.
method(U[]) transforme<T, U>(liste: T[], f: (T) => U) {
    let resultat: U[] = [];
    for (let x in liste) { resultat.push(f(x)); }
    return resultat;
}

method main() {
    let texte = Historique("Bonjour");              // Historique<string>
    texte.change("Bonjour tout le monde");
    texte.change("Bonsoir");
    texte.annule();
    println(texte.actuel());
    texte.refait();
    println(texte.actuel());

    let dessin = Historique<Point[]>([]);           // rien à deviner dans [] : on l'écrit
    dessin.change([Point { x: 1, y: 2 }]);
    dessin.change([Point { x: 1, y: 2 }, Point { x: 5, y: 0 }]);
    dessin.annule();
    println(dessin.actuel());
    println(if (dessin.annule() && !dessin.annule()) "Dessin vide : ${dessin.actuel()}" else "?");

    for (let r in transforme(["12", "douze"], lisNombre)) {
        println("${r} donne ${r.ou(0)}");
    }
    println(transforme([1, 2, 3], n => n * 0.5));
}
