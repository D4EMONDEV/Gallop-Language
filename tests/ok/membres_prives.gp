import imports.coffre;

class Compte {
    let nom: string;
    private var solde: int = 0;
    private var journal: string[] = ["ouvert" + ""];
    private var suivi: (int) => void = n => {};
    private var rappel: int?;       // null au départ
    private let modele: Regle = Regle { };

    method depose(n: int) {
        if (!modele.accepte(n)) { return; }
        solde += n;
        journal.push("+${n}");
        suivi(n);
        this.suivi(solde);
    }
    method vers(autre: Compte, n: int) { // un autre objet du même type
        solde -= n;
        autre.solde += n;
        autre.journal.push("de ${nom}");
        autre.suivi(n);
    }
    method suit(f: (int) => void) { suivi = f; }
    method(int) total(autres: Compte[]) {
        let ajoute = (c: Compte) => c.solde;
        return solde + autres.map(ajoute).filter(n => n > this.solde - 1000).length + autres.map(c => c.solde)[0];
    }
    method(Compte) double2() { return Compte { nom: nom + " bis", solde: solde * 2, journal: [] }; }
    method(string) texte() { return "${nom} ${solde} ${journal.join(" ")} ${rappel == null}"; }

    // Une surcharge publique et une cachée.
    method(string) dit(n: double) { return "nombre, " + dit("${n}"); }
    private method(string) dit(s: string) { return "texte ${s}"; }
    private method(string) dit(n: int) { return "entier ${n}"; }
    method(string) ditEntier(n: int) { return dit(n); }
}

private class Regle {
    private let maximum: int = 100;
    method(bool) accepte(n: int) { return n > 0 && n <= maximum; }
}

struct Jeton {
    nom: string;
    private essais: int = 0;
    private notes: int[3] = [0; 3];
    method essaie(note: int) {
        notes[essais % notes.length] = note;
        essais++;
        range();
    }
    private method range() { notes.sort(); }
    method(string) texte() { return "${nom} ${essais} ${notes.map(n => string(n)).join("/")}"; }
    method(bool) egale(autre: Jeton) { return essais == autre.essais && notes[2] == autre.notes[2]; }
}

enum Feu { Rouge, Vert, Clignote(reste: int)
    private method(int) rang() { return match (this) { Rouge => 0; Vert => 1; Clignote(r) => 2 + r; }; }
    method(bool) avant(autre: Feu) { return rang() < autre.rang(); }
}

method main() {
    let zoe = Compte { nom: "Zoé" + "" };
    let leo = Compte { nom: "Léo" + "" };
    leo.suit(n => println("Léo voit ${n}"));
    zoe.depose(50);
    zoe.depose(500);
    zoe.vers(leo, 20);
    println(zoe.texte());
    println(leo.texte());
    println("${zoe.total([leo])} ${zoe.double2().texte()}");
    println(zoe.dit(3) + " / " + zoe.ditEntier(3)); // l'entier va à la seule surcharge visible
    let dit = zoe.dit;
    println(dit(2.5));

    var a = Jeton { nom: "a" };
    let b = a;
    a.essaie(12);
    a.essaie(7);
    println("${a.texte()}, ${b.texte()}, ${a.egale(b)}");
    let jetons = [Jeton { nom: "x" }; 2];
    jetons[1].essaie(3);
    println(jetons.map(j => j.texte()).join(", "));
    println("${Feu.Rouge.avant(Feu.Clignote(3))} ${Feu.Clignote(3).avant(Feu.Vert)}");

    let coffre = Coffre(1234);
    println("${coffre.range(1, "rien")} ${coffre.range(1234, "or" + "")} ${coffre.contenu_(1234)} ${coffre.essais}");
    let plein = coffre.avec("argent" + "");
    coffre.lie(plein);
    println("${plein.contenu_(1234)} ; ${plein.contenu_(4321)} ; ${coffre.chezLeVoisin()!} ; ${plein.chezLeVoisin()!}");
}
