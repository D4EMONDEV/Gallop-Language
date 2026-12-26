// Ce que tests/fenetre.py demande : fichiers.gp commande arguments...
method montre(i: Image) {
    println("${i.width}x${i.height}");
    for (let y in 0..<i.height) {
        let parts: string[] = [];
        for (let x in 0..<i.width) { let c = i.colorAt(x, y); parts.push("${c.red()},${c.green()},${c.blue()},${c.alpha()}"); }
        println(parts.join(" "));
    }
}

method(string) encre(i: Image, x: int, y: int) {
    let a = i.colorAt(x, y).alpha();
    return if (a == 0) "." else if (a == 255) "#" else "+";
}

method dessine(i: Image) {
    for (let y in 0..<i.height) {
        let ligne: string[] = [];
        for (let x in 0..<i.width) { ligne.push(encre(i, x, y)); }
        println(ligne.join(""));
    }
}

// Écrit un texte dans une feuille de cette taille.
method(Canvas) ecrit(police: string?, largeur: int, hauteur: int, x: double, y: double, texte: string, taille: double) {
    let c = Canvas(largeur, hauteur);
    c.font = police;
    c.text(x, y, texte, taille, Color.Black);
    return c;
}

// Refait tout de nombreuses fois : la mémoire ne doit pas grossir. tests/fenetre.py la mesure.
method tours(image: string, tropGrande: string, police: string, son: string) {
    let photo = Canvas(600, 400);
    var ouverts = 0;
    let c = Canvas(200, 200);
    for (let i in 1..300) {
        photo.point(i, i, Color.Red);
        c.image(photo, 0, 0, 150, 100);
        c.image(photo, 0, 0, 90, 60, 10);
        c.image(photo.part(0, 0, 300, 300), 0, 0);
        c.font = police;
        c.text(0, 0, "A", 5 + i, Color.Black);
        try { loadImage(tropGrande); } catch (e: MediaError) { }
        try { c.font = tropGrande; c.text(0, 0, "A", 20, Color.Black); } catch (e: MediaError) { }
        if (i == 21) { ouverts = (listFolder("/proc/self/fd") ?? []).length; }
        if (i % 10 == 0) {
            loadImage(image);
            loadImage(image, 1, 1);
            Window("Tour ${i}", 300, 200).show();
            let s = loadSound(son);
            s.loop();
            s.stop();
        }
    }
    println("fini ${(listFolder("/proc/self/fd") ?? []).length <= ouverts + 3}");      // aucun fichier n'est resté ouvert
}

method essaie(args: string[]) {
    match (args[0]) {
        "image" => montre(loadImage(args[1]));
        "réduite" => montre(loadImage(args[1], args[2].toInt()!, args[3].toInt()!));
        "enregistre" => {
            let c = Canvas(3, 2);
            c.point(0, 0, Color.Red);
            c.point(1, 0, rgb(10, 200, 30, 128));
            c.save(args[1]);
            montre(loadImage(args[1]));
            c.clear(Color.White);
            c.point(2, 1, Color.Blue);
            c.save(args[1]);
            montre(loadImage(args[1]));
        }
        "texte" => {
            let police = args[1];
            dessine(ecrit(police, 34, 10, 0, 0, "ABé", 10));
            println("---");
            dessine(ecrit(police, 60, 24, 2, 1, "A\nBA\tA", 10));
            println("---");
            dessine(ecrit(police, 32, 6, 0.5, -3, "AzAA", 10));
            let c = Canvas(1, 1);
            c.font = police;
            for (let t in ["", "A", "AB", "A\nABA\nB", "ABA\nA\nB", "é", "z", "A\tA", "A\u{a0}A", "\r"]) { printf("${c.textWidth(t, 10)} "); }
            println("${c.textWidth("AB", 20)} ${c.textWidth("AB", 0)} ${c.textWidth("AB", -5)}");
        }
        "places" => {       // le même signe, à deux endroits d'un pixel
            let c = ecrit(args[1], 20, 8, 1, 0, "A", 10);
            c.text(10.5, 0, "A", 10, Color.Black);
            c.text(-3, 0, "A", 10, Color.Black);
            dessine(c);
            // Un signe que cette police n'a pas vient de la police habituelle.
            let habituelle = Canvas(1, 1);
            for (let t in ["n", "C", "\u{1}", "€"]) { printf("${c.textWidth(t, 50) == habituelle.textWidth(t, 50)} "); }
            println(c.textWidth("n", 50) != c.textWidth("é", 50));
        }
        "tours" => tours(args[1], args[2], args[3], args[4]);
        "ronde" => dessine(ecrit(args[1], 20, 20, 0, 0, "o", 20));
        "habituelle" => {
            let c = ecrit(null, 900, 40, 2, 2, "Épona à cheval, œuvre n° 12 ★ → ♥ Ж Ω", 20);
            var encre = 0;
            for (let y in 0..<40) { for (let x in 0..<900) { if (c.colorAt(x, y).alpha() > 0) { encre++; } } }
            let large = c.textWidth("Épona à cheval", 20);
            println("${encre > 1000 && encre < 8000} ${large > 90 && large < 200} ${c.textWidth("i", 20) < c.textWidth("M", 20)}");
            println("${c.textWidth("★", 20) > 5} ${ecrit(null, 30, 30, 0, 0, "é", 20).colorAt(0, 0) == ecrit(null, 30, 30, 0, 0, "e", 20).colorAt(0, 0)}");
        }
        "abimee" => {       // une police abîmée peut être refusée, ou donner n'importe quel dessin
            for (let i, police in args) {
                if (i == 0) { continue; }
                try {
                    ecrit(police, 60, 40, 1, 1, "ABéoz\n!?€abcdefgh", 15);
                    ecrit(police, 300, 300, 1, 1, "Aéo", 400);
                    printf("+");
                } catch (e: MediaError) { printf("-"); }
            }
            println("");
        }
        "abimees" => {      // des images abîmées
            for (let i, chemin in args) {
                if (i == 0) { continue; }
                try { loadImage(chemin); printf("+"); } catch (e: MediaError) { printf("-"); }
            }
            println("");
        }
        "abimes" => {       // de même pour des sons
            for (let i, chemin in args) {
                if (i == 0) { continue; }
                try { loadSound(chemin); printf("+"); } catch (e: MediaError) { printf("-"); }
            }
            println("");
        }
        "entier" => { let s = loadSound(args[1]); s.play(); s.wait(); println("fini"); }
        "fenetre" => { Window("Essai", 100, 100).show(); println("ouverte"); }
        "sons" => {
            let bip = loadSound(args[1]);
            let debut = clock();
            bip.play();
            bip.volume = 0.5;
            bip.play();
            printf("${bip.isPlaying()} ");
            bip.wait();
            let duree = clock() - debut;
            println("${duree > 0.25 && duree < 1} ${bip.isPlaying()}");
            bip.volume = 0.1;
            bip.loop();
            bip.loop();
            sleep(0.5);
            printf("${bip.isPlaying()} ");
            bip.stop();
            println(bip.isPlaying());
            loadSound(args[1]).loop();      // plus rien ne le garde : il s'arrête aussitôt
            loadSound(args[1]).play();      // celui-ci finit
            sleep(0.5);
        }
        "son" => { loadSound(args[1]).play(); loadSound(args[1]).play(); println("continue"); }
        else => println("commande inconnue");
    }
}

method main(args: string[]) {
    try { essaie(args); } catch (e: MediaError) { println("panne : ${e.message}"); }
}
