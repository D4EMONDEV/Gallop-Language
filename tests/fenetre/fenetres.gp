// Des fenêtres sans écran. tests/fenetre.py compare la sortie à fenetres.txt.
import pousse;

let ECHAP = 27;
let DROITE = 1073741903;
let GAUCHE = 1073741904;
let MAJ_DROITE = 1073742053;

method clavier() {
    let w = Window("Clavier", 200, 100);
    println("${w.isOpen()} ${w.elapsed} ${w.mouseX} ${w.mouseY} [${w.typed}] ${titre(0)}");
    pousse_touche(0, 97, true, false);
    pousse_touche(0, DROITE, true, false);
    pousse_touche(0, MAJ_DROITE, true, false);
    pousse_texte(0, "é");
    pousse_texte(0, "a");
    println("avant show : ${w.isDown(Key.A)} [${w.typed}]");
    w.show();
    println("${w.isDown(Key.A)} ${w.wasPressed(Key.A)} ${w.isDown(Key.Right)} ${w.isDown(Key.Shift)} ${w.isDown(Key.Left)} [${w.typed}]");
    pousse_touche(0, 97, true, true);
    w.show();
    println("${w.isDown(Key.A)} ${w.wasPressed(Key.A)} [${w.typed}]");
    pousse_touche(0, 97, false, false);
    frappe(1073741914);
    frappe(1073741913);
    w.show();
    println("${w.isDown(Key.A)} ${w.wasPressed(Key.A)} 2 : ${w.wasPressed(Key.Digit2)} 1 : ${w.wasPressed(Key.Digit1)} ${w.isDown(Key.Digit1)}");
    frappe(1073741912);     // Entrée et 0 du pavé numérique
    frappe(1073741922);
    w.show();
    println("${w.wasPressed(Key.Enter)} ${w.wasPressed(Key.Digit0)} ${w.wasPressed(Key.Space)}");
    pousse_autre(0, 527);   // une autre fenêtre passe devant
    w.show();
    println("${w.isDown(Key.Right)} ${w.isDown(Key.Shift)}");
    var toutes = 0;
    for (let touche in [Key.A, Key.Z, Key.Digit0, Key.Digit9, Key.Space, Key.Enter, Key.Escape, Key.Tab, Key.Backspace, Key.Delete]) { if (w.isDown(touche)) { toutes++; } }
    println(toutes);
    w.title = "Autre titre";
    w.show();
    println("${titre(0)} ${w.elapsed > 0.01 && w.elapsed < 0.1}");
    sleep(0.3);
    w.show();
    println(w.elapsed);
    pousse_autre(0, 528);   // l'utilisateur la ferme
    println(w.isOpen());
    w.show();
    println(w.isOpen());
    w.close();
    w.close();
    w.show();
    w.clear(Color.Red);
    println("${w.isOpen()} ${w.colorAt(3, 3) == rgb(230, 41, 55)}");
}

