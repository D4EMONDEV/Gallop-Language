// Le choix d'un fichier. tests/fenetre.py met un faux « zenity » à la place de celui du système : rien ne s'ouvre à l'écran.
import pousse;

method essaie(quoi: string, choisit: () => string?) {
    let reponse = getEnv("REPONSE")!;
    for (let r in ["/tmp/été à Noël.json", "-"]) {      // « - » : l'utilisateur renonce
        writeFile(reponse, r);
        println("${quoi} : ${choisit() ?? "rien"}");
    }
}

method main(args: string[]) {
    let w = Window("Choix", 200, 100);
    w.show();
    if (args[0] == "ferme") {                           // l'utilisateur ferme le programme sans avoir choisi
        pousse_autre(0, 528);
        println("${w.chooseFile() ?? "rien"} ${w.isOpen()}");
        sleep(args[1].toDouble()!);                     // la réponse arrive quand plus personne ne l'attend
        println(w.chooseFolder() ?? "rien");
        return;
    }
    if (args[0] == "echec") {
        try { println(w.chooseFile() ?? "rien"); } catch (e: MediaError) { println("panne : ${e.message}"); }
        return;
    }
    essaie("fichier", () => w.chooseFile());
    essaie("json ou csv", () => w.chooseFile(["json", ".csv"]));
    essaie("nouveau", () => w.chooseNewFile("budget 2026.json"));
    essaie("dossier", () => w.chooseFolder());
    var nom = "abc";
    let image = () => { w.show(); nom = w.field(10, 10, 100, nom); println("${nom} ${w.wasClicked()} ${w.isDown(Key.A)} ${w.isTyping()}"); };
    w.focusField(10, 10);
    image();
    pousse_texte(0, "perdu");                           // tapé pendant le choix : ce n'était pas pour ce champ
    pousse_bouton(0, 1, true, 150, 50);
    pousse_touche(0, 97, true, false);
    println(w.chooseFile() ?? "rien");
    image();
    pousse_texte(0, "d");
    image();
    println(w.isOpen());
}
