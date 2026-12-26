// Un petit cirque : des numéros très différents, présentés par le même programme.

interface Numéro {
    method(string) titre();
    method joue();

    // Celles-ci ont un corps : chaque classe les reçoit, et peut les remplacer avec « override ».
    method(int) durée() { return 5; }           // en minutes
    method présente() {
        println(cadre("${titre()} (${durée()} min)"));
        joue();
    }

    private method(string) cadre(texte: string) { return "=== ${texte} ==="; }
}

interface Bruyant {
    method(int) décibels();
}

class Jongleur implements Numéro {
    let balles: int;
    method(string) titre() { return "Jonglage à ${balles} balles"; }
    override method(int) durée() { return 2 + balles; }
    method joue() { println("  ${["o"; balles].join(" ")}"); }
}

class Fanfare implements Numéro, Bruyant {
    let musiciens: string[];
    method(string) titre() { return "Fanfare"; }
    override method(int) durée() { return 8; }
    method joue() { for (let m in musiciens) { println("  ♪ ${m}"); } }
    method(int) décibels() { return 70 + musiciens.length * 5; }
}

class Clown implements Numéro, Bruyant {
    var tartes: int = 3;
    method(string) titre() { return "Le clown"; }
    method joue() {
        while (tartes > 0) {
            printf("  splatch !");
            tartes--;
        }
        println();
    }
    method(int) décibels() { return 85; }
    method recharge(n: int) { tartes += n; }
}

// Accepte tout ce qui est un Numéro, même les classes que l'on écrira plus tard.
// « match » retrouve la classe d'un objet, ou une autre interface qu'il implémente.
method(string) conseil(n: Numéro) {
    return match (n) {
        Clown(c) => "protégez vos habits, il reste ${c.tartes} tarte(s)";
        Bruyant(b) => "bouchez-vous les oreilles : ${b.décibels()} dB";
        else => "ouvrez grand les yeux";
    };
}

method main() {
    let clown = Clown { };
    let programme: Numéro[] = [
        Jongleur { balles: 5 },
        Fanfare { musiciens: ["trompette", "tuba", "caisse claire"] },
        clown
    ];

    for (let n in programme) {
        println("- ${n.titre()} : ${conseil(n)}");
    }
    println();
    for (let n in programme) { n.présente(); }

    clown.recharge(2);                          // le même objet que dans le programme
    println("\nEn rappel : ${conseil(programme[2])}");

    var total = 0;
    for (let n in programme) { total += n.durée(); }
    println("Durée totale : ${total} minutes");
}
