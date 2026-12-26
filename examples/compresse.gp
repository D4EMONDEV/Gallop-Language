// Compresse un fichier avec zlib, une bibliothèque écrite en C, et vérifie que rien ne s'est perdu.
// Il faut les fichiers de développement de zlib : sur Ubuntu ou Debian, « sudo apt install zlib1g-dev ».

// Ce que Gallop utilise de zlib. « link "z" » ajoute la bibliothèque au programme.
extern "zlib.h" link "z" {
    let Z_BEST_SPEED: int;
    let Z_BEST_COMPRESSION: int;
    method(string) zlibVersion();
    method(int) crc32(debut: int, texte: string, taille: int);
}

extern "string.h" { method(int) strlen(texte: string); }

// Quelques lignes de C, à côté de ce fichier, pour ce qui demande de réserver de la mémoire.
extern "compresse.c" {
    class Paquet;                                   // Gallop ne sait pas ce qu'il contient : il le garde, et le rend au C
    method(Paquet?) paquet_cree(texte: string, niveau: int);
    method(int) paquet_taille(p: Paquet);
    method(string?) paquet_texte(p: Paquet);
    method paquet_libere(p: Paquet);
}

exception CompressionRatee { niveau: int; }

// Le reste du programme n'utilise que cette classe. Son destructeur rend la mémoire au C.
class Archive {
    private let paquet: Paquet;

    constructor(texte: string, niveau: int) {
        paquet = paquet_cree(texte, niveau) ?? rate(niveau);
    }

    private static method(Paquet) rate(niveau: int) { throw CompressionRatee { niveau: niveau }; }

    method(int) taille() { return paquet_taille(paquet); }
    method(string) texte() { return paquet_texte(paquet) ?? ""; }

    destructor() { paquet_libere(paquet); }
}

method main(args: string[]) {
    let chemin = if (args.length > 0) args[0] else "README.md";
    let texte = readFile(chemin);
    if (texte == null) {
        eprintln("Je n'arrive pas à lire « ${chemin} ».");
        exit(1);
    }
    let avant = strlen(texte);                      // en octets ; « texte.length » compte les caractères
    println("zlib ${zlibVersion()}, ${chemin} : ${avant} octets, empreinte ${crc32(0, texte, avant)}");

    for (let niveau in Z_BEST_SPEED..Z_BEST_COMPRESSION by 4) {
        let archive = Archive(texte, niveau);
        let part = if (avant == 0) 100 else archive.taille() * 100 / avant;
        let verdict = if (archive.texte() == texte) "rien de perdu" else "ABÎMÉ";
        println("niveau ${niveau} : ${archive.taille().alignRight(7)} octets, ${part.alignRight(3)} %, ${verdict}");
    }
}
