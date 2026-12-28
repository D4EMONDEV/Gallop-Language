// Le dessin sans fenêtre, au pixel près. Les textes et les fichiers se vérifient dans tests/fenetre.py : ils dépendent de l'ordinateur.
method(string) signe(c: Color) {
    if (c.alpha() == 0) { return "."; }
    if (c.alpha() < 255) { return "+"; }
    return match (c.red() * 1000000 + c.green() * 1000 + c.blue()) {
        0 => "#"; 255255255 => "o"; 230041055 => "R"; 110230 => "B"; else => "?";
    };
}

method montre(titre: string, i: Image) {
    println("${titre} ${i.width}x${i.height}");
    for (let y in 0..<i.height) {
        let ligne: string[] = [];
        for (let x in 0..<i.width) { ligne.push(signe(i.colorAt(x, y))); }
        println("  " + ligne.join(""));
    }
}

method(Canvas) feuille(action: (Canvas) => void) {
    let c = Canvas(16, 8);
    action(c);
    return c;
}

method formes() {
    montre("rien", Canvas(3, 1));
    montre("rectangle", feuille(c => c.rect(2, 1, 5, 3, Color.Red)));
    montre("à l'envers", feuille(c => c.rect(7, 4, -5, -3, Color.Red)));
    montre("qui dépasse", feuille(c => c.rect(-3, -2, 5, 4, Color.Red)));
    montre("à moitié", feuille(c => c.rect(1.5, 1, 4, 2.5, Color.Red)));
    montre("tour", feuille(c => c.rect(1, 1, 12, 6, 2, Color.Blue)));
    montre("tour, à l'envers", feuille(c => c.rect(13, 7, -12, -6, 1, Color.Blue)));
    montre("coins trop ronds", feuille(c => c.roundRect(1, 1, 14, 6, 50, Color.Red)));
    montre("coins ronds", feuille(c => c.roundRect(0, 0, 16, 8, 3, Color.Red)));
    montre("cercle", feuille(c => c.circle(8, 4, 4, Color.Red)));
    montre("tour d'un cercle", feuille(c => c.circle(8, 4, 4, 1.5, Color.Red)));
    montre("ellipse", feuille(c => c.ellipse(8, 4, 8, 3, Color.Blue)));
    montre("traits droits", feuille(c => { c.line(1, 1, 14, 1, 1, Color.Black); c.line(3, 0, 3, 8, 2, Color.Red); c.line(6, 5, 6, 5, 1, Color.Blue); }));
    montre("trait penché", feuille(c => c.line(1, 1, 14, 6, 2, Color.Black)));
    montre("gros trait", feuille(c => c.line(4, 4, 11, 4, 4, Color.Black)));
    montre("trait très fin", feuille(c => c.line(1, 1, 14, 6, 0, Color.Black)));
    montre("triangle à moitié dehors", feuille(c => c.polygon([-20, 0, 10, 0, 4, 8], Color.Red)));
    montre("triangle", feuille(c => c.polygon([0, 0, 16, 0, 0, 8], Color.Red)));
    montre("à l'envers", feuille(c => c.polygon([0, 8, 16, 0, 0, 0], Color.Red)));
    montre("tour d'un triangle", feuille(c => c.polygon([2, 1, 13, 1, 2, 6], 1, Color.Red)));
    montre("points", feuille(c => { c.point(0, 0, Color.Red); c.point(15, 7, Color.Blue); c.point(16, 0, Color.Red); c.point(-1, -1, Color.Red); }));
    montre("plus grand que la feuille", feuille(c => c.circle(8, 4, 1000, Color.Red)));
    montre("loin", feuille(c => { c.circle(1e9, 4, 5, Color.Red); c.rect(-1e18, 3, 2e18, 1, Color.Red); c.line(-1e6, 5, 1e6, 5.001, 1, Color.Blue); }));
    montre("trop loin", feuille(c => { c.circle(1e18, 1e18, 5, Color.Red); c.line(1e15, -1e15, 2e15, 1e15, 3, Color.Red); c.rect(1e17, 1e17, 5, 5, Color.Red);
        c.image(c, 1e17, 0); c.image(c, -1e17, 1e17, 9, 9, 45); c.text(1e17, -1e17, "a", 20, Color.Red); }));
    let nul = 0.0;
    montre("impossible", feuille(c => { c.circle(1 / nul, 4, 5, Color.Red); c.circle(8, 4, nul / nul, Color.Red); c.circle(8, 4, -3, Color.Red);
        c.line(0, 0, 1 / nul, 1, 3, Color.Red); c.rect(0, 0, nul / nul, 4, Color.Red); c.image(c, 1 / nul, 0); c.image(c, 0, 0, nul / nul, 1e300); c.polygon([], Color.Red); c.polygon([1, 1, 5], Color.Red); }));
}