method souris() {
    let w = Window("Souris", 200, 100);
    pousse_souris(0, 30.7, 40);
    pousse_bouton(0, 1, true, 31, 41);
    pousse_bouton(0, 3, true, 31, 41);
    pousse_molette(0, 1);
    pousse_molette(0, 1.5);
    w.show();
    println("${w.mouseX} ${w.mouseY} ${w.isMouseDown()} ${w.wasClicked()} ${w.wasClicked(MouseButton.Right)} ${w.wasClicked(MouseButton.Middle)} ${w.wasReleased()} ${w.wheel}");
    pousse_bouton(0, 1, false, 50, 60);
    w.show();
    println("${w.mouseX} ${w.mouseY} ${w.isMouseDown()} ${w.wasClicked()} ${w.wasReleased()} ${w.isMouseDown(MouseButton.Right)} ${w.wheel}");
    // Un geste rapide : enfoncé puis tiré dans la même image, il part de l'endroit du clic ; relâché, il s'arrête là où il l'a été.
    pousse_bouton(0, 1, true, 10, 11);
    pousse_souris(0, 40, 41);
    w.show();
    printf("${w.wasClicked()} ${w.mouseX} ${w.mouseY}");
    pousse_souris(0, 45, 46);
    pousse_bouton(0, 1, false, 50, 51);
    pousse_souris(0, 90, 91);
    w.show();
    printf(", ${w.wasReleased()} ${w.mouseX} ${w.mouseY}");
    w.show();
    println(", ${w.mouseX} ${w.mouseY}");
    // Un ordinateur lent : tout cela dans une seule image. Chaque geste a la sienne, à sa place.
    pousse_bouton(0, 1, true, 10, 11);
    pousse_souris(0, 40, 41);
    pousse_bouton(0, 1, false, 50, 51);
    pousse_bouton(0, 1, true, 60, 61);
    pousse_bouton(0, 1, false, 60, 61);
    pousse_souris(0, 90, 91);
    for (let _ in 1..4) { w.show(); printf("${w.isMouseDown()} ${w.wasClicked()} ${w.wasReleased()} ${w.mouseX}, "); }
    println("");
    for (let i in 1..10) { pousse_bouton(0, 1, true, i, 0); pousse_bouton(0, 1, false, i + 100, 0); }       // plus qu'il n'en retient
    var clics = 0;
    for (let _ in 1..20) { w.show(); if (w.wasClicked()) { clics++; } }
    println("${clics > 3} ${w.isMouseDown()} ${w.mouseX}");
    pousse_bouton(0, 40, true, 50, 60);     // un bouton que rien ne connaît
    pousse_autre(0, 527);                   // une autre fenêtre passe devant : son bouton relâché ne viendra jamais ici
    w.show();
    println("${w.isMouseDown(MouseButton.Right)} ${w.isMouseDown()} ${w.wasClicked()}");
    // Agrandie, avec d'autres proportions : 200 x 100 devient 400 x 200, entre deux bandes.
    w.clear(Color.Red);
    change_taille(0, 400, 300);
    w.show();
    pousse_souris(0, 200, 150);
    w.show();
    println("${w.mouseX} ${w.mouseY} ${w.width} ${w.height} ${w.colorAt(199, 99) == rgb(230, 41, 55)}");
    pousse_souris(0, 10, 20);
    w.show();
    println("${w.mouseX} ${w.mouseY}");
    // Trop large : les bandes sont à gauche et à droite.
    change_taille(0, 500, 200);
    w.show();
    pousse_souris(0, 50, 0);
    w.show();
    println("${w.mouseX} ${w.mouseY}");
    change_taille(0, 400, 300);
    w.show();
    w.clear(Color.White);
    w.rect(10, 10, 1, 1, Color.Black);
    w.point(12, 10, Color.Black);
    println("${w.colorAt(10, 10).red()} ${w.colorAt(9, 10).red()} ${w.colorAt(11, 10).red()} ${w.colorAt(12, 10).red()}");
    // Une image entière d'un coup : à la taille du dessin, elle est étirée ; à celle de l'écran, chaque pixel est à sa place.
    let bleu = 0xFF0000FF;
    let rouge = 0xFFFF0000;
    println("${w.realWidth()} x ${w.realHeight()}");
    w.setPixels((0..<200 * 100).map(i => if (i % 200 < 100) bleu else rouge));
    println("${w.colorAt(20, 50)} ${w.colorAt(180, 50)} ${w.pixels().length} ${w.pixels()[0] == bleu} ${w.pixels().last() == rouge}");
    w.setPixels((0..<400 * 200).map(i => if (i / 400 < 100) rouge else bleu), 400, 200);
    println("${w.colorAt(20, 49)} ${w.colorAt(20, 50)}");
    w.setPixels([bleu, rouge], 2, 1);
    println("${w.colorAt(0, 99)} ${w.colorAt(199, 0)}");
    w.clear(Color.White);
    change_taille(0, 100, 50);
    w.show();
    println("${w.colorAt(0, 0).red()} ${w.colorAt(199, 99).red()}");
    w.isFullScreen = true;
    w.show();
    w.isFullScreen = false;
    w.show();
}

