// Les questions, dans l'ordre. Chacune dessine ce qu'il faut regarder, et mesure ce qu'elle peut.
import couleurs;
import son;

abstract class Etape {
    let titre: string;
    let consigne: string;
    let oui: string = "Ça marche";

    constructor(titre: string, consigne: string) { this.titre = titre; this.consigne = consigne; }

    // Ce que l'on montre, à partir de cette hauteur.
    method dessine(w: Window, y: double) { }
    // Ce que le programme a vu de lui-même, pour le rapport.
    method(string) bilan() { return ""; }
    // Avant de passer à une autre question.
    method finit(w: Window) { }
}

// Un texte sur plusieurs lignes ; renvoie la hauteur où il finit.
method(double) paragraphe(w: Window, x: double, y: double, large: double, texte: string, taille: double, couleur: Color) {
    var haut = y;
    var ligne = "";
    for (let mot in texte.split(' ')) {
        let plus = if (ligne == "") mot else "${ligne} ${mot}";
        if (w.textWidth(plus, taille) > large && ligne != "") {
            w.text(x, haut, ligne, taille, couleur);
            haut += taille * 1.45;
            ligne = mot;
        } else { ligne = plus; }
    }
    w.text(x, haut, ligne, taille, couleur);
    return haut + taille * 1.45;
}


class Ecran extends Etape {
    private var images: int = 0;
    private var debut: double = 0.0;
    private var fin: double = 0.0;              // la dernière image : le rapport s'écrit bien après
    private var estQuittee: bool = false;
    private var vues: string[] = [];

    constructor() { super("L'écran", "Le texte et les traits sont nets, et l'on voit en entier les quatre coins rouges. Agrandissez la fenêtre, puis le bouton la met en plein écran et l'en sort : le dessin suit, sans trembler."); }

    override method dessine(w: Window, y: double) {
        for (let x in [0.0, double(w.width - 14)]) { for (let haut in [0.0, double(w.height - 14)]) { w.rect(x, haut, 14, 14, rouge()); } }
        var x = 40.0;
        for (let taille in [10, 13, 17, 24, 36]) { w.text(x, y, "Été à Noël", taille, encre()); x += w.textWidth("Été à Noël", taille) + 24; }
        for (let i in 0..40) { w.line(40 + i * 6, y + 70, 40 + i * 6, y + 150, 1, encre()); w.line(320, y + 70 + i * 2, 420, y + 70 + i * 2, if (i % 2 == 0) 1 else 0, encre()); }
        w.circle(500, y + 110, 40, 2, encre());
        // Une bille qui va et vient : à 60 images par seconde, elle glisse.
        let t = clock();
        w.circle(700 + 120 * sin(t * 2), y + 110, 12, vert());
        if (images == 0 || estQuittee) { debut = t; images = 0; estQuittee = false; }
        images++;
        fin = t;
        let taille = "${w.realWidth()} x ${w.realHeight()}";
        if (!vues.contains(taille) && vues.length < 8) { vues.push(taille); }
        if (w.button(40, y + 190, "Plein écran")) { w.isFullScreen = !w.isFullScreen; }
        w.text(200, y + 198, "ou F11, et Échap pour en sortir", 14, pale());
        if (w.wasPressed(Key.F11)) { w.isFullScreen = !w.isFullScreen; }
        if (w.wasPressed(Key.Escape)) { w.isFullScreen = false; }
    }

    override method(string) bilan() { return "${round(double(images) / max(fin - debut, 0.001))} images par seconde, tailles en pixels ${vues.join(", ")}"; }
    override method finit(w: Window) { w.isFullScreen = false; estQuittee = true; }
}

class Souris extends Etape {
    private let cibles: int[][] = [[60, 230], [830, 230], [60, 450], [830, 450], [450, 340]];
    private let touchees: bool[] = [false; 5].copy();
    private var rates: int = 0;
    private var crans: double = 0.0;
    private var aTourne: bool = false;          // monter puis redescendre ramène les crans à zéro

    constructor() { super("La souris", "Cliquez au milieu de chaque croix : elle devient verte, et le point bleu suit exactement la pointe de la souris. La molette, ou deux doigts sur le pavé tactile, fait monter et descendre le nombre."); }

