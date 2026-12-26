// L'application : ce qui est à l'écran, et ce que l'on peut annuler.
import ecrans;
import elements;
import fichier;
import formulaire;
import modele;
import montants;

private let ANNULATIONS = 100;      // gardées en mémoire

class App {
    let page: Page;
    let fichier: Fichier;
    let calendrier: () => DateTime;     // donne le jour qu'il est
    var budget: Budget;
    var mois: DateTime;                 // le premier jour du mois montré
    var ecran: int = 0;                 // 0 : un mois, 1 : une année, 2 : les catégories
    var formulaire: Formulaire? = null;
    let mensuel: EcranMois = EcranMois { };
    let annuel: EcranAnnee = EcranAnnee { };
    let categories: EcranCategories = EcranCategories { };
    private let avant: string[] = [];   // le budget entier avant chaque changement, en JSON
    private let apres: string[] = [];   // ce que l'on a annulé
    private var message: string = "";
    private var finMessage: double = 0;
    private var verifie: double = clock();      // la dernière fois que l'on a regardé le fichier

    method dis(texte: string, secondes: double) { message = texte; finMessage = clock() + secondes; }

    // Fait ce changement, le garde dans le fichier, et permet de l'annuler.
    method change(texte: string, fais: () => void) {
        let ancien = toJson(budget);
        fais();
        retiens(ancien, texte);
    }

    private method retiens(ancien: string, texte: string) {
        avant.push(ancien);
        if (avant.length > ANNULATIONS) { avant.removeAt(0); }
        apres.clear();
        garde(texte + " · Ctrl+Z pour annuler");
    }

    private method garde(texte: string) {
        if (fichier.aChange()) { relis("Le fichier a changé pendant ce temps : recommencez"); }
        else if (fichier.garde(budget)) { dis(texte, 4); }
        else { dis("Impossible d'écrire ${fichier.chemin ?? ""}", 10); }
    }

    // Un import, ou une autre fenêtre, vient de modifier le fichier : ce qu'il contient l'emporte.
    private method relis(texte: string) {
        try { budget = fichier.relis(); } catch (e: FichierIllisible) { dis(e.message, 10); return; }
        avant.clear();
        apres.clear();
        categories.liste.choisi = -1;
        dis(texte, 5);
    }

    // Revient à la dernière version de `de`, et met l'actuelle dans `vers`.
    private method reprends(de: string[], vers: string[], texte: string) {
        if (de.length == 0) { dis("Rien à ${texte}", 2); return; }
        vers.push(toJson(budget));
        budget = fromJson<Budget>(de.pop());
        categories.liste.choisi = -1;
        garde(if (texte == "annuler") "Annulé · Ctrl+Y pour refaire" else "Refait");
    }

    method supprime(o: Operation) {
        change("« ${o.libelle} » supprimée", () => { budget.operations.removeAt(rangDe(o)); });
    }

    private method(int) rangDe(o: Operation) {
        for (let i, autre in budget.operations) { if (autre == o) { return i; } }
        return -1;
    }

    // Ajoute les opérations d'un relevé de banque, que l'on choisit.
    private method importeUnReleve() {
        if (let chemin = page.w.chooseFile(["csv"])) {
            if (let texte = readFile(chemin)) {
                let ancien = toJson(budget);
                let bilan = importe(budget, texte);
                if (bilan.ajoutees > 0) { retiens(ancien, bilan.enMots()); } else { dis("Rien de nouveau : ${bilan.enMots()}", 6); }
            } else { dis("Impossible de lire ${chemin}", 10); }
        }
    }

    private method exporteTout() {
        if (let chemin = page.w.chooseNewFile("budget.csv")) {
            dis(if (writeFile(chemin, releve(budget))) "Écrit dans ${chemin}" else "Impossible d'écrire ${chemin}", 6);
        }
    }

    // Dessine une image, et fait ce que demande l'utilisateur.
    method dessine() {
        page.commence();
        let ouvert = formulaire;
        page.estActive = ouvert == null;
        if (ouvert == null) {
            raccourcis();
            if (clock() - verifie > 1) {
                verifie = clock();
                if (fichier.aChange()) { relis("Le fichier a changé ailleurs : le voici"); }
            }
        }
        match (ecran) { 0 => mensuel.dessine(this); 1 => annuel.dessine(this); else => categories.dessine(this); }
        barreDuHaut();
        if (ouvert != null) {
            page.estActive = true;
            decide(ouvert, ouvert.dessine(page, budget));
        }
        if (message != "" && clock() < finMessage) { page.note(message); }
    }