method commandes() {
    let w = Window("Commandes", 400, 300);
    var nom = "Zoé";
    var ville = "";
    let image = (quoi: string) => {
        w.show();
        w.clear(Color.White);
        let valide = w.button(20, 20, 100, 36, "Valider");
        nom = w.field(20, 70, 200, nom);
        ville = w.field(20, 120, 80, ville);
        println("${quoi.alignLeft(22)} ${valide} [${nom}] [${ville}]");
    };
    image("début");
    pousse_texte(0, "perdu");
    image("sans champ");
    pousse_bouton(0, 1, true, 30, 30);
    image("enfonce");
    pousse_bouton(0, 1, false, 30, 30);
    image("relâche");
    image("après");
    pousse_bouton(0, 1, true, 30, 30);
    image("enfonce");
    pousse_bouton(0, 1, false, 300, 200);
    image("relâche à côté");
    clique(30, 30);
    image("d'un seul coup");
    clique(200, 80);
    image("clic à la fin du nom");
    pousse_texte(0, "!");
    image("texte");
    frappe(GAUCHE);
    image("gauche");
    pousse_texte(0, "é");
    image("accent");
    frappe(8);
    image("efface avant");
    pousse_touche(0, 8, true, true);
    image("efface encore");
    frappe(127);
    image("efface après");
    frappe(127);
    image("rien après");
    clique(30, 80);
    image("clic au début");
    pousse_texte(0, "Mme ");
    image("texte au début");
    frappe(1073741901);
    image("fin");
    frappe(1073741898);
    image("début du champ");
    frappe(8);
    image("rien avant");
    frappe(9);
    image("tab");
    pousse_texte(0, "Aix en Provence, France");
    image("texte plus long");
    colle("collé\r\nici");
    pousse_touche(0, 1073742048, true, false);
    frappe(118);
    image("coller");
    pousse_touche(0, 1073742048, false, false);
    clique(300, 250);
    image("clic ailleurs");
    pousse_texte(0, "perdu");
    image("sans champ");
    frappe(9);
    image("tab, sans champ");
}

// Avec une police fabriquée : chaque lettre avance de 12.6 pixels ; A est un carré plein, B un carré troué.
method champs(police: string) {
    let w = Window("Champs", 300, 200);
    w.font = police;
    var a = "AAAABBBB";
    var b = "AB";
    var estValide = false;
    let montre = (quoi: string) => {
        w.show();
        w.clear(Color.White);
        a = w.field(10, 10, 80, a);         // la place de quatre lettres et demie
        b = w.field(10, 60, 200, b);
        if (w.button(10, 110, 100, 36, "A")) { estValide = true; }
        let lettres: string[] = [];
        for (let i in 0..4) {
            let x = floor(20 + i * 12.6 + 5.4);     // au milieu de la lettre, puis près de son bord
            let y = 28;
            lettres.push(if (w.colorAt(x, y).red() < 100) "A" else if (w.colorAt(x - 4, y).red() < 100) "B" else ".");
        }
        println("${quoi.alignLeft(20)} ${lettres.join("")} [${a}] [${b}]");
    };
    montre("début");
    clique(20 + 12.6 + 3, 28);      // sur la gauche de la deuxième lettre
    montre("clic à gauche");
    pousse_texte(0, "é");
    montre("texte");
    clique(20 + 12.6 * 3 + 9, 28);  // sur la droite de la quatrième
    montre("clic à droite");
    pousse_texte(0, "o");
    montre("texte");
    frappe(8);
    montre("efface");
    frappe(8);
    montre("efface");
    frappe(1073741901);
    montre("fin");
    clique(21, 28);
    montre("clic, défilé");
    frappe(127);
    montre("efface après");
    frappe(GAUCHE);
    montre("gauche");
    frappe(GAUCHE);
    montre("gauche");
    frappe(DROITE);
    montre("droite");
    frappe(1073741901);
    pousse_texte(0, "o");
    montre("fin, texte");
    a = "A";
    pousse_texte(0, "B");
    montre("raccourci");
    frappe(9);
    montre("tab");
    pousse_texte(0, "o");
    montre("à la fin");
    frappe(9);
    montre("tab");
    pousse_texte(0, "o");
    montre("premier champ");
    pousse_bouton(0, 1, true, 250, 180);
    montre("enfonce dehors");
    pousse_bouton(0, 1, false, 20, 120);
    montre("relâche dessus");
    println(estValide);
    w.button(150, 110, 40, 36, "AAAAAA");       // trop de texte pour ce bouton : il s'écrit plus petit
    println("${w.colorAt(147, 128) == w.colorAt(280, 10)} ${w.colorAt(193, 128) == w.colorAt(280, 10)} ${w.colorAt(170, 128).red() < 100}");
}