method couleurs() {
    println("${rgb(300, -5, 7)} ${rgb(1, 2, 3, 128).alpha()} ${Color.White.red()} ${Color.Red == Color.Red} ${Color.Rgb(999, 0, 0, 255).red()}");
    let c = Canvas(4, 1);
    c.clear(Color.White);
    c.rect(0, 0, 1, 1, rgb(0, 0, 0, 128));
    c.rect(1, 0, 1, 1, rgb(255, 0, 0, 51));
    c.rect(2, 0, 1, 1, rgb(9, 9, 9, 0));
    c.clear(rgb(10, 20, 30, 128));
    println("${c.colorAt(0, 0)} ${c.colorAt(4, 0)} ${c.colorAt(0, -1)}");
    c.clear(Color.White);
    c.point(0, 0, rgb(0, 0, 0, 128));
    c.point(1, 0, rgb(255, 0, 0, 51));
    println("${c.colorAt(0, 0)} ${c.colorAt(1, 0)} ${c.colorAt(2, 0)}");
    c.rect(2, 0, 1, 1, rgb(0, 0, 0, 128));      // une seule colonne : posée une seule fois
    println(c.colorAt(2, 0));
    let grand = Canvas(60, 40);                 // l'intérieur d'une grande forme laisse voir ce qui est dessous
    grand.clear(Color.White);
    grand.rect(0, 0, 60, 20, Color.Red);
    grand.roundRect(5, 5, 50, 30, 6, rgb(0, 0, 0, 128));
    grand.circle(30, 20, 8, rgb(255, 255, 255, 128));
    println("${grand.colorAt(10, 10)} ${grand.colorAt(10, 30)} ${grand.colorAt(30, 16)} ${grand.colorAt(30, 24)} ${grand.colorAt(2, 30)} ${grand.colorAt(5, 5)}");
    let deux = Canvas(2, 2);
    deux.point(0, 1, Color.Red);
    println("${deux.colorAt(2, 0)} ${deux.colorAt(0, 2)} ${deux.colorAt(0, 1)}");
}

