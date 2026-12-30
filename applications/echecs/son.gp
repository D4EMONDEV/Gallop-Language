// Le bruit d'une pièce que l'on pose, calculé ici : deux notes graves qui s'éteignent très vite, et un peu de souffle au premier contact.
private let PAR_SECONDE = 44_100;

// null si l'ordinateur ne sait pas jouer de son.
method(Sound?) bruitDUnePiece() {
    let points: int[] = [];
    let duree = PAR_SECONDE / 9;
    for (let i in 0..<duree) {
        let t = double(i) / double(PAR_SECONDE);
        let bois = sin(2 * PI * 310 * t) * exp(-t * 60) + 0.6 * sin(2 * PI * 742 * t) * exp(-t * 95);
        let souffle = (random() * 2 - 1) * exp(-t * 420);
        points.pushLittleInt(round((bois * 0.42 + souffle * 0.3) * 20_000), 2);
    }
    // Un fichier .wav : ce qu'il contient, puis les points, sur deux octets chacun.
    let tout = "RIFF".toBytes();
    tout.pushLittleInt(36 + points.length, 4);
    tout.pushAll("WAVEfmt ".toBytes());
    for (let champ in [[16, 4], [1, 2], [1, 2], [PAR_SECONDE, 4], [2 * PAR_SECONDE, 4], [2, 2], [16, 2]]) { tout.pushLittleInt(champ[0], champ[1]); }
    tout.pushAll("data".toBytes());
    tout.pushLittleInt(points.length, 4);
    tout.pushAll(points);
    let dossier = createTempFolder() ?? return null;
    try { return if (writeBytes("${dossier}/piece.wav", tout)) loadSound("${dossier}/piece.wav") else null; } catch (e: MediaError) { return null; }
}
