// Les images à montrer, lues par quelques tâches pendant que la fenêtre continue de répondre.

private struct Lue { chemin: string; image: Image?; }

class Images {
    let largeur: int;                   // une image est réduite pour tenir dans cette place
    let hauteur: int;
    private let garde: int;             // combien restent en mémoire
    private let taches: int;
    private let demandes: Channel<string>;
    private let lues: Channel<Lue>;
    private let connues: Image?[string] = [];       // null : elle ne se lit pas. La plus anciennement montrée d'abord
    private let enRoute: bool[string] = [];

    constructor(largeur: int, hauteur: int, garde: int, taches: int) {
        this.largeur = largeur;
        this.hauteur = hauteur;
        this.garde = garde;
        this.taches = taches;
        let entree = Channel<string>();
        let sortie = Channel<Lue>();
        demandes = entree;
        lues = sortie;
        for (let i in 1..taches) {
            start(() => {
                for (let chemin in entree) { sortie.send(Lue { chemin: chemin, image: lis(chemin, largeur, hauteur) }); }
            });
        }
    }

    // Au début de chaque image de la fenêtre : range celles qui viennent d'arriver.
    method avance() {
        while (let l = lues.receive(0)) {
            enRoute.remove(l.chemin);
            connues[l.chemin] = l.image;
        }
        while (connues.length > garde) { for (let chemin in connues) { connues.remove(chemin); break; } }
    }

    // L'image de ce fichier. Si elle n'est pas encore là, la demande : null en attendant.
    method(Image?) de(chemin: string) {
        if (!connues.contains(chemin)) {
            // Pas trop d'avance : si l'on fait défiler vite, celles qui sont déjà passées ne retardent pas les autres.
            if (!enRoute.contains(chemin) && enRoute.length < 2 * taches) { enRoute[chemin] = true; demandes.send(chemin); }
            return null;
        }
        let image = connues[chemin];
        connues.remove(chemin);
        connues[chemin] = image;        // la plus récemment montrée passe en dernier
        return image;
    }

    method(bool) estIllisible(chemin: string) { return connues.contains(chemin) && connues[chemin] == null; }
    method(bool) travaille() { return enRoute.length > 0; }

    // Les fichiers ont pu changer : il faudra les relire.
    method oublieTout() { connues.clear(); }

    // Les tâches s'arrêtent après l'image en cours.
    method ferme() { demandes.close(); }
}

private method(Image?) lis(chemin: string, largeur: int, hauteur: int) {
    try { return loadImage(chemin, largeur, hauteur); } catch (e: MediaError) { return null; }
}

test "lit les images demandées, et dit lesquelles sont illisibles" {
    let d = createTempFolder()!;
    let c = Canvas(40, 20);
    c.clear(Color.Red);
    for (let i in 1..5) { c.save("${d}/${i}.png"); }
    writeFile("${d}/faux.png", "bonjour");
    let images = Images(10, 10, 3, 2);
    let attends = (chemin: string) => {
        while (images.de(chemin) == null && !images.estIllisible(chemin)) { images.avance(); sleep(0.001); }
        return if (let i = images.de(chemin)) "${i.width}x${i.height}" else "illisible";
    };
    check(attends("${d}/1.png") == "10x5" && attends("${d}/faux.png") == "illisible" && attends("${d}/absent.png") == "illisible");
    for (let i in 2..5) { check(attends("${d}/${i}.png") == "10x5"); }
    images.avance();
    check(images.de("${d}/1.png") == null && images.de("${d}/5.png") != null);     // trois au plus restent en mémoire
    images.oublieTout();
    for (let i in [1, 2, 3, 1, 4]) { attends("${d}/${i}.png"); }
    images.avance();
    check(images.de("${d}/1.png") != null && images.de("${d}/2.png") == null);     // la première, montrée deux fois, passe après la deuxième
    images.ferme();
    runProgram("rm", ["-r", d]);
}