// Ce qui est choisi dans un champ, sur son fond bleu. La lettre B a un trou en son milieu, où ce fond se voit.
method selection(police: string) {
    let w = Window("Choisir du texte", 300, 200);
    w.font = police;
    var a = "BB BBB B";
    var b = "BBBBBB";
    let image = (quoi: string) => {
        w.show();
        w.clear(Color.White);
        a = w.field(10, 10, 200, a);
        b = w.field(10, 60, 80, b);         // la place de quatre lettres et demie
        let bleus = (x: double, y: double, nombre: int) => {
            var marques = "";
            for (let i in 0..<nombre) { marques += if (w.colorAt(floor(x + i * 12.6 + 1), floor(y)) == rgb(180, 210, 252)) "#" else "."; }
            return marques;
        };
        println("${quoi.alignLeft(22)} [${a}] ${bleus(20, 17, 9)} [${b}] ${bleus(20, 67, 5)}");
    };
    let MAJ = 1073742049;
    let CTRL = 1073742048;
    let FIN = 1073741901;
    let DEBUT = 1073741898;
    let lettre = (i: double) => 20 + i * 12.6 + 1;      // le bord gauche de la lettre i du premier champ
    image("début");
    pousse_bouton(0, 1, true, lettre(1), 28);
    image("enfonce");
    pousse_souris(0, lettre(5), 28);
    image("glisse");
    pousse_souris(0, 295, 28);
    image("glisse dehors");
    pousse_souris(0, 2, 28);
    image("glisse de l'autre côté");
    pousse_souris(0, lettre(4), 190);
    image("glisse plus bas");
    pousse_bouton(0, 1, false, lettre(4), 190);
    image("relâche");
    pousse_souris(0, lettre(7), 28);
    image("bouge sans choisir");
    pousse_texte(0, "A");
    image("remplace");
    pousse_clic(0, 2, lettre(4), 28);
    image("deux clics");
    frappe(127);
    image("efface après");
    pousse_clic(0, 3, lettre(4), 28);
    image("trois clics");
    frappe(8);
    image("efface tout");
    pousse_texte(0, "AB AB");
    image("texte");
    pousse_touche(0, MAJ, true, false);
    frappe(GAUCHE);
    image("maj gauche");
    frappe(GAUCHE);
    frappe(GAUCHE);
    image("une frappe par image");
    frappe(DEBUT);
    image("maj début");
    frappe(DROITE);
    image("maj droite");
    frappe(FIN);
    image("maj fin");
    frappe(DEBUT);
    image("maj début");
    pousse_touche(0, MAJ, false, false);
    frappe(DROITE);
    image("droite, au bord");
    pousse_touche(0, MAJ, true, false);
    frappe(GAUCHE); image("maj gauche");
    frappe(GAUCHE); image("maj gauche");
    pousse_touche(0, MAJ, false, false);
    frappe(GAUCHE); image("gauche, au bord");
    pousse_texte(0, "B"); image("écrit là");
    frappe(8); image("l'efface");
    frappe(FIN); image("fin");
    pousse_touche(0, CTRL, true, false);
    frappe(GAUCHE);
    image("ctrl gauche");
    frappe(GAUCHE);
    image("ctrl gauche");
    frappe(DROITE);
    image("ctrl droite");
    frappe(97);
    image("ctrl a");
    colle("avant");
    frappe(99);
    image("ctrl c");
    println(copie());
    frappe(FIN);
    image("fin");
    frappe(99);
    image("rien à copier");
    println(copie());
    frappe(118);
    image("ctrl v");
    frappe(8);
    image("ctrl effacer");
    frappe(97);
    image("ctrl a");
    frappe(120);
    image("ctrl x");
    println("[${copie()}]");
    pousse_touche(0, CTRL, false, false);
    clique(lettre(0), 78);
    image("autre champ");
    pousse_touche(0, MAJ, true, false);
    clique(lettre(3), 78);
    image("maj clic");
    clique(lettre(1), 78);
    image("maj clic, moins loin");
    pousse_touche(0, MAJ, false, false);
    pousse_bouton(0, 1, true, lettre(2), 78);
    image("enfonce");
    pousse_souris(0, 120, 78);
    image("défile");
    image("défile encore");
    image("au bout");
    pousse_souris(0, 5, 78);
    image("défile avant");
    image("défile avant");
    image("défile avant");
    pousse_bouton(0, 1, false, 5, 78);
    b = "B";
    image("texte raccourci");
    frappe(9);
    image("tab, sans autre champ");
    clique(lettre(4), 28);
    image("retour");
}

