// Les nombres au hasard. Après seedRandom, les tirages sont les mêmes partout et toujours : ce test les fige.
struct De { faces: int; method(int) lance() { return random(1..faces); } }
class Joueur {
    let nom: string;
    let force: int = random(10..20);    // chaque objet tire la sienne
    destructor() { println("~${nom}"); }
    method(string) toString() { return "${nom}(${force})"; }
}

method(int) dit(texte: string, n: int) { println(texte); return n; }

method entiers() {
    println([random(1..6); 20]);
    println([random(0..<3); 20]);
    println([random(0..100 by 25); 10]);
    println([random(10..1 by -3); 10]);
    println(random(dit("début", 5)..dit("fin", 9) by dit("pas", 2)));
    println(random(7..7));
    random(1..6);                   // un tirage pour rien, mais un tirage
    random();
    println(random([4, 5].slice(0).length..["a" + "b", "c"].length));
    println(random(-9223372036854775807 - 1..9223372036854775807));
    println(De { faces: 20 }.lance());
    let tire = () => random(1..6);
    println(tire() + random(1..6) * 10);
    println(match (random(1..2)) { 1 => "pile"; else => "face"; });
}

method autres() {
    println([random('a'..'e'); 10]);
    let c = random('\u{D7FF}'..'\u{E000}');     // jamais un code qui n'est pas un caractère
    println(c == '\u{D7FF}' || c == '\u{E000}');
    println(random());
    let f: float = float(random());
    println(f >= 0.0 && f <= 1.0);
}

method tableaux() {
    let cartes = ["as", "roi", "dame", "valet"];
    cartes.shuffle();
    println(cartes);
    println(cartes.pick());
    println(cartes.length);
    var fixe: int[5] = [1, 2, 3, 4, 5];
    fixe.shuffle();
    println("${fixe} ${fixe.pick()}");
    let vide: int[] = [];
    vide.shuffle();
    println(vide);
    let valeurs: int?[] = [null];
    println(valeurs.pick() ?? -1);
    let joueurs = [Joueur { nom: "Zoé" }, Joueur { nom: "Luc" }, Joueur { nom: "Ana" }];
    joueurs.shuffle();
    println(joueurs);
    println(random(Joueur { nom: "Lé" + "a" }.force - 100..99) < 100);     // lue avant que l'objet disparaisse
    let choisi = joueurs.pick();
    println(choisi);
    println([Joueur { nom: "To" + "m" }].pick().nom);   // garde le joueur, mais pas le tableau
}

// Chaque face sort à peu près aussi souvent que les autres, et le départ change d'un lancement à l'autre.
method equilibre() {
    let fois = [0; 6];
    for (let i in 1..60000) { fois[random(1..6) - 1]++; }
    println(fois.all(n => n > 9400 && n < 10600));
    var somme = 0.0;
    for (let i in 1..60000) {
        let x = random();
        if (x < 0.0 || x >= 1.0) { println("hors de 0 à 1 : ${x}"); }
        somme += x;
    }
    println(somme > 29000.0 && somme < 31000.0);
}

method main() {
    let avant = [random(1..1000000); 5];        // sans seedRandom : le système choisit le départ
    seedRandom(42);
    entiers();
    autres();
    tableaux();
    equilibre();
    seedRandom(42);
    println([random(1..6); 20]);
    seedRandom(43);
    println([random(1..6); 20]);
    println(avant.all(n => n >= 1 && n <= 1000000));
}