    override method dessine(w: Window, y: double) {
        let surUne = cibles.any(c => abs(w.mouseX - c[0]) <= 5 && abs(w.mouseY - c[1]) <= 5);
        for (let i, c in cibles) {
            if (w.wasClicked() && abs(w.mouseX - c[0]) <= 5 && abs(w.mouseY - c[1]) <= 5) { touchees[i] = true; }
            let couleur = if (touchees[i]) vert() else encre();
            w.line(c[0] - 14, c[1], c[0] + 14, c[1], 2, couleur);
            w.line(c[0], c[1] - 14, c[0], c[1] + 14, 2, couleur);
        }
        if (w.wasClicked() && !surUne && w.mouseY > y && w.mouseY < 470) { rates++; }
        crans += w.wheel;
        if (w.wheel != 0) { aTourne = true; }
        w.text(430, 400, "${round(crans * 10) / 10.0}".replace(".", ","), 24, encre());
        w.circle(w.mouseX, w.mouseY, 3, rgb(45, 98, 214));
    }

    override method(string) bilan() { return "${touchees.filter(t => t).length} croix sur 5, ${rates} clics à côté, molette ${if (aTourne) "vue" else "immobile"}"; }
}

class Clavier extends Etape {
    private let modele: string = "Été, où ça ? ë ê ñ € @ # { }";
    private var texte: string = "";
    private var emoji: string = "";
    private let touches: string[] = [];

    constructor() { super("Le clavier", "Recopiez la ligne au-dessus du premier champ. Dans le second, mettez un émoji : touche Windows et « ; ». Un petit carré est normal : Gallop ne sait pas encore les dessiner. Hors des champs, une touche enfoncée montre son nom dans Gallop : celui qui est écrit dessus, ou Left pour ←."); }

    override method dessine(w: Window, y: double) {
        w.text(40, y, modele, 20, encre());
        texte = w.field(40, y + 34, 500, texte);
        if (texte != "") { w.text(560, y + 42, if (texte == modele) "exactement" else "pas encore pareil", 15, if (texte == modele) vert() else pale()); }
        emoji = w.field(40, y + 90, 500, emoji);
        if (emoji != "") { w.text(560, y + 98, "${emoji.length} caractère${if (emoji.length > 1) "s" else ""}", 15, pale()); }
        if (!w.isTyping()) { for (let k in lesTouches()) { if (w.wasPressed(k)) { touches.push("${k}"); } } }
        w.text(40, y + 150, "Cliquez ici, hors des champs, puis appuyez sur A, Z, Q, M, les flèches, Suppr, F5...", 14, pale());
        w.text(40, y + 176, touches.slice(max(touches.length - 8, 0), touches.length).join("  "), 20, encre());
    }

    override method(string) bilan() {
        let codes = emoji.toBytes().map(b => b.toHex()).join(" ");
        return "« ${texte} » ${if (texte == modele) "exact" else "au lieu de « ${modele} »"}, émoji « ${emoji} » (${codes}), touches ${touches.join(" ")}";
    }
}

private method(Key[]) lesTouches() {
    return [Key.A, Key.Z, Key.Q, Key.W, Key.M, Key.E, Key.Left, Key.Right, Key.Up, Key.Down, Key.Delete, Key.Backspace, Key.Enter, Key.Escape, Key.Tab, Key.Space, Key.Shift, Key.Control, Key.Alt,
        Key.F5, Key.F10, Key.Home, Key.End, Key.Digit1, Key.Digit7].copy();
}

class Copie extends Etape {
    private var ici: string = "Copié depuis Gallop : é à ü € 🐴";
    private var retour: string = "";

    constructor() { super("Copier et coller", "Dans le premier champ, Ctrl+A puis Ctrl+C. Collez dans le Bloc-notes : le texte est le même, accents compris, et un cheval à la place du carré. Changez-y un mot, copiez la ligne, et collez-la dans le second champ."); }

    override method dessine(w: Window, y: double) {
        ici = w.field(40, y, 620, ici);
        retour = w.field(40, y + 60, 620, retour);
        if (w.button(40, y + 120, "Ouvrir le Bloc-notes")) { let _ = start(() => runProgram("notepad.exe", [])); }
    }