method images() {
    let damier = Canvas(4, 2);
    for (let x in 0..<4) { for (let y in 0..<2) { damier.point(x, y, if ((x + y) % 2 == 0) Color.Red else Color.Blue); } }
    montre("damier", damier);
    montre("morceau", damier.part(1, 0, 2, 2));
    montre("morceau qui dépasse", damier.part(-1, 1, 6, 2));
    montre("image", feuille(c => { c.image(damier, 1, 1); c.image(damier, 14, 7); c.image(damier, -3, -1); }));
    damier.isSmooth = false;
    montre("agrandie", feuille(c => c.image(damier, 2, 1, 12, 6)));
    montre("agrandie, tournée", feuille(c => c.image(damier, 0, 0, 16, 8, 180)));
    montre("tournée de 30 degrés", feuille(c => c.image(damier, 4, 1, 8, 5, 30)));
    montre("quart de tour", feuille(c => c.image(damier.part(0, 0, 4, 1), 4, 0, 8, 2, 90)));
    montre("morceau agrandi", feuille(c => c.image(damier.part(0, 0, 2, 1), 0, 0, 16, 8)));
    damier.isSmooth = true;
    let grand = feuille(c => c.image(damier, 0, 0, 16, 8));
    println("${grand.colorAt(0, 0)} ${grand.colorAt(3, 0)} ${grand.colorAt(4, 0)}");
    damier.clear(Color.Red);
    montre("après un changement", feuille(c => c.image(damier, 0, 0, 16, 8)));
    let petit = Canvas(2, 1);
    let raies = Canvas(64, 32);
    for (let x in 0..<64 by 2) { raies.rect(x, 0, 1, 32, Color.White); raies.rect(x + 1, 0, 1, 32, Color.Black); }
    petit.image(raies, 0, 0, 2, 1);
    println("${petit.colorAt(0, 0)} ${petit.colorAt(1, 0)}");
    // Un côté impair : la dernière colonne ne doit pas prendre la première de la ligne suivante.
    let impaire = Canvas(5, 4);
    impaire.clear(Color.White);
    impaire.rect(0, 0, 1, 4, Color.Black);
    petit.image(impaire, 0, 0, 2, 1);
    println("${petit.colorAt(0, 0)} ${petit.colorAt(1, 0)}");
    // La même image, aussitôt redessinée autrement.
    let raye = Canvas(2, 2);
    raye.rect(0, 0, 1, 2, Color.White);
    raye.rect(1, 0, 1, 2, Color.Black);
    let plan = Canvas(8, 8);
    plan.image(raye, 0, 0, 8, 4);
    raye.isSmooth = false;
    plan.image(raye, 0, 4, 8, 4);
    println("${plan.colorAt(3, 0).red()} ${plan.colorAt(3, 4).red()} ${plan.colorAt(4, 4).red()}");
    let haut = Canvas(8, 8);
    raye.point(0, 1, Color.Red);
    haut.image(raye, 0, 0, 8, 4);
    haut.image(raye, 0, 0, 8, 8);
    montre("deux hauteurs", haut);
    let miroir = Canvas(6, 1);
    miroir.point(0, 0, Color.Red);
    miroir.image(miroir, 1, 0);
    miroir.image(miroir, 2, 0);
    montre("sur elle-même", miroir);
    miroir.image(damier, 0, 0, 0, 5);
    miroir.image(damier, 0, 0, -3, 5);
}

method pixels() {
    let c = Canvas(3, 2);
    println("${c.pixels()} ${c.realWidth()} ${c.realHeight()}");
    let tous = [0xFFE62937, 0x80FFFFFF, 0, 0xFF000000, 0x40FF0000, 0xFF0000FF];
    c.setPixels(tous);
    println("${c.pixels() == tous} ${c.colorAt(0, 0) == rgb(230, 41, 55)} ${c.colorAt(1, 0)} ${c.colorAt(1, 1)}");
    montre("d'un coup", c);
    let moitie = c.part(1, 0, 2, 2);
    println(moitie.pixels() == [tous[1], tous[2], tous[4], tous[5]]);
    // Ce qui dépasse 32 bits ne compte pas.
    c.setPixels([-1, 0x1FF102030, 0, 0, 0, 0]);
    println("${c.pixels()[0] == 0xFFFFFFFF} ${c.colorAt(1, 0)}");
    // Une autre taille : l'image est étirée.
    c.setPixels([0xFF0000FF], 1, 1);
    println(c.pixels().all(p => p == 0xFF0000FF));
    // Ce qui en avait été tiré est oublié.
    let grand = Canvas(6, 4);
    grand.image(c, 0, 0, 6, 4);
    c.setPixels((1..6).map(i => 0xFFFF0000));
    grand.image(c, 0, 0, 6, 4);
    println(grand.colorAt(3, 2));
}

class Planche extends Canvas {
    let nom: string;
    constructor(nom: string) { super(5, 2); this.nom = nom; clear(Color.White); }
    method signe() { point(2, 1, Color.Red); }
}

method essaie(action: () => void) { try { action(); println("réussi"); } catch (e: MediaError) { println(e.message); } }

method main() {
    formes();
    couleurs();
    images();
    pixels();
    let p = Planche("a");
    p.signe();
    montre(p.nom, p);
    for (let taille in [0, -1, 16385]) { essaie(() => { Canvas(taille, 5); }); }
    essaie(() => { Canvas(5, 5).part(0, 0, 0, 1); });
    essaie(() => { loadImage("/absent/a.png"); });
    essaie(() => { Canvas(3, 2).setPixels([1, 2, 3, 4, 5]); });
    essaie(() => { Canvas(3, 2).setPixels([], 0, 2); });
}
