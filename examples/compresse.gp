// Compresse un fichier avec zlib, une bibliothèque écrite en C, et vérifie que rien ne s'est perdu.
// Elle est déjà sur presque tous les Linux : il ne faut ni ses fichiers de développement, ni même un compilateur C, avec « gallop run --native ».

// Une bibliothèque ne contient pas ses constantes : leur valeur vient de la documentation de zlib.
let Z_BEST_SPEED = 1;
let Z_BEST_COMPRESSION = 9;

// Ce que Gallop utilise de zlib. Elle ne dit pas la taille de ses nombres : uint8 est un octet, int32 le « int » du C. Pour le reste du
// programme, ce sont des int comme les autres.
extern "libz.so.1" {
    method(string) zlibVersion();
    method(uint32) crc32(debut: int, octets: uint8[], taille: int);
    method(int64) compressBound(taille: int);
    method(int32) compress2(vers: uint8[], place: int64[], octets: uint8[], taille: int, niveau: int);
    method(int32) uncompress(vers: uint8[], place: int64[], octets: uint8[], taille: int);
}

exception ZlibRefuse { code: int; }

// Le reste du programme n'utilise que ces deux méthodes. zlib remplit un tableau assez grand, et dit dans `place` ce qu'elle en a pris.
method(int[]) compresse(octets: int[], niveau: int) {
    let place = [compressBound(octets.length)];
    let vers = [0; place[0]];
    let code = compress2(vers, place, octets, octets.length, niveau);
    if (code != 0) { throw ZlibRefuse { code: code }; }
    return vers.slice(0, place[0]);
}

method(int[]) retrouve(octets: int[], taille: int) {
    let place = [taille];
    let vers = [0; taille];
    let code = uncompress(vers, place, octets, octets.length);
    if (code != 0) { throw ZlibRefuse { code: code }; }
    return vers.slice(0, place[0]);
}

method main(args: string[]) {
    let chemin = if (args.length > 0) args[0] else "README.md";
    let octets = readBytes(chemin);
    if (octets == null) {
        eprintln("Je n'arrive pas à lire « ${chemin} ».");
        exit(1);
    }
    let avant = octets.length;
    println("zlib ${zlibVersion()}, ${chemin} : ${avant} octets, empreinte ${crc32(0, octets, avant).toHex()}");

    for (let niveau in Z_BEST_SPEED..Z_BEST_COMPRESSION by 4) {
        let petit = compresse(octets, niveau);
        let part = if (avant == 0) 100 else petit.length * 100 / avant;
        let verdict = if (retrouve(petit, avant) == octets) "rien de perdu" else "ABÎMÉ";
        println("niveau ${niveau} : ${petit.length.alignRight(7)} octets, ${part.alignRight(3)} %, ${verdict}");
    }
}
