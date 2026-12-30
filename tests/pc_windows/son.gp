// Trois notes, calculées ici : do, mi, sol.
private let PAR_SECONDE = 44_100;

method(Sound) troisNotes() {
    let points: int[] = [];
    for (let note in [523.25, 659.25, 783.99]) {
        let duree = PAR_SECONDE * 3 / 10;
        for (let i in 0..<duree) {
            let t = double(i) / double(PAR_SECONDE);
            let monte = min(min(double(i) / 400.0, double(duree - i) / 4000.0), 1.0);       // sans claquer au début ni à la fin
            points.pushLittleInt(round(sin(2 * PI * note * t) * monte * 12_000), 2);
        }
    }
    let tout = "RIFF".toBytes();
    tout.pushLittleInt(36 + points.length, 4);
    tout.pushAll("WAVEfmt ".toBytes());
    for (let champ in [[16, 4], [1, 2], [1, 2], [PAR_SECONDE, 4], [2 * PAR_SECONDE, 4], [2, 2], [16, 2]]) { tout.pushLittleInt(champ[0], champ[1]); }
    tout.pushAll("data".toBytes());
    tout.pushLittleInt(points.length, 4);
    tout.pushAll(points);
    let fichier = "${createTempFolder()!}/notes.wav";
    writeBytes(fichier, tout);
    return loadSound(fichier);
}
