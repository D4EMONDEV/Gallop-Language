// L'application : ce qui est à l'écran, et ce que l'on peut annuler.
import dates;
import documents;
import ecrans;
import elements;
import fichier;
import formulaire;
import modele;

private let ANNULATIONS = 100;      // gardées en mémoire

class App {
    let page: Page;
    let fichier: Document<Budget>;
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
        if (fichier.hasChanged()) { relis("Le fichier a changé pendant ce temps : recommencez"); }
        else if (fichier.save(budget)) { dis(texte, 4); }
        else { dis("Impossible d'écrire ${fichier.path ?? ""}", 10); }
    }

    // Un import, ou une autre fenêtre, vient de modifier le fichier : ce qu'il contient l'emporte.
    private method relis(texte: string) {
        try { budget = relisLe(fichier); } catch (e: DocumentError) { dis(e.message, 10); return; }
        avant.clear();
        apres.clear();
        categories.liste.selected = -1;
        dis(texte, 5);
    }

    // Revient à la dernière version de `de`, et met l'actuelle dans `vers`.
    private method reprends(de: string[], vers: string[], texte: string) {
        if (de.length == 0) { dis("Rien à ${texte}", 2); return; }
        vers.push(toJson(budget));
        budget = fromJson<Budget>(de.pop());
        categories.liste.selected = -1;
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
        if (let chemin = page.window.chooseFile(["csv"])) {
            if (let texte = readFile(chemin)) {
                let ancien = toJson(budget);
                let bilan = importe(budget, texte);
                if (bilan.ajoutees > 0) { retiens(ancien, bilan.enMots()); } else { dis("Rien de nouveau : ${bilan.enMots()}", 6); }
            } else { dis("Impossible de lire ${chemin}", 10); }
        }
    }

    private method exporteTout() {
        if (let chemin = page.window.chooseNewFile("budget.csv")) {
            dis(if (writeFile(chemin, releve(budget))) "Écrit dans ${chemin}" else "Impossible d'écrire ${chemin}", 6);
        }
    }

    // Dessine une image, et fait ce que demande l'utilisateur.
    method dessine() {
        page.begin();
        let ouvert = formulaire;
        page.isActive = ouvert == null;
        if (ouvert == null) {
            raccourcis();
            if (clock() - verifie > 1) {
                verifie = clock();
                if (fichier.hasChanged()) { relis("Le fichier a changé ailleurs : le voici"); }
            }
        }
        match (ecran) { 0 => mensuel.dessine(this); 1 => annuel.dessine(this); else => categories.dessine(this); }
        barreDuHaut();
        if (ouvert != null) {
            page.isActive = true;
            decide(ouvert, ouvert.dessine(page, budget));
        }
        if (message != "" && clock() < finMessage) { page.note(message); }
    }

    private method barreDuHaut() {
        let w = page.window;
        w.rect(0, 0, w.width, 64, Color.White);
        w.line(0, 64, w.width, 64, 1, outline());
        ecran = page.tabs(20, 14, 36, ["Mois", "Année", "Catégories"], ecran);
        if (ecran < 2) {
            let pas = if (ecran == 0) 1 else 12;
            if (page.button(area(400, 14, 36, 36), "‹", Style.Plain)) { mois = mois.addMonths(-pas); }
            if (page.button(area(604, 14, 36, 36), "›", Style.Plain)) { mois = mois.addMonths(pas); }
            let titre = area(436, 14, 168, 36);
            w.textCenter(titre, if (ecran == 0) mois.nomDuMois() else "${mois.year}", 18, if (page.isOver(titre)) accent() else ink());
            if (page.wasClicked(titre)) { mois = calendrier().debutDuMois(); }
        }
        try {
            if (page.button(area(w.width - 336, 14, 86, 36), "Importer", Style.Plain)) { importeUnReleve(); }
            if (page.button(area(w.width - 242, 14, 86, 36), "Exporter", Style.Plain)) { exporteTout(); }
        } catch (e: MediaError) { dis(e.message, 10); }
        if (page.button(area(w.width - 144, 14, 120, 36), "+ Ajouter", Style.Strong)) { formulaire = nouvelle(mois, calendrier()); }
    }

    private method raccourcis() {
        let w = page.window;
        if (w.isDown(Key.Control)) {
            if (w.wasPressed(Key.N)) { formulaire = nouvelle(mois, calendrier()); }
            if (!w.isTyping() && w.wasTyped(Key.Z)) { reprends(avant, apres, "annuler"); }
            if (!w.isTyping() && w.wasTyped(Key.Y)) { reprends(apres, avant, "refaire"); }
            return;
        }
        let pas = if (ecran == 1) 12 else 1;
        if (page.wasTyped(Key.Left)) { mois = mois.addMonths(-pas); }
        if (page.wasTyped(Key.Right)) { mois = mois.addMonths(pas); }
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
    let w = page.window;
    while (w.isOpen()) {
        page.begin();
        let z = area(120, 220, w.width - 240, 220);
        page.card(z);
        w.text(z.x + 28, z.y + 24, "Le budget ne se lit pas", 22, ink());
        w.text(z.x + 28, z.y + 68, w.fitText(message, 15, z.width - 56), 15, danger());
        w.text(z.x + 28, z.y + 98, "Rien n'a été modifié.${if (aUneCopie) " La version d'avant la dernière séance est encore là." else ""}", 15, paleInk());
        if (page.button(area(z.x + 28, z.bottom() - 62, 120, 38), "Quitter", Style.Plain)) { w.close(); }
        if (aUneCopie && page.button(area(z.x + 160, z.bottom() - 62, 250, 38), "Ouvrir la version d'avant", Style.Strong)) { return true; }
        w.show();
        w.waitForInput(1);
    }
    return false;
}