method(string) vus(places: int[]) {
    let parts: string[] = [];
    for (let i in 0..<places.length by 2) {
        parts.push(match (ecran(0, places[i], places[i + 1])) { 16777215 => "blanc"; 15083831 => "rouge"; 28390 => "bleu"; 0 => "noir"; else => "autre"; });
    }
    return parts.join(" ");
}

// Un vrai écran met un moment à montrer une nouvelle fenêtre, ou une nouvelle taille ; davantage si l'ordinateur est occupé.
method patiente(w: Window) { for (let i in 1..20) { w.show(); } }

method montre() {
    let w = Window("Montre", 200, 100);
    w.clear(Color.White);
    w.rect(0, 0, 100, 100, Color.Red);
    w.rect(190, 90, 10, 10, Color.Blue);
    println(vus([50, 50]));
    patiente(w);
    println(vus([0, 0, 99, 99, 100, 0, 189, 89, 190, 90, 199, 99]));
    change_taille(0, 400, 300);         // 400 x 200, entre deux bandes de 50
    patiente(w);
    println(vus([0, 49, 0, 50, 190, 249, 210, 249, 390, 240, 399, 249, 399, 250]));
    change_taille(0, 500, 200);
    patiente(w);
    println(vus([49, 0, 50, 0, 240, 199, 260, 0, 449, 199, 450, 199]));
    w.isFullScreen = true;
    w.show();
    printf("${est_plein(0)} ");
    w.isFullScreen = false;
    w.show();
    println(est_plein(0));
}

method fermeture() {
    let w = Window("À fermer", 100, 100);
    w.show();
    w.close();
    println(w.isOpen());
    w.close();
    w.show();
}

method plusieurs() {
    let a = Window("A", 100, 100);
    let b = Window("B", 100, 100);
    pousse_touche(0, 97, true, false);
    pousse_touche(1, 98, true, false);
    a.show();
    println("${a.isDown(Key.A)} ${a.isDown(Key.B)} ${b.isDown(Key.A)} ${b.isDown(Key.B)} ${b.wasPressed(Key.B)}");
    b.show();
    println("${b.wasPressed(Key.B)}");
    // Chacune son tour : aucune ne perd ce que l'autre a lu pour elle.
    for (let i in 1..2) {
        pousse_texte(0, "a");
        pousse_texte(1, "b");
        pousse_texte(1, "é");
        pousse_bouton(1, 1, true, 20, 30);
        pousse_molette(1, i);
        pousse_bouton(1, 1, false, 20, 30);
        a.show();
        b.show();
        println("[${a.typed}] ${a.wasClicked()} ${a.wheel} [${b.typed}] ${b.wasClicked()} ${b.wasReleased()} ${b.wheel} ${b.mouseX}");
    }
    a.show();
    b.show();
    println("[${a.typed}] [${b.typed}] ${b.wasClicked()} ${b.wheel}");
    pousse_autre(0, 528);
    b.show();
    println("${a.isOpen()} ${b.isOpen()}");
    pousse_autre(0, 256);
    b.show();
    println("${a.isOpen()} ${b.isOpen()}");
}

class Jeu extends Window {
    var points: int = 0;
    constructor() { super("Jeu", 50, 50); }
    override method show() { points++; super.show(); }
    destructor() { println("fin du jeu : ${points}"); }
}

