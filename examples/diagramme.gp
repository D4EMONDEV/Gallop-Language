// Dessine un diagramme dans un fichier .png, sans ouvrir de fenêtre.
// gallop run examples/diagramme.gp Lundi=12 Mardi=19 Mercredi=8

struct Barre {
    nom: string;
    valeur: double;
}

// Lundi=12
method(Barre?) lis(texte: string) {
    let parts = texte.split('=');
    let valeur = if (parts.length == 2) parts[1].toDouble() else null;
    return if (valeur != null && valeur >= 0) Barre { nom: parts[0], valeur: valeur } else null;
}

method(Canvas) diagramme(barres: Barre[]) {
    let c = Canvas(60 + barres.length * 90, 360);
    let sommet = max(1, barres.map(b => b.valeur).max() ?? 1);
    let couleurs = [Color.Blue, Color.Orange, Color.Green, Color.Purple, Color.Red];
    c.clear(Color.White);
    for (let i in 0..4) {
        let y = 300 - i * 65;
        c.line(40, y, c.width - 20, y, 1, Color.LightGray);
        c.text(8, y - 8, "${round(sommet * i / 4)}", 13, Color.Gray);
    }
    for (let i, b in barres) {
        let hauteur = b.valeur / sommet * 260;
        let milieu = 90 + i * 90;
        c.roundRect(milieu - 28, 300 - hauteur, 56, hauteur, 6, couleurs[i % couleurs.length]);
        let chiffre = "${b.valeur}";
        c.text(milieu - c.textWidth(chiffre, 15) / 2, 280 - hauteur, chiffre, 15, Color.Black);
        c.text(milieu - c.textWidth(b.nom, 15) / 2, 312, b.nom, 15, Color.Black);
    }
    return c;
}

method main(args: string[]) {
    let choisies: Barre[] = [];
    for (let a in args) {
        let barre = lis(a);
        if (barre == null) { println("« ${a} » ne va pas ; écrivez par exemple Lundi=12"); return; }
        choisies.push(barre);
    }
    let barres = if (choisies.length > 0) choisies else [
        Barre { nom: "Lundi", valeur: 12 }, Barre { nom: "Mardi", valeur: 19 }, Barre { nom: "Mercredi", valeur: 8 },
        Barre { nom: "Jeudi", valeur: 15 }, Barre { nom: "Vendredi", valeur: 23 }
    ];
    diagramme(barres).save("diagramme.png");
    println("Le diagramme est dans diagramme.png");
}
