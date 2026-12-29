// La maison sur laquelle on travaille : ce que l'on y change, ce que l'on peut annuler, et son fichier.
import catalogue;
import exemple;
import documents;
import modele;
import plan;

private let ANNULATIONS = 200;

class Dossier {
    let fichier: Document<Maison>;
    var maison: Maison;
    var plan: Plan;
    let magasin: Magasin = Magasin { };
    var tour: int = 0;                      // augmente quand la maison entière en remplace une autre : ce que l'on avait choisi n'y est plus
    private let avant: string[] = [];       // la maison avant chaque changement, en JSON
    private let apres: string[] = [];
    private var cle: string = "";           // du dernier changement : les suivants du même genre n'en font qu'un
    private var quand: double = -10;
    private var aGarder: bool = false;
    private var verifie: double = clock();
    private var message: string = "";
    private var finMessage: double = 0;

    constructor(fichier: Document<Maison>, maison: Maison) {
        this.fichier = fichier;
        this.maison = maison;
        plan = Plan(maison);
    }

    // Un mot à l'utilisateur, pendant ce temps.
    method dis(texte: string, secondes: double) { message = texte; finMessage = clock() + secondes; }
    method(string?) aDire() { return if (message != "" && clock() < finMessage) message else null; }

    // Montre celle-ci à la place, sans rien garder encore.
    method montre(m: Maison) { maison = m; plan = Plan(m); }

    // Fait ce changement, et permet de l'annuler. Deux de suite avec la même `cle`, comme les lettres d'un nom, n'en font qu'un.
    method change(texte: string, cle: string, fais: () => void) {
        let ancienne = toJson(maison);
        fais();
        montre(maison);
        retiens(ancienne, texte, cle);
    }

    method retiens(ancienne: string, texte: string, cle: string) {
        if (toJson(maison) == ancienne) { return; }
        let estLaSuite = cle != "" && cle == this.cle && clock() - quand < 2;
        this.cle = cle;
        quand = clock();
        if (!estLaSuite) {
            avant.push(ancienne);
            if (avant.length > ANNULATIONS) { avant.removeAt(0); }
        }
        apres.clear();
        aGarder = true;
        if (texte != "") { dis("${texte} · Ctrl+Z pour annuler", 3); }
    }

    method annule() { reprends(avant, apres, "annuler"); }
    method refais() { reprends(apres, avant, "refaire"); }
    private method reprends(de: string[], vers: string[], texte: string) {
        if (de.length == 0) { dis("Rien à ${texte}", 2); return; }
        vers.push(toJson(maison));
        montre(fromJson<Maison>(de.pop()));
        tour++;
        cle = "";
        quand = clock();
        aGarder = true;
        dis(if (texte == "annuler") "Annulé · Ctrl+Y pour refaire" else "Refait", 3);
    }

    // Écrit la maison dans son fichier, si elle a changé.
    method garde() {
        if (!aGarder) { return; }
        aGarder = false;
        if (fichier.hasChanged()) { relis("La maison a changé dans une autre fenêtre : la voici. Recommencez."); }
        else if (!fichier.save(maison)) { dis("Impossible d'écrire ${fichier.path ?? ""}", 10); }
    }

    private method relis(texte: string) {
        try { montre(fichier.read() ?? Maison { }); } catch (e: DocumentError) { dis(e.message, 10); return; }
        avant.clear();
        apres.clear();
        tour++;
        dis(texte, 6);
    }

    method prendsLExemple() {
        let ancienne = toJson(maison);
        montre(maisonDExemple());
        tour++;
        retiens(ancienne, "Voici une maison meublée", "");
    }

    method effaceTout() {
        let ancienne = toJson(maison);
        montre(Maison { });
        tour++;
        retiens(ancienne, "Une feuille blanche", "");
    }

    // De temps en temps : écrit ce qui a changé une fois que l'on s'arrête, et regarde si une autre fenêtre a changé la maison.
    method veille() {
        if (aGarder && clock() - quand > 0.5) { garde(); }
        if (!aGarder && clock() - verifie > 1) {
            verifie = clock();
            if (fichier.hasChanged()) { relis("La maison a changé dans une autre fenêtre : la voici"); }
        }
    }
}