// Ce dont se sert une application qui attend l'utilisateur au lieu de bouger toute seule.
method attente() {
    let w = Window("Attente", 200, 100);
    let dure = (secondes: double) => {
        let debut = clock();
        w.waitForInput(secondes);
        let passees = clock() - debut;
        return if (passees < 0.02) "aussitôt" else if (passees >= secondes - 0.01 && passees < secondes + 0.2) "attend" else "${passees}";
    };
    // Trois images après un geste, elle dort jusqu'au suivant.
    pousse_souris(0, 10, 10);
    printf("après un geste :");
    for (let i in 1..5) { w.show(); printf(" ${dure(0.1)}"); }
    println("");
    println("sans durée : ${dure(0)} ${dure(-1)}");
    pousse_texte(0, "é");
    pousse_bouton(0, 1, true, 50, 60);
    println("un geste : ${dure(5)} [${w.typed}] ${w.wasClicked()} ${w.mouseX} ${w.mouseY}");
    w.show();
    println("puis : [${w.typed}] ${w.wasClicked()} ${w.isMouseDown()} ${dure(5)}");
    let autre = Window("Autre", 50, 50);
    for (let i in 1..3) { w.show(); autre.show(); }
    pousse_souris(1, 5, 5);
    println("l'autre fenêtre : ${dure(5)} ${dure(5)}");
    autre.show();
    println("${autre.mouseX}");
    autre.close();
    for (let i in 1..5) { w.show(); }       // l'autre fenêtre, en se fermant, a pu lui dire quelque chose
    pousse_autre(0, 528);
    println("fermée : ${dure(5)} ${w.isOpen()} ${dure(5)}");
    for (let i in 1..5) { w.show(); }
    println("${w.isOpen()} ${dure(0.5)}");
    w.close();
    println("après close : ${dure(5)}");
}

method repetitions() {
    let w = Window("Répétitions", 200, 100);
    let bas = 1073741905;
    let dis = () => { w.show(); println("bas : ${w.isDown(Key.Down)} ${w.wasPressed(Key.Down)} ${w.wasTyped(Key.Down)} ; z : ${w.wasPressed(Key.Z)} ${w.wasTyped(Key.Z)}"); };
    pousse_touche(0, bas, true, false);
    dis();
    dis();
    pousse_touche(0, bas, true, true);
    pousse_touche(0, 122, true, true);
    dis();
    dis();
    pousse_touche(0, bas, false, false);
    dis();
    println("${w.textHeight(16) == w.textHeight(32) / 2} ${w.textHeight(20) > 20} ${w.textHeight(20) < 30}");
}

// Le champ qui reçoit ce que l'on tape, parmi trois.
method choixDuChamp() {
    let w = Window("Choix", 300, 300);
    let textes = ["", "", ""];
    var montres = 3;
    let ecrit = (quoi: string) => {
        for (let k in 1..2) {
            w.show();
            for (let i in 0..<montres) { textes[i] = w.field(10, 10 + 50 * i, 200, textes[i]); }
        }
        println("${quoi.alignLeft(18)} ${textes} ${w.isTyping()}");
    };
    let tape = (quoi: string, texte: string) => { ecrit(quoi); pousse_texte(0, texte); ecrit("  tape ${texte}"); };
    tape("aucun", "x");
    w.focusField(10, 60);
    tape("focusField", "a");
    frappe(9);
    tape("Tab", "b");
    pousse_touche(0, MAJ_DROITE, true, false);
    frappe(9);
    tape("Maj+Tab", "c");
    frappe(9);
    tape("Maj+Tab", "d");
    frappe(9);
    tape("Maj+Tab, premier", "e");
    pousse_touche(0, MAJ_DROITE, false, false);
    w.focusField(10, 110);
    tape("focusField", "f");
    montres = 2;
    tape("il disparaît", "g");
    montres = 3;
    tape("il revient", "h");
    clique(20, 20);
    ecrit("clic");
    w.focusField(10, 60);       // il l'emporte sur le clic de la même image
    clique(20, 20);
    w.show();
    w.focusField(10, 60);
    for (let i in 0..2) { textes[i] = w.field(10, 10 + 50 * i, 200, textes[i]); }
    tape("les deux", "i");
}

method main(args: string[]) {
    clavier();
    souris();
    commandes();
    champs(args[0]);
    selection(args[0]);
    montre();
    fermeture();
    plusieurs();
    attente();
    repetitions();
    choixDuChamp();
    let j = Jeu();
    let debut = clock();
    for (let i in 1..31) { j.show(); }
    let duree = clock() - debut;
    println("30 images : ${duree > 0.47 && duree < 0.8}");
}
