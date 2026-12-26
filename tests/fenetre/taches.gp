// Des sons et des fenêtres avec des tâches, pour tests/fenetre.py : taches.gp commande [son]
class Jeu {
    let ecran: Window;
    var score: int = 0;
    method montre() { ecran.clear(Color.Red); ecran.show(); }
}

method sons(chemin: string) {
    let bip = loadSound(chemin);
    // Le son qui tourne en boucle continue tant que l'une des tâches le garde.
    let garde = start(() => { sleep(0.3); return bip.isPlaying(); });
    bip.loop();
    println(garde.wait());
    bip.stop();
    println(start(() => bip.isPlaying()).wait());
    let joue = start(() => { let autre = loadSound(chemin); autre.loop(); sleep(0.05); return autre; });
    let recu = joue.wait();
    println(recu.isPlaying());
    recu.stop();
    start(() => { let perdu = loadSound(chemin); perdu.loop(); }).wait();
    println([1, 2, 3, 4, 5, 6, 7, 8].parallelMap(i => { let b = loadSound(chemin); b.play(); b.wait(); return b.isPlaying(); }));
}

method fenetre() {
    let jeu = Jeu { ecran: Window("Jeu", 40, 30) };
    let calcul = start(() => { jeu.score = 5; jeu.ecran.clear(Color.White); return "${jeu.score} ${jeu.ecran.isOpen()} ${jeu.ecran.isDown(Key.Right)}"; });
    var tours = 0;
    while (jeu.ecran.isOpen() && tours < 5) { jeu.montre(); tours++; }
    println("${calcul.wait()} ${jeu.ecran.isOpen()} ${jeu.score} ${tours} ${jeu.ecran.colorAt(1, 1) == rgb(230, 41, 55)}");
    start(() => jeu.montre()).wait();
}

method main(args: string[]) {
    if (args[0] == "sons") { sons(args[1]); } else { fenetre(); }
}