    private method barreDuHaut() {
        let w = page.w;
        w.rect(0, 0, w.width, 64, Color.White);
        w.line(0, 64, w.width, 64, 1, trait());
        ecran = page.onglets(20, 14, 36, ["Mois", "Année", "Catégories"], ecran);
        if (ecran < 2) {
            let pas = if (ecran == 0) 1 else 12;
            if (page.bouton(zone(400, 14, 36, 36), "‹", Style.Simple)) { mois = mois.addMonths(-pas); }
            if (page.bouton(zone(604, 14, 36, 36), "›", Style.Simple)) { mois = mois.addMonths(pas); }
            let titre = zone(436, 14, 168, 36);
            w.ecrisAuCentre(titre, if (ecran == 0) mois.nomDuMois() else "${mois.year}", 18, if (page.survole(titre)) accent() else encre());
            if (page.clique(titre)) { mois = calendrier().debutDuMois(); }
        }
        try {
            if (page.bouton(zone(w.width - 336, 14, 86, 36), "Importer", Style.Simple)) { importeUnReleve(); }
            if (page.bouton(zone(w.width - 242, 14, 86, 36), "Exporter", Style.Simple)) { exporteTout(); }
        } catch (e: MediaError) { dis(e.message, 10); }
        if (page.bouton(zone(w.width - 144, 14, 120, 36), "+ Ajouter", Style.Plein)) { formulaire = nouvelle(mois, calendrier()); }
    }

    private method raccourcis() {
        let w = page.w;
        if (w.isDown(Key.Control)) {
            if (w.wasPressed(Key.N)) { formulaire = nouvelle(mois, calendrier()); }
            if (!w.isTyping() && w.wasTyped(Key.Z)) { reprends(avant, apres, "annuler"); }
            if (!w.isTyping() && w.wasTyped(Key.Y)) { reprends(apres, avant, "refaire"); }
            return;
        }
        let pas = if (ecran == 1) 12 else 1;
        if (page.touche(Key.Left)) { mois = mois.addMonths(-pas); }
        if (page.touche(Key.Right)) { mois = mois.addMonths(pas); }
    }

    private method decide(f: Formulaire, decision: Decision) {
        match (decision) {
            Rien => return;
            Fermer => {}
            Supprimer => { if (let o = f.operation) { supprime(o); } }
            Garder => {
                let o = f.resultat();
                let ancienne = f.operation;
                change(if (ancienne == null) "« ${o.libelle} » ajoutée" else "« ${o.libelle} » enregistrée", () => {
                    if (ancienne == null) { budget.operations.push(o); } else { budget.operations[rangDe(ancienne)] = o; }
                    budget.rattrape(calendrier());
                });
                mois = o.jour.debutDuMois();
                mensuel.montre(o);
            }
        }
        formulaire = null;
    }
}

// Sur un fichier que l'on ne peut pas lire : dire pourquoi, et laisser choisir. Vrai pour reprendre la version précédente.
method(bool) demandeLaCopie(page: Page, message: string, aUneCopie: bool) {
    let w = page.w;
    while (w.isOpen()) {
        page.commence();
        let z = zone(120, 220, w.width - 240, 220);
        page.carte(z);
        w.text(z.x + 28, z.y + 24, "Le budget ne se lit pas", 22, encre());
        w.text(z.x + 28, z.y + 68, w.coupe(message, 15, z.largeur - 56), 15, alerte());
        w.text(z.x + 28, z.y + 98, "Rien n'a été modifié.${if (aUneCopie) " La version d'avant la dernière séance est encore là." else ""}", 15, encrePale());
        if (page.bouton(zone(z.x + 28, z.bas() - 62, 120, 38), "Quitter", Style.Simple)) { w.close(); }
        if (aUneCopie && page.bouton(zone(z.x + 160, z.bas() - 62, 250, 38), "Ouvrir la version d'avant", Style.Plein)) { return true; }
        w.show();
        w.waitForInput(1);
    }
    return false;
}
