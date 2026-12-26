// Un distributeur de boissons. Montre « private » : la caisse et le stock ne changent que par les méthodes du type.

struct Case {
    nom: string;
    prix: int;                  // en centimes
    private reste: int = 3;

    method(bool) vide() { return reste == 0; }
    method sort() { if (!vide()) { reste--; } }
    method(string) toString() { return "${nom} (${euros(prix)})" + (if (vide()) " : épuisé" else " : ${reste}"); }
}

class Distributeur {
    private var cases: Case[];
    private var credit: int = 0;
    private var caisse: int = 0;

    constructor(cases: Case[]) { this.cases = cases.copy(); }

    method insere(centimes: int) { if (accepte(centimes)) { credit += centimes; } }

    // Renvoie ce qu'il faut dire au client.
    method(string) choisit(nom: string) {
        for (let i in 0..<cases.length) {
            if (cases[i].nom != nom) { continue; }
            if (cases[i].vide()) { return "Plus de ${nom}."; }
            if (credit < cases[i].prix) { return "Il manque ${euros(cases[i].prix - credit)} pour ${nom}."; }
            cases[i].sort();
            caisse += cases[i].prix;
            return "Voici : ${nom}. Monnaie : ${euros(rend(cases[i].prix))}.";
        }
        return "Pas de ${nom} ici.";
    }

    method(string) bilan() { return "${cases.map(c => string(c)).join(", ")} ; caisse : ${euros(caisse)}"; }

    // Des étapes internes, que le reste du programme n'a pas à connaître.
    private method(bool) accepte(centimes: int) { return [10, 20, 50, 100, 200].contains(centimes); }
    private method(int) rend(prix: int) {
        let monnaie = credit - prix;
        credit = 0;
        return monnaie;
    }
}

method(string) euros(centimes: int) {
    let reste = centimes % 100;
    return "${centimes / 100},${if (reste < 10) "0" else ""}${reste} €";
}

method main() {
    let machine = Distributeur([Case { nom: "thé", prix: 120 }, Case { nom: "café", prix: 80 }]);
    machine.insere(100);
    println(machine.choisit("thé"));
    machine.insere(3);          // refusé : cette pièce n'existe pas
    machine.insere(50);
    println(machine.choisit("thé"));
    for (let i in 0..<4) {
        machine.insere(100);
        println(machine.choisit("café"));
    }
    println(machine.bilan());
    // machine.caisse = 0;      // refusé : « caisse » est « private »
}
