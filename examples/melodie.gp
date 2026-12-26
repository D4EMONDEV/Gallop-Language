// Écrit un petit air dans un fichier son, que n'importe quel lecteur sait jouer.
//
//   gallop run examples/melodie.gp air.wav

let CADENCE = 22050;            // combien de fois par seconde on note la place du haut-parleur

struct Note { nom: string; temps: double; }

// La fréquence d'une note, en hertz : la 440, et douze demi-tons pour doubler.
method(double) frequence(nom: string) {
    let notes = ["do": -9, "ré": -7, "mi": -5, "fa": -4, "sol": -2, "la": 0, "si": 2, "do2": 3];
    return 440 * pow(2.0, (notes[nom] ?? 0) / 12.0);
}

// Une note de plus : un nombre de 2 octets par mesure, de -32768 à 32767, le plus faible d'abord.
method joue(son: int[], note: Note) {
    let duree = int(note.temps * 0.4 * CADENCE);
    for (let i in 0..<duree) {
        let force = 9000 * (1 - i / double(duree));     // elle s'éteint peu à peu, comme une corde
        son.pushLittleInt(round(force * sin(2 * PI * frequence(note.nom) * i / CADENCE)), 2);
    }
}

// Un fichier WAV : 44 octets qui décrivent le son, puis le son.
method(int[]) wav(son: int[]) {
    let o = "RIFF".toBytes();
    o.pushLittleInt(36 + son.length, 4);
    o.pushAll("WAVEfmt ".toBytes());
    o.pushLittleInt(16, 4);                 // la taille de ce qui décrit le son
    o.pushLittleInt(1, 2);                  // sans compression
    o.pushLittleInt(1, 2);                  // un seul haut-parleur
    o.pushLittleInt(CADENCE, 4);
    o.pushLittleInt(CADENCE * 2, 4);        // octets par seconde
    o.pushLittleInt(2, 2);                  // octets par mesure
    o.pushLittleInt(16, 2);                 // bits par mesure
    o.pushAll("data".toBytes());
    o.pushLittleInt(son.length, 4);
    o.pushAll(son);
    return o;
}

method(int) main(args: string[]) {
    let chemin = if (args.length > 0) args[0] else "air.wav";
    let air = "do do do ré mi:2 ré:2 do mi ré ré do:4";
    let son: int[] = [];
    for (let morceau in air.split(' ')) {
        let parties = morceau.split(':');
        joue(son, Note { nom: parties[0], temps: if (parties.length > 1) double(parties[1].toInt() ?? 1) else 1 });
    }
    if (!writeBytes(chemin, wav(son))) {
        eprintln("Impossible d'écrire ${chemin}");
        return 1;
    }
    println("${chemin} : ${son.length / 2 / CADENCE} secondes, ${fileSize(chemin) ?? 0} octets");
    return 0;
}

test "décrit bien le son" {
    let o = wav([1, 0, 255, 255]);
    check(o.length == 48 && o.slice(0, 4).toText()! == "RIFF" && o.slice(8, 16).toText()! == "WAVEfmt ");
    check(o.littleIntAt(4, 4) == o.length - 8 && o.littleIntAt(40, 4) == 4);
    check(o.littleIntAt(24, 4) == CADENCE);
    check(o.littleIntAt(46, 2) << 48 >> 48 == -1);      // un nombre de 2 octets, avec son signe
    check(round(frequence("la")) == 440 && round(frequence("do2") / frequence("do")) == 2);
}