    override method(string) bilan() { return "revenu : « ${retour} »"; }
}

class Son extends Etape {
    private var notes: Sound? = null;
    private var panne: string = "";
    private var tourne: bool = false;

    constructor() {
        super("Le son", "« Jouer » fait entendre trois notes qui montent, sans craquement. « Doucement », les mêmes, bien moins fort. « Sans fin » les répète jusqu'à un second clic.");
    }

    override method dessine(w: Window, y: double) {
        // Seulement maintenant : si l'ordinateur tarde à répondre, la fenêtre est déjà ouverte.
        if (notes == null && panne == "") { try { notes = troisNotes(); } catch (e: MediaError) { panne = e.message; } }
        let s = notes ?? { w.text(40, y, "Pas de son : ${panne}", 16, rouge()); return; };
        if (w.button(40, y, "Jouer")) { s.volume = 1.0; s.play(); }
        if (w.button(160, y, "Doucement")) { s.volume = 0.15; s.play(); }
        if (w.button(320, y, "Sans fin")) { tourne = !tourne; s.volume = 0.5; if (tourne) { s.loop(); } else { s.stop(); } }
        w.text(40, y + 60, if (s.isPlaying()) "On doit entendre quelque chose." else "Silence.", 15, pale());
    }

    override method(string) bilan() { return panne; }
    override method finit(w: Window) { if (let s = notes) { s.stop(); } tourne = false; }
}

class Fichiers extends Etape {
    private var choisi: string = "";
    private var ecrit: string = "";

    constructor() { super("Choisir un fichier", "« Enregistrer » ouvre la fenêtre de Windows, en français, et propose « été à Noël.txt » : acceptez, dans le dossier de votre choix. « Ouvrir » le retrouve, et son contenu s'affiche. Essayez aussi d'annuler : rien ne doit se passer."); }

    override method dessine(w: Window, y: double) {
        if (w.button(40, y, "Enregistrer")) {
            if (let chemin = w.chooseNewFile("été à Noël.txt")) { ecrit = if (writeFile(chemin, "Écrit par Gallop à ${now()}\n")) chemin else "impossible d'écrire ${chemin}"; }
        }
        if (w.button(200, y, "Ouvrir")) {
            if (let chemin = w.chooseFile(["txt"])) { choisi = "${chemin} : ${(readFile(chemin) ?? "illisible").split('\n')[0]}"; }
        }
        paragraphe(w, 40, y + 60, 820, if (ecrit == "") "" else "Enregistré : ${ecrit}", 15, pale());
        paragraphe(w, 40, y + 130, 820, if (choisi == "") "" else "Ouvert : ${choisi}", 15, pale());
    }

    override method(string) bilan() { return "enregistré « ${ecrit} », ouvert « ${choisi} »"; }
}

class Corbeille extends Etape {
    private let fichier: string = "${fullPath(".") ?? "."}/Essai de Gallop, à jeter.txt";
    private var dit: string = "";

    constructor() { super("La corbeille", "« Jeter » crée un petit fichier et le met à la corbeille. Ouvrez-la depuis le bureau : il y est. Clic droit, « Restaurer », puis « Est-il revenu ? »."); }

    override method dessine(w: Window, y: double) {
        if (w.button(40, y, "Jeter")) {
            dit = if (!writeFile(fichier, "à jeter\n")) "impossible de le créer" else if (!moveToTrash(fichier)) "refusé" else if (fileExists(fichier)) "il est encore là" else "jeté";
        }
        if (w.button(160, y, "Est-il revenu ?")) { dit = if (fileExists(fichier)) "revenu à sa place" else "pas revenu"; }
        paragraphe(w, 40, y + 60, 820, fichier, 14, pale());
        w.text(40, y + 110, dit, 20, encre());
    }

    override method(string) bilan() { return dit; }
    override method finit(w: Window) { deleteFile(fichier); }
}

class Ouvrir extends Etape {
    private var dit: string[] = [];

    constructor() { super("Ouvrir autre chose", "Les trois boutons ouvrent le navigateur sur une page, l'explorateur sur ce dossier, et un texte dans son programme habituel."); }

