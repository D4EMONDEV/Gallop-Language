// Ce que seule une personne devant son écran peut vérifier : le son, le vrai clavier, la corbeille... Une fenêtre pose les questions l'une après
// l'autre, et les réponses vont dans un fichier, avec ce que le programme a mesuré de son côté. tests/pc_windows.py la lance après ses propres essais.
//
//     gallop run tests/pc_windows/main.gp RAPPORT.txt [NUMÉRO]      reprend à cette question
import couleurs;
import etapes;

let LARGEUR = 900;
let HAUTEUR = 620;


enum Reponse { Attendue, Oui, Non, Passee }

class Questions {
    let w: Window;
    let rapport: string;
    let etapes: Etape[];
    let reponses: Reponse[] = [];
    let remarques: string[] = [];
    var rang: int;

    constructor(w: Window, rapport: string, etapes: Etape[], rang: int) {
        this.w = w;
        this.rapport = rapport;
        this.etapes = etapes;
        this.rang = rang;
        for (let _ in etapes) { reponses.push(Reponse.Attendue); remarques.push(""); }
    }

    method dessine() {
        w.clear(fond());
        if (rang >= etapes.length) { remercie(); return; }
        let e = etapes[rang];
        w.text(40, 26, "${rang + 1} sur ${etapes.length}", 15, pale());
        w.text(40, 46, e.titre, 28, encre());
        paragraphe(w, 40, 92, 820, e.consigne, 17, encre());
        e.dessine(w, 210);
        w.text(40, 500, "Une remarque, si vous voulez :", 14, pale());
        remarques[rang] = w.field(260, 490, 600, remarques[rang]);
        if (bouton(40, 220, e.oui, vert())) { note(Reponse.Oui); }
        if (bouton(280, 220, "Ça ne marche pas", rouge())) { note(Reponse.Non); }
        if (bouton(520, 160, "Passer", pale())) { note(Reponse.Passee); }
        if (rang > 0 && bouton(700, 160, "Revenir", pale())) { etapes[rang].finit(w); rang--; }
    }

    private method(bool) bouton(x: double, large: double, texte: string, couleur: Color) {
        let estDessus = w.mouseX >= x && w.mouseX < x + large && w.mouseY >= 550 && w.mouseY < 592;
        w.roundRect(x, 550, large, 42, 9, couleur);
        if (estDessus) { w.roundRect(x, 550, large, 42, 9, rgb(255, 255, 255, 40)); }
        w.text(x + (large - w.textWidth(texte, 17)) / 2, 560, texte, 17, Color.White);
        return estDessus && w.wasClicked();
    }

    private method note(r: Reponse) {
        etapes[rang].finit(w);
        reponses[rang] = r;
        rang++;
        ecris();
    }

    // Tout est écrit après chaque réponse : fermer la fenêtre ne perd rien.
    method ecris() {
        let lignes = ["À LA MAIN", ""];
        for (let i, e in etapes) {
            let marque = match (reponses[i]) { Attendue => "?"; Oui => "✓"; Non => "✗"; Passee => "–"; };
            lignes.push("${marque} ${e.titre}${if (e.bilan() == "") "" else " : ${e.bilan()}"}");
            if (remarques[i].trim() != "") { lignes.push("    « ${remarques[i].trim()} »"); }
        }
        if (!writeFile(rapport, lignes.join("\n") + "\n")) { eprintln("Impossible d'écrire ${rapport}"); }
    }

    private method remercie() {
        let nombre = (r: Reponse) => reponses.filter(x => x == r).length;
        w.text(40, 46, "C'est fini, merci !", 28, encre());
        paragraphe(w, 40, 100, 820, "${nombre(Reponse.Oui)} choses marchent, ${nombre(Reponse.Non)} ne marchent pas, et ${nombre(Reponse.Passee)} ont été passées. Vos réponses sont dans ${rapport}.", 17, encre());
        if (bouton(40, 220, "Fermer", bleu())) { w.close(); }
    }
}

method(int) main(args: string[]) {
    let rapport = args.find(a => a.toInt() == null) ?? "a-la-main.txt";
    let numero = args.find(a => a.toInt() != null)?.toInt() ?? 1;
    let etapes = lesEtapes();
    try {
        let q = Questions(Window("Gallop, à la main", LARGEUR, HAUTEUR), rapport, etapes, min(max(numero, 1), etapes.length) - 1);
        while (q.w.isOpen()) {
            q.dessine();
            q.w.show();
        }
        q.ecris();
        return if (q.reponses.contains(Reponse.Non)) 1 else 0;
    } catch (e: MediaError) { eprintln("Pas de fenêtre : ${e.message}"); return 2; }
}
