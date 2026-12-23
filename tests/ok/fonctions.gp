class Joueur {
    let nom: string;
    var score: int;
    var action: (() => void)? = null;

    method(string) carte() { return "${nom} : ${score}"; }
    method(bool) bat(seuil: int) { return score > seuil; }
    method prepare() { action = () => { score += 1; println("action de ${nom}"); }; }
}

method(bool) estPair(n: int) { return n % 2 == 0; }
method(int) carre(x: int) { return x * x; }
method(double) carre(x: double) { return x * x; }

method(int[]) garde(t: int[], test: (int) => bool) {
    let r: int[] = [];
    for (let x in t) {
        if (test(x)) { r.push(x); }
    }
    return r;
}

method(() => int) compteur() {
    var n = 0;
    return () => { n += 1; return n; };
}

method((int) => (int) => int) ajouteur() {
    return a => b => a + b;
}

method montre(titre: string, t: int[]) {
    println("${titre} : ${t.map(x => string(x)).join(" ")}");
}

method main() {
    let nombres = [1, 2, 3, 4, 5, 6];
    montre("grands", garde(nombres, x => x > 3));
    montre("pairs", garde(nombres, estPair));
    montre("filter nom", nombres.filter(estPair));
    let test: (int) => bool = estPair;
    montre("filter variable", nombres.filter(test));
    montre("filter bloc", nombres.filter(x => { if (x < 2) { return false; } return x != 4; }));
    montre("map carre", nombres.map(carre));
    let demi: (int) => double = carre;
    println(demi(3));

    let salut = (nom: string) => {
        let texte = "Bonjour " + nom;
        println(texte);
        return texte.length;
    };
    println(salut("Zoé"));

    var total = 0;
    let ajoute = (x: int) => { total += x; };
    ajoute(3);
    ajoute(4);
    println(total);

    var seuil = 10;
    let grand = (x: int) => x > seuil;
    seuil = 100;
    println(grand(50));

    let a = compteur();
    let b = compteur();
    a(); a();
    println("${a()} ${b()}");
    println(ajouteur()(3)(4));

    let zoe = Joueur { nom: "Zoé", score: 12 };
    let f = zoe.carte;
    zoe.score = 20;
    println(f());
    montre("seuils battus", [10, 15, 25].filter(zoe.bat));

    let actions: (() => void)[] = [];
    for (var i = 0; i < 3; i++) { actions.push(() => println("tour ${i}")); }
    for (let act in actions) { act(); }
    actions[1]();

    let ops = ["+": (x: double, y: double) => x + y, "-": (x: double, y: double) => x - y];
    println(ops["+"]!(3, 4.5));
    let moins = ops["-"];
    if (moins != null) { println(moins(3, 4.5)); }
}