    override method dessine(w: Window, y: double) {
        if (w.button(40, y, "Une page")) { dit.push("page ${open("https://example.com")}"); }
        if (w.button(180, y, "Ce dossier")) { dit.push("dossier ${open(fullPath(".") ?? ".")}"); }
        if (w.button(340, y, "Un texte")) {
            let texte = "${fullPath(".") ?? "."}/a-lire.txt";
            writeFile(texte, "Ouvert par Gallop.\n");
            dit.push("texte ${open(texte)}");
        }
        w.text(40, y + 60, dit.join(", "), 15, pale());
    }

    override method(string) bilan() { return dit.join(", "); }
    override method finit(w: Window) { deleteFile("${fullPath(".") ?? "."}/a-lire.txt"); }
}

// Ce qui se passe hors de cette fenêtre : une liste à suivre.
class AFaire extends Etape {
    private let lignes: string[];

    constructor(titre: string, consigne: string, lignes: string[]) { super(titre, consigne); this.lignes = lignes; }

    override method dessine(w: Window, y: double) {
        var haut = y - 20;
        for (let l in lignes) {
            w.circle(48, haut + 11, 3, pale());
            haut = paragraphe(w, 64, haut, 790, l, 16, encre()) + 7;
        }
    }
}

method(Etape[]) lesEtapes() {
    let toutes: Etape[] = [Ecran(), Souris(), Clavier(), Copie(), Son(), Fichiers(), Corbeille(), Ouvrir(),
        AFaire("L'installateur", "Dans le dossier où est LISEZMOI.txt, double-cliquez sur gallop-...-setup.exe. Gardez cette fenêtre ouverte à côté.", [
            "Si un écran bleu dit « Windows a protégé votre ordinateur » : « Informations complémentaires », puis « Exécuter quand même ».",
            "Le terminal affiche correctement les accents, et dit à la fin que Gallop est prêt.",
            "Si VS Code est déjà là, il dit y avoir ajouté son extension.",
            "Gallop est dans Paramètres, Applications, Applications installées."]),
        AFaire("Le terminal", "Ouvrez un nouveau terminal (PowerShell), et tapez ces lignes.", [
            "gallop --version        →  Gallop ${version()}",
            "gallop new essai ; cd essai ; gallop run        →  il salue",
            "gallop run ..\\rien.gp        →  une erreur dans son cadre, aux traits bien droits, en couleurs",
            "Dans sources\\examples : gallop run calculatrice.gp, répondez-lui ; puis relancez-le, et arrêtez-le avec Ctrl+C."]),
        AFaire("VS Code", "Ouvrez le dossier « essai » dans VS Code, puis main.gp.", [
            "Les mots du langage sont en couleurs, et le fichier a l'icône de Gallop.",
            "Une faute, comme « printl(1); », est soulignée pendant la frappe ; une ampoule propose de la corriger.",
            "En tapant « pri », la liste propose print, printf et println. La souris posée sur l'un d'eux l'explique.",
            "Le bouton « Lancer », au-dessus de main, lance le programme dans le terminal."]),
        AFaire("Mes échecs", "Dans un terminal, allez dans sources\\applications\\echecs.", [
            "gallop run exemple        →  la partie s'ouvre : trouvez le mat en deux coups. Chaque coup fait un petit bruit de bois.",
            "gallop build        →  il crée echecs.exe",
            "Un double-clic sur echecs.exe dans l'explorateur l'ouvre, sans fenêtre noire à côté.",
            "Jouez quelques coups, fermez, rouvrez : la partie est toujours là."]),
        AFaire("Retirer Gallop", "Seulement si vous voulez le vérifier maintenant : l'installateur le remettra. Sinon, « Passer ».", [
            "Paramètres, Applications, Applications installées, Gallop, Désinstaller.",
            "Dans un nouveau terminal, « gallop » n'existe plus.",
            "Relancez l'installateur."])];
    return toutes;
}

// Le numéro écrit dans le nom de l'installateur, à côté.
private method(string) version() {
    for (let nom in listFolder(".") ?? []) { if (nom.startsWith("gallop-") && nom.endsWith("-setup.exe")) { return nom.split('-')[1]; } }
    return "...";
}
